"""
Envoie les pièces « Lotus » (assets/meshes/neo/*.fbx, un asset « Model » privé par décor) sur Roblox
par Open Cloud, puis écrit World/City/NeoMeshData.lua (identifiants, tailles et centres des pièces).

Variables d'environnement : comme tools/roblox/upload_ui_assets.py.
Usage : python tools/roblox/upload_neo.py [--data-only] [decor ...]
Un décor déjà envoyé et inchangé (même empreinte) n'est pas renvoyé.
Ensuite, avant une publication : python tools/roblox/grant_universe.py <universeId> --neo
"""

import hashlib
import json
import os
import sys
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FOLDER = os.path.join(ROOT, "assets", "meshes", "neo")
OUT = os.path.join(FOLDER, "uploaded.json")
LUA = os.path.join(ROOT, "src", "ServerScriptService", "AI_CORE", "World", "City", "NeoMeshData.lua")

args = sys.argv[1:]
data_only = "--data-only" in args
args = [a for a in args if a != "--data-only"]
manifest = json.load(open(os.path.join(FOLDER, "neo_manifest.json"), encoding="utf-8"))
done = json.load(open(OUT, encoding="utf-8")) if os.path.exists(OUT) else {}


def digest(kind):
    """Empreinte des noms de pièces et de leur géométrie (manifeste) : les octets du FBX changent à chaque export (date, identifiants)."""
    return hashlib.sha1("".join(k + p["hash"] for k, p in manifest[kind].items()).encode()).hexdigest()[:12]


def send(kind):
    from upload_ui_assets import creds, upload

    try:
        return kind, upload(*creds(), os.path.join(FOLDER, kind + ".fbx"), "Model", "model/fbx",
                            "Décor de la ville (AI CORE), généré dans Blender.", done.get(kind, {}).get("id")), None
    except Exception as e:  # noqa: BLE001 — les autres décors continuent
        return kind, None, e


failed = []
if not data_only:
    todo = [k for k in (args or manifest) if done.get(k, {}).get("sha") != digest(k)]
    with ThreadPoolExecutor(3) as pool:
        for kind, asset_id, error in pool.map(send, todo):
            print(f"{kind} : {asset_id or f'ÉCHEC {error}'}", flush=True)
            if asset_id:
                done[kind] = {"id": str(asset_id), "sha": digest(kind)}
                with open(OUT, "w", encoding="utf-8") as f:
                    json.dump(done, f, indent=1, sort_keys=True)
            else:
                failed.append(kind)

num = lambda v: ", ".join(f"{x:g}" for x in v)  # noqa: E731
lines = [
    "--!strict",
    "-- Fichier généré par tools/roblox/upload_neo.py : ne pas modifier à la main.",
    "-- [décor] = { id de l'asset Model, pièces = { [nom] = { taille, centre } } } en studs.",
    "local V = Vector3.new",
    "return {",
]
for kind in sorted(manifest):
    lines.append(f"\t{kind} = {{")
    lines.append(f"\t\tid = {done.get(kind, {}).get('id', 0)},")
    lines.append("\t\tpieces = {")
    for piece, m in manifest[kind].items():
        lines.append(f"\t\t\t{piece} = {{ size = V({num(m['size'])}), center = V({num(m['center'])}) }},")
    lines += ["\t\t},", "\t},"]
lines += ["}", ""]
with open(LUA, "w", encoding="utf-8", newline="\n") as f:
    f.write("\n".join(lines))
print(f"{len(done)} décors en ligne, {len(failed)} en échec {failed or ''}")
sys.exit(bool(failed))
