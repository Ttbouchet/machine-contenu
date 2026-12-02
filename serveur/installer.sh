#!/usr/bin/env bash
# Sur le serveur (root), apres reception de l'archive par envoyer.sh :
#   installe le code dans /opt/machine-contenu, reconstruit l'image de la machine,
#   publie Studio dans /opt/studio, pose le bloc Caddy, installe les minuteurs.
# Ne touche jamais : .env, .porte_studio, ACTIF, journaux/.
set -euo pipefail
ARCHIVE="${1:?archive manquante}"
DIR=/opt/machine-contenu
mkdir -p "$DIR" /opt/studio /opt/caddy-autres

# 1. Code (on remplace tout sauf les fichiers propres au serveur)
NEUF="$(mktemp -d)"
tar -xzf "$ARCHIVE" -C "$NEUF"
rm -rf "$DIR/machine-contenu" "$DIR/appli" "$DIR/serveur"
cp -a "$NEUF/machine-contenu" "$NEUF/appli" "$NEUF/serveur" "$DIR/"
rm -rf "$NEUF"
chmod +x "$DIR/serveur/"*.sh
[ -f "$DIR/.env" ] && chmod 600 "$DIR/.env"

# 2. Image de la machine
docker build -q -t machine-contenu:latest -f "$DIR/serveur/Dockerfile" "$DIR" >/dev/null
echo "image machine-contenu reconstruite"

# 3. Studio (memes chemins que le depot : /appli/ et le catalogue lu en ../machine-contenu/donnees/)
rm -rf /opt/studio.neuf && mkdir -p /opt/studio.neuf/machine-contenu
cp -a "$DIR/appli" /opt/studio.neuf/appli
rm -f /opt/studio.neuf/appli/serveur_local.py /opt/studio.neuf/appli/preparer_simulation.py
rm -rf /opt/studio.neuf/appli/__pycache__
cp -a "$DIR/machine-contenu/donnees" /opt/studio.neuf/machine-contenu/donnees
# On remplace le CONTENU (pas le dossier) : Caddy garde le dossier monte, le remplacer le rendrait invisible.
find /opt/studio -mindepth 1 -delete
cp -a /opt/studio.neuf/. /opt/studio/ && rm -rf /opt/studio.neuf
chmod -R a+rX /opt/studio
echo "Studio publie dans /opt/studio"

# 4. Bloc Caddy avec le secret de la porte (cree une fois, garde ensuite)
if [ ! -s "$DIR/.porte_studio" ]; then
    (umask 077; openssl rand -hex 32 > "$DIR/.porte_studio")
    echo "secret de la porte cree (a recopier chez Cloudflare)"
fi
PORTE="$(tr -d '\n' < "$DIR/.porte_studio")"
(umask 077; sed "s/__PORTE__/$PORTE/" "$DIR/serveur/studio.caddy.modele" > /opt/caddy-autres/studio.caddy.neuf)
if [ -s /opt/caddy-autres/studio.pem ] && [ -s /opt/caddy-autres/studio.key ]; then
    mv /opt/caddy-autres/studio.caddy.neuf /opt/caddy-autres/studio.caddy
else
    rm -f /opt/caddy-autres/studio.caddy.neuf
    echo "certificat Cloudflare pas encore pose (/opt/caddy-autres/studio.pem + .key) : Studio pas encore servi"
fi
CADDY="$(docker ps -q -f name=crm-farm-content-caddy)"
if [ -n "$CADDY" ] && docker exec "$CADDY" test -d /etc/caddy/autres; then
    docker exec "$CADDY" caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile >/dev/null 2>&1 \
        && docker exec "$CADDY" caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile \
        && echo "Caddy recharge" || echo "ATTENTION : bloc Caddy invalide, Caddy NON recharge"
else
    echo "Caddy ne voit pas encore /etc/caddy/autres (montage du CRM a faire)"
fi

# 5. Minuteurs (inertes tant que le fichier ACTIF est absent)
cp "$DIR/serveur/systemd/"machine-*.service "$DIR/serveur/systemd/"machine-*.timer /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now machine-matin.timer machine-suivi.timer >/dev/null
if [ -f "$DIR/ACTIF" ]; then echo "machine ACTIVE"; else echo "machine pas encore active (fichier ACTIF absent)"; fi
systemctl list-timers 'machine-*' --no-pager | head -4
