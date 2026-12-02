#!/usr/bin/env bash
# Lance UN passage de la machine (matin | suivi | diagnostic) dans un conteneur jetable.
# - verrou : jamais deux passages en meme temps (le suivant attend, 25 min max) ;
# - interrupteur : sans le fichier /opt/machine-contenu/ACTIF, les minuteurs ne lancent rien
#   (utile pendant la bascule GitHub -> serveur : jamais deux machines en meme temps) ;
#   « lancer.sh diagnostic » et les simulations (SIMULATION=1) passent toujours ;
# - journal : /opt/machine-contenu/journaux/AAAA-MM-JJ.log (Dubai), garde 60 jours.
set -uo pipefail
DIR=/opt/machine-contenu
CMD="${1:-suivi}"
mkdir -p "$DIR/journaux"
JOURNAL="$DIR/journaux/$(TZ=Asia/Dubai date +%F).log"

if [ ! -f "$DIR/ACTIF" ] && [ "$CMD" != diagnostic ] && [ "${SIMULATION:-}" != 1 ] && [ "${FORCER:-}" != 1 ]; then
    echo "$(TZ=Asia/Dubai date '+%F %T') machine pas encore active (fichier ACTIF absent) : $CMD ignore" >> "$JOURNAL"
    exit 0
fi

EXTRA=()
for v in SIMULATION SIMU_MEDIAS SIMU_SCENARIO HEURE_FORCEE NB_VIDEOS RELEVE_TIKTOK VEILLE_FORCEE; do
    [ -n "${!v:-}" ] && EXTRA+=(-e "$v=${!v}")
done
[ -n "${SIMU_MEDIAS:-}" ] && EXTRA+=(-v "$SIMU_MEDIAS:$SIMU_MEDIAS:ro")

exec 9>"$DIR/.verrou"
if ! flock -w 1500 9; then
    echo "$(TZ=Asia/Dubai date '+%F %T') passage $CMD abandonne : le precedent tourne encore depuis 25 min" >> "$JOURNAL"
    exit 1
fi
{
    echo "===== $(TZ=Asia/Dubai date '+%F %T') (Dubai) : $CMD ====="
    timeout 30m docker run --rm --name "machine-$CMD-$$" --env-file "$DIR/.env" "${EXTRA[@]}" \
        --memory 2g --cpus 1.5 --tmpfs /travail:size=3g,uid=1500 machine-contenu:latest "$CMD"
    echo "===== fin : code $? ====="
} >> "$JOURNAL" 2>&1
find "$DIR/journaux" -name '*.log' -mtime +60 -delete
