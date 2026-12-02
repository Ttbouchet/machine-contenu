#!/usr/bin/env bash
# Depuis le Mac, pour brancher Studio sur Cloudflare SANS jamais afficher un secret :
#   serveur/secrets_studio.sh porte   -> copie le secret de la porte dans le presse-papiers (a coller chez Cloudflare)
#   serveur/secrets_studio.sh pem     -> envoie le certificat Origin (copie depuis Cloudflare) sur le serveur
#   serveur/secrets_studio.sh key     -> envoie la cle privee Origin (copiee depuis Cloudflare) sur le serveur
#   serveur/secrets_studio.sh apify   -> envoie le jeton Apify (copie) dans le .env du serveur
# Le presse-papiers est vide apres chaque envoi.
set -euo pipefail
SERVEUR="${SERVEUR:-root@refarm.nordaops.com}"
SSH=(ssh -o BatchMode=yes -i "${CLE_SSH:-$HOME/.ssh/crm_farm_content}" -o IdentitiesOnly=yes "$SERVEUR")
case "${1:-}" in
  porte) "${SSH[@]}" 'tr -d "\n" < /opt/machine-contenu/.porte_studio' | pbcopy; echo "secret de la porte copie" ;;
  pem|key)
    pbpaste | grep -q -- "-----BEGIN" || { echo "le presse-papiers ne contient pas un $1 (-----BEGIN ...)"; exit 1; }
    pbpaste | "${SSH[@]}" "umask 077; cat > /opt/caddy-autres/studio.$1"; printf '' | pbcopy
    echo "studio.$1 pose sur le serveur" ;;
  apify)
    J="$(pbpaste | tr -d ' \n\r')"; [ ${#J} -gt 20 ] || { echo "presse-papiers vide ou trop court"; exit 1; }
    printf '%s' "$J" | "${SSH[@]}" 'J=$(cat); cd /opt/machine-contenu && grep -v "^APIFY_TOKEN=" .env > .env.n || true; echo "APIFY_TOKEN=$J" >> .env.n; chmod 600 .env.n; mv .env.n .env'
    printf '' | pbcopy; echo "jeton Apify pose" ;;
  *) echo "usage : $0 porte|pem|key|apify"; exit 1 ;;
esac
