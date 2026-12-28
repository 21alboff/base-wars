"""Песок арены качается заранее по номерам из ArenaHub: они обязаны совпадать с материалом. Запуск: python3 tests/arenasand.py"""
import json
import re
import sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent
maps = json.loads((root / "assets/materials/ArenaSand.model.json").read_text(encoding="utf-8"))["properties"]
want = {re.sub(r"\D", "", maps[k]) for k in ("ColorMap", "NormalMap", "RoughnessMap")}
line = re.search(r"^local SAND = \{(.*)\}", (root / "src/client/ArenaHub.client.lua").read_text(encoding="utf-8"), re.M)
if not line or set(re.findall(r"\d+", line[1])) != want:
    sys.exit("ОШИБКА: номера песка в ArenaHub не те, что в ArenaSand.model.json: " + ", ".join(sorted(want)))
print("песок арены: номера картинок совпадают")
