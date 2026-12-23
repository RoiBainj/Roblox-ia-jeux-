"""
Envoie les compagnons IA (assets/pets/*.fbx, type « Model ») sur Roblox par Open Cloud, puis écrit
leurs identifiants dans assets/pets/uploaded.json et World/PetModels.lua (MODEL_IDS).

Variables d'environnement : comme tools/roblox/upload_ui_assets.py.
Usage : python tools/roblox/upload_pets.py    (un modèle déjà noté dans uploaded.json n'est pas renvoyé)
Ensuite : python tools/roblox/grant_universe.py <universeId> --pets
"""

import json
import os
import re
import sys
from concurrent.futures import ThreadPoolExecutor

from upload_ui_assets import ROOT, creds, upload

FOLDER = os.path.join(ROOT, "assets", "pets")
OUT = os.path.join(FOLDER, "uploaded.json")
LUA = os.path.join(ROOT, "src", "ServerScriptService", "AI_CORE", "World", "PetModels.lua")

done = json.load(open(OUT, encoding="utf-8")) if os.path.exists(OUT) else {}
names = [f[:-4] for f in sorted(os.listdir(FOLDER)) if f.endswith(".fbx") and f[:-4] not in done]


def send(name):
    try:
        return name, upload(*creds(), os.path.join(FOLDER, name + ".fbx"), "Model", "model/fbx",
                            "Compagnon IA (AI CORE), généré dans Blender."), None
    except Exception as e:  # noqa: BLE001 — les autres modèles continuent
        return name, None, e


failed = False
with ThreadPoolExecutor(3) as pool:
    for name, asset_id, error in pool.map(send, names):
        print(f"{name} : {asset_id or f'ÉCHEC {error}'}")
        if asset_id:
            done[name] = asset_id
        failed |= error is not None
with open(OUT, "w", encoding="utf-8") as f:
    json.dump(done, f, indent=2)
text = open(LUA, encoding="utf-8").read()
for name, asset_id in done.items():
    text, n = re.subn(rf"(\n\t{name} = )\d+,", rf"\g<1>{asset_id},", text)
    assert n == 1, f"{name} absent de MODEL_IDS"
with open(LUA, "w", encoding="utf-8", newline="\n") as f:
    f.write(text)
sys.exit(failed)
