"""
Envoie un fichier .rbxl dans une place existante par Open Cloud (Place Publishing API).

Variables d'environnement : ROBLOX_API_KEY (système `universe-places`, opération write,
limité à l'expérience visée).

Usage : python tools/roblox/publish_place.py <universeId> <placeId> <fichier.rbxl> [Saved|Published]

  Saved      (défaut) : enregistre la version dans la place sans la rendre publique.
  Published           : enregistre ET publie la version.
"""

import os
import sys
import urllib.error
import urllib.request

key = os.environ.get("ROBLOX_API_KEY")
if not key or len(sys.argv) < 4 or not (sys.argv[1].isdigit() and sys.argv[2].isdigit()):
    sys.exit("Usage : ROBLOX_API_KEY=... python publish_place.py <universeId> <placeId> <fichier.rbxl> [Saved|Published]")
universe, place, path = sys.argv[1], sys.argv[2], sys.argv[3]
version_type = sys.argv[4] if len(sys.argv) > 4 else "Saved"
if version_type not in ("Saved", "Published"):
    sys.exit("Le type de version doit être Saved ou Published.")

with open(path, "rb") as f:
    data = f.read()
url = f"https://apis.roblox.com/universes/v1/{universe}/places/{place}/versions?versionType={version_type}"
req = urllib.request.Request(
    url, data=data, method="POST",
    headers={"x-api-key": key, "Content-Type": "application/octet-stream"},
)
try:
    with urllib.request.urlopen(req, timeout=300) as r:
        print(r.status, r.read().decode(errors="replace")[:400])
except urllib.error.HTTPError as e:
    print(e.code, e.read().decode(errors="replace")[:600])
    sys.exit(1)
