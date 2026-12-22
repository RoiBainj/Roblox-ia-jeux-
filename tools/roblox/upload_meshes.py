"""
Envoie assets/meshes/*.fbx sur Roblox par Open Cloud (API Assets) et écrit les identifiants
obtenus dans assets/meshes/uploaded.json.

Chaque FBX devient un asset « Model » (Open Cloud ne crée pas d'asset « Mesh » seul) ; le jeu le
charge avec InsertService:LoadAsset (DecorMeshes.MODEL_IDS).

Variables d'environnement :
    ROBLOX_API_KEY      clé Open Cloud, autorisation « assets » lecture + écriture
    ROBLOX_CREATOR_ID   identifiant de l'utilisateur (ou du groupe) propriétaire
    ROBLOX_CREATOR_TYPE "user" (défaut) ou "group"

Usage : python tools/roblox/upload_meshes.py [piece ...]   (sans argument : toutes les pièces)
Une pièce déjà présente dans uploaded.json n'est pas renvoyée.
"""

import json
import os
import sys
import time
import urllib.error
import urllib.request
import uuid

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MESH_DIR = os.path.join(ROOT, "assets", "meshes")
OUT = os.path.join(MESH_DIR, "uploaded.json")
API = "https://apis.roblox.com/assets/v1"

key = os.environ.get("ROBLOX_API_KEY")
creator = os.environ.get("ROBLOX_CREATOR_ID")
ctype = os.environ.get("ROBLOX_CREATOR_TYPE", "user").lower()
if not key or not creator:
    sys.exit("ROBLOX_API_KEY et ROBLOX_CREATOR_ID sont requis.")


def call(method, url, body=None, headers=None):
    req = urllib.request.Request(url, data=body, method=method, headers={"x-api-key": key, **(headers or {})})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        raise RuntimeError(f"{method} {url} -> {e.code} {e.read().decode(errors='replace')[:400]}")


def upload(piece):
    path = os.path.join(MESH_DIR, piece + ".fbx")
    request = {
        "assetType": "Model",
        "displayName": f"AI_CORE_{piece}",
        "description": "Décor Developer City (AI CORE), généré dans Blender.",
        "creationContext": {"creator": {("groupId" if ctype == "group" else "userId"): str(creator)}},
    }
    boundary = uuid.uuid4().hex
    with open(path, "rb") as f:
        data = f.read()
    body = (
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"request\"\r\n"
        f"Content-Type: application/json\r\n\r\n{json.dumps(request)}\r\n"
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"fileContent\"; filename=\"{piece}.fbx\"\r\n"
        f"Content-Type: model/fbx\r\n\r\n"
    ).encode() + data + f"\r\n--{boundary}--\r\n".encode()
    op = call("POST", f"{API}/assets", body, {"Content-Type": f"multipart/form-data; boundary={boundary}"})
    op_id = op.get("operationId") or op.get("path", "").split("/")[-1]
    for _ in range(60):
        if op.get("done"):
            break
        time.sleep(2)
        op = call("GET", f"{API}/operations/{op_id}")
    if not op.get("done"):
        raise RuntimeError(f"{piece} : opération {op_id} non terminée après 2 min")
    if "error" in op:
        raise RuntimeError(f"{piece} : {op['error']}")
    return op["response"]["assetId"]


manifest = json.load(open(os.path.join(MESH_DIR, "manifest.json"), encoding="utf-8"))
done = json.load(open(OUT, encoding="utf-8")) if os.path.exists(OUT) else {}
pieces = sys.argv[1:] or list(manifest)
failed = []
for piece in pieces:
    if piece in done:
        print(f"{piece} : déjà envoyé ({done[piece]})")
        continue
    try:
        done[piece] = str(upload(piece))
        print(f"{piece} : {done[piece]}")
        with open(OUT, "w", encoding="utf-8") as f:
            json.dump(done, f, indent=2)
    except Exception as e:  # noqa: BLE001 — on continue avec les autres pièces
        failed.append(piece)
        print(f"{piece} : ÉCHEC {e}")
print(f"\n{len(done)} envoyées, {len(failed)} en échec {failed if failed else ''}")
sys.exit(1 if failed else 0)
