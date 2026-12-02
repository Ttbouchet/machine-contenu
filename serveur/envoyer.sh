#!/usr/bin/env bash
# Depuis le Mac : envoie la machine + Studio sur le serveur Hetzner et les installe.
# L'archive ne contient que les fichiers suivis ou non ignores par git (jamais .env, docs/, medias prives),
# et l'envoi est refuse si elle contient un .env.
# Usage : serveur/envoyer.sh     Reglages : SERVEUR=root@adresse  CLE_SSH=~/.ssh/autre_cle
set -euo pipefail
cd "$(dirname "$0")/.."
SERVEUR="${SERVEUR:-root@refarm.nordaops.com}"
CLE_SSH="${CLE_SSH:-$HOME/.ssh/crm_farm_content}"
SSH_OPTS=(-o BatchMode=yes -o ConnectTimeout=15 -i "$CLE_SSH" -o IdentitiesOnly=yes)

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
git ls-files -co --exclude-standard -- machine-contenu appli serveur \
    | grep -v -E '(^|/)__pycache__/|\.pyc$' > "$TMP/liste"
# Modele du controle du visage (ignore par git car lourd) : evite de le retelecharger a chaque passage
for f in machine-contenu/modeles/*.onnx; do grep -qx "$f" "$TMP/liste" || echo "$f" >> "$TMP/liste"; done
if grep -E '(^|/)\.env$|\.secret$|(^|/)docs/' "$TMP/liste"; then
    echo "ERREUR : fichier secret ou prive dans l'archive : envoi refuse." >&2; exit 1
fi
COPYFILE_DISABLE=1 tar -czf "$TMP/machine.tar.gz" -T "$TMP/liste"
echo "Archive : $(wc -l < "$TMP/liste" | tr -d ' ') fichiers, $(du -h "$TMP/machine.tar.gz" | cut -f1)"
scp -q "${SSH_OPTS[@]}" "$TMP/machine.tar.gz" serveur/installer.sh "$SERVEUR:/tmp/"
ssh "${SSH_OPTS[@]}" "$SERVEUR" 'bash /tmp/installer.sh /tmp/machine.tar.gz && rm -f /tmp/machine.tar.gz /tmp/installer.sh'
