"""Lecture des statistiques TikTok (API TikTok for Business, Accounts API) — lecture seule, aucune publication.

Le jeton d'acces est garde par le script Google (proprietes du script) : la machine lui demande un jeton valable,
puis appelle TikTok directement. Doc : business-api.tiktok.com/portal/docs > Accounts API > Get post data.
En SIMULATION, SIMU_TIKTOK = fichier JSON (liste de videos au format TikTok) joue le role de l'API.

Tant que l'API officielle n'est pas connectee : releve des chiffres PUBLICS par Apify (videos_apify), ~0,004 $ par
video. Vues, likes, commentaires, partages, enregistrements ; PAS le % regarde en entier (reserve au proprietaire).
En SIMULATION, SIMU_APIFY_TIKTOK = fichier JSON (liste de videos au format Apify)."""
import json
import os
import time

import requests

from . import drive
from .base import SIMULATION, log, secret

API = "https://business-api.tiktok.com/open_api/v1.3/business/video/list/"
CHAMPS = ["item_id", "create_time", "caption", "thumbnail_url", "share_url", "video_duration", "video_views", "reach",
          "likes", "comments", "shares", "favorites", "full_video_watched_rate", "average_time_watched",
          "total_time_watched", "new_followers", "profile_views", "audience_countries", "impression_sources",
          "audience_types", "video_view_retention", "is_ai_generated"]


class PasConnecte(RuntimeError):
    pass


def jeton():
    """(access_token, open_id) fournis par le script Google, qui renouvelle le jeton si besoin."""
    if SIMULATION:
        if not os.environ.get("SIMU_TIKTOK"):
            raise PasConnecte("TikTok non connecté (simulation sans SIMU_TIKTOK)")
        return "simu", "simu"
    b = drive._appel("tiktok_jeton")
    if not b.get("access_token"):
        raise PasConnecte(b.get("erreur") or "TikTok non connecté")
    return b["access_token"], b["open_id"]


def videos(max_pages=15):
    """Toutes les publications publiques du compte avec leurs statistiques (20 par page)."""
    acces, open_id = jeton()
    if SIMULATION:
        return json.load(open(os.environ["SIMU_TIKTOK"], encoding="utf-8"))
    res, curseur = [], None
    for _ in range(max_pages):
        params = {"business_id": open_id, "fields": json.dumps(CHAMPS), "max_count": 20}
        if curseur:
            params["cursor"] = curseur
        r = requests.get(API, headers={"Access-Token": acces}, params=params, timeout=60)
        b = r.json()
        if b.get("code") != 0:
            raise RuntimeError(f"TikTok : {b.get('message') or r.text[:200]} (code {b.get('code')})")
        d = b.get("data") or {}
        res += d.get("videos") or []
        if not d.get("has_more") or not d.get("cursor"):
            break
        curseur = d["cursor"]
        time.sleep(1.6)  # limite : 40 requetes / minute
    return res


# ------------------------------------------------------------------ releve public via Apify (sans l'API officielle)
COMPTE = "rewordyai"
NB_APIFY = 12                 # 4 jours x 3 videos : couvre le jugement a 48 h
PLAFOND_RELEVE_USD = 0.5      # plafond minimum impose par Apify ; cout reel ~0,05 $ (12 videos)


def apify_dispo():
    return SIMULATION and bool(os.environ.get("SIMU_APIFY_TIKTOK")) or \
        (not SIMULATION and bool(secret("APIFY_TOKEN", obligatoire=False)))


def depuis_apify(it):
    """Une video au format Apify -> les memes noms de champs que l'API TikTok (pour relier et afficher)."""
    meta = it.get("videoMeta") or {}
    ct = it.get("createTime")
    return {"item_id": str(it.get("id") or ""), "create_time": int(ct) if ct else None,
            "caption": (it.get("text") or "")[:400], "thumbnail_url": meta.get("coverUrl") or meta.get("originalCoverUrl"),
            "share_url": it.get("webVideoUrl"), "video_duration": meta.get("duration"),
            "video_views": int(it.get("playCount") or 0), "likes": int(it.get("diggCount") or 0),
            "comments": int(it.get("commentCount") or 0), "shares": int(it.get("shareCount") or 0),
            "favorites": int(it.get("collectCount") or 0),
            "media_type": "IMAGE" if it.get("isSlideshow") else "VIDEO"}


def videos_apify(compte=COMPTE, nb=NB_APIFY):
    """Les `nb` dernieres videos publiques du compte, chiffres publics seulement."""
    if SIMULATION:
        items = json.load(open(os.environ["SIMU_APIFY_TIKTOK"], encoding="utf-8"))
    else:
        from .veille import ACTEUR, APIFY, _h, solde_du_mois
        depense, plafond = solde_du_mois()
        if depense + PLAFOND_RELEVE_USD > plafond:
            raise RuntimeError(f"offre Apify du mois épuisée ({depense:.2f} $ / {plafond:.2f} $)")
        r = requests.post(f"{APIFY}/acts/{ACTEUR}/run-sync-get-dataset-items", headers=_h(), timeout=300,
                          params={"maxTotalChargeUsd": PLAFOND_RELEVE_USD, "timeout": 280, "clean": "true"},
                          json={"profiles": [compte.lstrip("@")], "resultsPerPage": nb, "profileSorting": "latest",
                                "excludePinnedPosts": True, "shouldDownloadVideos": False, "shouldDownloadCovers": False,
                                "shouldDownloadSlideshowImages": False, "shouldDownloadAvatars": False,
                                "shouldDownloadMusicCovers": False, "downloadSubtitlesOptions": "NEVER_DOWNLOAD_SUBTITLES"})
        items = r.json()
        if not isinstance(items, list):
            raise RuntimeError(f"Apify : {str(items)[:300]}")
    res = [depuis_apify(it) for it in items if it.get("id")]
    log(f"Apify : {len(res)} vidéos de @{compte.lstrip('@')} relevées")
    return res
