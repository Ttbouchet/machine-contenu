# Machine a videos (REWORDYAI) sur le serveur Hetzner : Python 3.12 + ffmpeg, rien d'autre.
# Lancee a la demande par serveur/lancer.sh (minuteurs systemd), jamais en continu.
FROM python:3.12-slim
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends ffmpeg \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app/machine-contenu
COPY machine-contenu/requirements.txt .
RUN pip install --no-cache-dir -q -r requirements.txt
COPY machine-contenu/ /app/machine-contenu/
RUN useradd -m -u 1500 machine && mkdir -p /travail && chown machine /travail /app/machine-contenu/modeles
USER machine
ENV DOSSIER_TRAVAIL=/travail PYTHONUNBUFFERED=1
ENTRYPOINT ["python", "-m", "machine"]
