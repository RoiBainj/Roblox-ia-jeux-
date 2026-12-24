"""
Envoie les icônes (assets/icons/png/*.png, type « Image ») et les sons (assets/sfx/*.wav, type
« Audio ») sur Roblox par Open Cloud, puis écrit les identifiants dans
src/ReplicatedStorage/AI_CORE_Shared/UITheme.lua (tables UITheme.Icons et UITheme.Sounds).

Variables d'environnement (comme tools/roblox/upload_meshes.py) :
    ROBLOX_API_KEY      clé Open Cloud, autorisation « assets » lecture + écriture
    ROBLOX_CREATOR_ID   identifiant de l'utilisateur (ou du groupe) propriétaire
    ROBLOX_CREATOR_TYPE "user" (défaut) ou "group"

Usage :
    python tools/roblox/upload_ui_assets.py icons      # les 28 icônes
    python tools/roblox/upload_ui_assets.py logos      # les logos en couleur
    python tools/roblox/upload_ui_assets.py logos3d fx # logos en relief et images des fonds animés
    python tools/roblox/upload_ui_assets.py sounds     # les sons (attention au quota audio :
                                                       # 10 envois / mois sans vérification d'identité)
    python tools/roblox/upload_ui_assets.py icons sounds
    python tools/roblox/upload_ui_assets.py --write-only   # recopie seulement uploaded_ui.json dans UITheme
Un fichier déjà présent dans assets/uploaded_ui.json n'est pas renvoyé.
Source des règles : https://create.roblox.com/docs/cloud/guides/usage-assets
"""

import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
import uuid

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "uploaded_ui.json")
THEME = os.path.join(ROOT, "src", "ReplicatedStorage", "AI_CORE_Shared", "UITheme.lua")
API = "https://apis.roblox.com/assets/v1"

# fichier son -> catégorie UITheme.Sounds
SOUND_KEYS = {
    "ui_hover": "Hover", "ui_press": "Press", "ui_open": "Open", "ui_close": "Close",
    "ui_success": "Success", "ui_fail": "Fail", "game_collect": "Collect",
    "game_checkpoint": "Checkpoint", "game_hurt": "Hurt", "game_win": "Win",
    "game_start": "GameStart", "game_respawn": "Respawn", "city_door": "Door",
    "city_elevator_ding": "ElevatorDing", "city_elevator_hum": "ElevatorHum",
    "city_teleport": "Teleport", "city_notify": "Notify", "city_zone": "Zone",
}


def creds():
    key = os.environ.get("ROBLOX_API_KEY")
    creator = os.environ.get("ROBLOX_CREATOR_ID")
    if not key or not creator:
        sys.exit("ROBLOX_API_KEY et ROBLOX_CREATOR_ID sont requis.")
    return key, creator, os.environ.get("ROBLOX_CREATOR_TYPE", "user").lower()


def call(key, method, url, body=None, headers=None):
    req = urllib.request.Request(url, data=body, method=method, headers={"x-api-key": key, **(headers or {})})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        raise RuntimeError(f"{method} {url} -> {e.code} {e.read().decode(errors='replace')[:400]}")


def upload(key, creator, ctype, path, asset_type, content_type, description, asset_id=None):
    """Crée un asset, ou ajoute une version à `asset_id` (FBX seulement) ; renvoie l'identifiant."""
    name = os.path.splitext(os.path.basename(path))[0]
    request = {
        "assetType": asset_type,
        "displayName": f"AI_CORE_{name}",
        "description": description,
        "creationContext": {"creator": {("groupId" if ctype == "group" else "userId"): str(creator)}},
    }
    if asset_id:
        request = {k: request[k] for k in ("assetType", "creationContext")} | {"assetId": str(asset_id)}
    boundary = uuid.uuid4().hex
    with open(path, "rb") as f:
        data = f.read()
    body = (
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"request\"\r\n"
        f"Content-Type: application/json\r\n\r\n{json.dumps(request)}\r\n"
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"fileContent\"; filename=\"{os.path.basename(path)}\"\r\n"
        f"Content-Type: {content_type}\r\n\r\n"
    ).encode() + data + f"\r\n--{boundary}--\r\n".encode()
    method, url = ("PATCH", f"{API}/assets/{asset_id}") if asset_id else ("POST", f"{API}/assets")
    op = call(key, method, url, body, {"Content-Type": f"multipart/form-data; boundary={boundary}"})
    op_id = op.get("operationId") or op.get("path", "").split("/")[-1]
    for _ in range(60):
        if op.get("done"):
            break
        time.sleep(2)
        op = call(key, "GET", f"{API}/operations/{op_id}")
    if not op.get("done"):
        raise RuntimeError(f"{name} : opération {op_id} non terminée après 2 min")
    if "error" in op:
        raise RuntimeError(f"{name} : {op['error']}")
    return str(op["response"].get("assetId") or asset_id)


