"""
Autorise une expérience (univers) à utiliser les assets envoyés par upload_meshes.py
(API Asset Permissions d'Open Cloud : sujet = Universe, action = Use).

Variables d'environnement : ROBLOX_API_KEY (système `asset-permissions`, opération write).
Usage : python tools/roblox/grant_universe.py <universeId> [--logos | --logos3d | --pets | --neo | piece ...]   (sans pièce : toutes)
"""

import json
import os
import sys
import urllib.error
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
IDS = os.path.join(ROOT, "assets", "meshes", "uploaded.json")
URL = "https://apis.roblox.com/asset-permissions-api/v1/assets/permissions"

key = os.environ.get("ROBLOX_API_KEY")
if not key or len(sys.argv) < 2 or not sys.argv[1].isdigit():
    sys.exit("Usage : ROBLOX_API_KEY=... python grant_universe.py <universeId> [piece ...]")
universe = sys.argv[1]
if sys.argv[2:] in (["--logos"], ["--logos3d"]):  # logos d'interface (assets/uploaded_ui.json)
    new_only = sys.argv[2] == "--logos3d"  # logos en relief et images des fonds animés
    ui = json.load(open(os.path.join(ROOT, "assets", "uploaded_ui.json"), encoding="utf-8"))
    ids = {k: v for k, v in ui.items() if k.startswith(("logo:v2_", "fx:") if new_only else "logo:")}
    pieces = list(ids)
elif sys.argv[2:] == ["--pets"]:  # compagnons IA (upload_pets.py)
    ids = json.load(open(os.path.join(ROOT, "assets", "pets", "uploaded.json"), encoding="utf-8"))
    pieces = list(ids)
elif sys.argv[2:] == ["--neo"]:  # architecture « Lotus » de la ville (upload_neo.py)
    neo = json.load(open(os.path.join(ROOT, "assets", "meshes", "neo", "uploaded.json"), encoding="utf-8"))
    ids = {k: v["id"] for k, v in neo.items()}
    pieces = list(ids)
else:
    ids = json.load(open(IDS, encoding="utf-8"))
    pieces = sys.argv[2:] or list(ids)

# Roblox accepte 50 assets au plus par demande
for start in range(0, len(pieces), 50):
    body = {
        "subjectType": "Universe",
        "subjectId": universe,
        "action": "Use",
        "requests": [{"assetId": int(ids[p]), "grantToDependencies": True} for p in pieces[start:start + 50]],
    }
    req = urllib.request.Request(
        URL, data=json.dumps(body).encode(), method="PATCH",
        headers={"x-api-key": key, "Content-Type": "application/json"},
    )
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            answer = json.loads(r.read())
            print(r.status, len(answer.get("successAssetIds", [])), "autorisés, erreurs :", answer.get("errors", []))
    except urllib.error.HTTPError as e:
        print(e.code, e.read().decode(errors="replace")[:800])
        sys.exit(1)