def jobs(groups):
    out = []
    if "icons" in groups:
        folder = os.path.join(ROOT, "assets", "icons", "png")
        for f in sorted(os.listdir(folder)):
            if f.endswith(".png"):
                out.append(("icon", f[:-4], os.path.join(folder, f), "Image", "image/png",
                            "Icône d'interface Roblox AI Studio (blanche, teintée en jeu)."))
    if "logos" in groups:
        folder = os.path.join(ROOT, "assets", "logos", "png")
        for f in sorted(os.listdir(folder)):
            if f.endswith(".png"):
                out.append(("logo", f[:-4], os.path.join(folder, f), "Image", "image/png",
                            "Logo d'interface en couleur."))
    if "logos3d" in groups:  # remplacent les logos plats du même nom (les anciens identifiants restent notés)
        folder = os.path.join(ROOT, "assets", "logos", "png3d")
        for f in sorted(os.listdir(folder)):
            if f.endswith(".png"):
                out.append(("logo", "v2_" + f[:-4], os.path.join(folder, f), "Image", "image/png",
                            "Logo d'interface en relief."))
    if "fx" in groups:
        folder = os.path.join(ROOT, "assets", "fx")
        for f in sorted(os.listdir(folder)):
            if f.endswith(".png"):
                out.append(("fx", f[:-4], os.path.join(folder, f), "Image", "image/png",
                            "Image des fonds animés de l'interface."))
    if "sounds" in groups:
        folder = os.path.join(ROOT, "assets", "sfx")
        for f in sorted(os.listdir(folder)):
            if f.endswith(".wav") and f[:-4] in SOUND_KEYS:
                out.append(("sound", f[:-4], os.path.join(folder, f), "Audio", "audio/wav",
                            "Son d'interface / de jeu Roblox AI Studio (synthétisé)."))
    return out


def write_theme(done):
    with open(THEME, encoding="utf-8") as f:
        text = f.read()
    changed = 0
    for entry, asset_id in done.items():
        kind, name = entry.split(":", 1)
        name = name.removeprefix("v2_")  # v2_ : remplace la première version
        lua_key = f'["{name}"]' if "-" in name else name
        if kind == "sound":
            lua_key = SOUND_KEYS[name]
        pattern = re.compile(r"(\n\t" + re.escape(lua_key) + r' = )"[^"\n]*"')
        new, n = pattern.subn(lambda m: f'{m.group(1)}"rbxassetid://{asset_id}"', text, count=1)
        if n != 1:
            print(f"ATTENTION : clé {lua_key} introuvable dans UITheme.lua")
            continue
        text = new
        changed += 1
    with open(THEME, "w", encoding="utf-8") as f:
        f.write(text)
    print(f"UITheme.lua : {changed} identifiants écrits")


def main():
    args = sys.argv[1:]
    done = json.load(open(OUT, encoding="utf-8")) if os.path.exists(OUT) else {}
    if args == ["--write-only"]:
        write_theme(done)
        return 0
    groups = set(args) or {"icons"}
    unknown = groups - {"icons", "logos", "logos3d", "fx", "sounds"}
    if unknown:
        sys.exit(f"Groupe inconnu : {', '.join(sorted(unknown))} (icons, logos, logos3d, fx, sounds)")
    key, creator, ctype = creds()
    failed = []
    for kind, name, path, asset_type, content_type, description in jobs(groups):
        entry = f"{kind}:{name}"
        if entry in done:
            print(f"{entry} : déjà envoyé ({done[entry]})")
            continue
        try:
            done[entry] = upload(key, creator, ctype, path, asset_type, content_type, description)
            print(f"{entry} : {done[entry]}")
            with open(OUT, "w", encoding="utf-8") as f:
                json.dump(done, f, indent=2)
        except Exception as e:  # noqa: BLE001 — on continue avec les autres fichiers
            failed.append(entry)
            print(f"{entry} : ÉCHEC {e}")
    write_theme(done)
    print(f"\n{len(done)} envoyés au total, {len(failed)} en échec {failed if failed else ''}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
