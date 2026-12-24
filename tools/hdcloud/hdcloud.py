"""Облачный конвейер HD-моделей: генерация в Meshy → проверка → загрузка в Roblox → список в src/shared/HDAssets.lua.

Работает без Roblox Studio и без вашего компьютера. Нужен только Python 3 (Pillow — по желанию, для листа превью).

Ключи берутся из переменных окружения (в чат и в код их не вставлять):
    MESHY_API_KEY        ключ Meshy (тариф с API)
    ROBLOX_API_KEY       ключ Open Cloud с доступом Assets: Read и Write
    ROBLOX_CREATOR_ID    номер пользователя (или группы) Roblox, которому принадлежит игра
    ROBLOX_CREATOR_TYPE  user (по умолчанию) или group

Команды:
    python3 hdcloud.py generate pilot.json [--out ПАПКА] [--only Prop_Oak,...]   генерация, скачивание .glb и превью
    python3 hdcloud.py check    pilot.json [--out ПАПКА]                         габариты и треугольники каждой модели
    python3 hdcloud.py sheet    pilot.json [--out ПАПКА]                         один лист со всеми превью (sheet.png)
    python3 hdcloud.py upload   pilot.json [--out ПАПКА] [--only ...]            загрузка в Roblox и запись HDAssets.lua

Модель, которую не надо загружать, помечается пустым файлом skip в её папке.
Повторный запуск не трогает готовое: уже сгенерированные и загруженные модели пропускаются.
"""
import argparse, json, os, struct, sys, time, uuid
import urllib.request, urllib.error

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MESHY = "https://api.meshy.ai/openapi/v2"
ROBLOX = "https://apis.roblox.com/assets/v1"


def env(name, required=True):
    v = os.environ.get(name, "").strip()
    if required and not v:
        sys.exit("нет переменной окружения %s" % name)
    return v


def http(method, url, headers=None, body=None, timeout=120):
    req = urllib.request.Request(url, data=body, method=method, headers=headers or {})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return r.status, r.read(), dict(r.headers)
    except urllib.error.HTTPError as e:
        return e.code, e.read(), dict(e.headers or {})


def jobs(manifest, only):
    out = []
    for it in manifest["items"]:
        for i in range(1, int(it.get("variants", 1)) + 1):
            name = it["name"] if i == 1 else "%s_%d" % (it["name"], i)
            if only and name not in only and it["name"] not in only:
                continue
            out.append((name, it))
    return out


# ---------------------------------------------------------------- генерация

def generate(manifest, outdir, only):
    key = env("MESHY_API_KEY")
    auth = {"Authorization": "Bearer " + key, "Content-Type": "application/json"}
    pending = {}
    for name, it in jobs(manifest, only):
        d = os.path.join(outdir, name)
        os.makedirs(d, exist_ok=True)
        if os.path.exists(os.path.join(d, "model.glb")):
            print("%-20s уже есть" % name)
            continue
        task_file = os.path.join(d, "task.json")
        if os.path.exists(task_file):
            pending[name] = json.load(open(task_file))["id"]
            print("%-20s жду начатую задачу" % name)
            continue
        body = dict(manifest.get("meshy", {}))
        body["prompt"] = (it["prompt"] + " " + manifest.get("style", "")).strip()[:800]
        if it.get("polys"):
            body["target_polycount"] = int(it["polys"])
        code, raw, _ = http("POST", MESHY + "/text-to-3d", auth, json.dumps(body).encode())
        if code >= 300:
            print("%-20s ОШИБКА %d: %s" % (name, code, raw[:300].decode("utf8", "replace")))
            continue
        tid = json.loads(raw).get("result") or json.loads(raw).get("id")
        json.dump({"id": tid, "request": body}, open(task_file, "w"), ensure_ascii=False, indent=1)
        pending[name] = tid
        print("%-20s отправлено, задача %s" % (name, tid))

    deadline = time.time() + 45 * 60  # дольше 45 минут не ждём: начатые задачи подхватит следующий запуск
    while pending and time.time() < deadline:
        time.sleep(15)
        for name, tid in list(pending.items()):
            code, raw, _ = http("GET", "%s/tasks/%s" % (MESHY, tid), auth)
            if code >= 300:
                code, raw, _ = http("GET", "%s/text-to-3d/%s" % (MESHY, tid), auth)
            if code >= 300:
                print("%-20s не читается статус (%d)" % (name, code))
                continue
            t = json.loads(raw)
            st = t.get("status")
            if st in ("SUCCEEDED",):
                out = t.get("output") or t
                urls = out.get("model_urls") or t.get("model_urls") or {}
                d = os.path.join(outdir, name)
                ok = download(urls.get("glb"), os.path.join(d, "model.glb"))
                thumb = out.get("thumbnail_url") or t.get("thumbnail_url")
                if thumb:
                    download(thumb, os.path.join(d, "thumb.png"))
                json.dump(t, open(os.path.join(d, "result.json"), "w"), ensure_ascii=False, indent=1)
                print("%-20s готово%s" % (name, "" if ok else ", но .glb не скачался"))
                del pending[name]
            elif st in ("FAILED", "CANCELED", "EXPIRED"):
                print("%-20s не получилось: %s" % (name, json.dumps(t.get("task_error") or t)[:300]))
                os.remove(os.path.join(outdir, name, "task.json"))
                del pending[name]
            else:
                print("%-20s %s %s%%" % (name, st, t.get("progress", "")))
    for name in pending:
        print("%-20s не дождались, запустите generate ещё раз — задача продолжится" % name)


def download(url, path):
    if not url:
        return False
    code, raw, _ = http("GET", url, timeout=300)
    if code >= 300:
        return False
    if path.endswith(".glb") and raw[:4] != b"glTF":
        print("   скачано не .glb (%d байт), файл не сохранён" % len(raw))
        return False
    tmp = path + ".part"
    open(tmp, "wb").write(raw)
    os.replace(tmp, path)  # целиком или никак: оборванное скачивание не выглядит готовой моделью
    return True


# ---------------------------------------------------------------- проверка

def glb_stats(path):
    """Габарит (по атрибутам POSITION, без учёта поворотов узлов) и число треугольников."""
    data = open(path, "rb").read()
    if data[:4] != b"glTF":
        return None
    jlen = struct.unpack_from("<I", data, 12)[0]
    g = json.loads(data[20:20 + jlen])
    lo, hi, tris = [1e9] * 3, [-1e9] * 3, 0
    acc = g.get("accessors", [])
    for mesh in g.get("meshes", []):
        for p in mesh.get("primitives", []):
            a = acc[p["attributes"]["POSITION"]]
            if "min" in a:
                lo = [min(x, y) for x, y in zip(lo, a["min"])]
                hi = [max(x, y) for x, y in zip(hi, a["max"])]
            n = acc[p["indices"]]["count"] if "indices" in p else a["count"]
            tris += n // 3
    return [h - l for l, h in zip(lo, hi)], tris


def check(manifest, outdir, only):
    print("%-20s %8s  %s" % ("модель", "треуг.", "ширина × высота × глубина (glTF, Y вверх)"))
    for name, it in jobs(manifest, only):
        p = os.path.join(outdir, name, "model.glb")
        if not os.path.exists(p):
            print("%-20s   нет файла" % name)
            continue
        s = glb_stats(p)
        if not s:
            print("%-20s   не .glb" % name)
            continue
        size, tris = s
        warn = "  МНОГО" if it.get("polys") and tris > 1.5 * int(it["polys"]) else ""
        print("%-20s %8d  %.2f × %.2f × %.2f%s" % (name, tris, size[0], size[1], size[2], warn))


def sheet(manifest, outdir, only):
    try:
        from PIL import Image, ImageDraw
    except ImportError:
        sys.exit("для листа превью нужен Pillow: pip install pillow")
    items = [(n, os.path.join(outdir, n, "thumb.png")) for n, _ in jobs(manifest, only)]
    items = [(n, p) for n, p in items if os.path.exists(p)]
    if not items:
        sys.exit("превью нет")
    cols, cell = 4, 320
    rows = (len(items) + cols - 1) // cols
    img = Image.new("RGB", (cols * cell, rows * (cell + 28)), (235, 235, 230))
    dr = ImageDraw.Draw(img)
    for i, (n, p) in enumerate(items):
        t = Image.open(p).convert("RGB")
        t.thumbnail((cell - 10, cell - 10))
        x, y = (i % cols) * cell, (i // cols) * (cell + 28)
        img.paste(t, (x + (cell - t.width) // 2, y + 5))
        dr.text((x + 8, y + cell + 6), n, fill=(30, 30, 30))
    path = os.path.join(outdir, "sheet.png")
    img.save(path)
    print("лист превью:", path)


# ---------------------------------------------------------------- загрузка в Roblox

def upload(manifest, outdir, only):
    key = env("ROBLOX_API_KEY")
    creator_id = env("ROBLOX_CREATOR_ID")
    ctype = env("ROBLOX_CREATOR_TYPE", False) or "user"
    creator = {"groupId": creator_id} if ctype == "group" else {"userId": creator_id}
    for name, it in jobs(manifest, only):
        d = os.path.join(outdir, name)
        glb, rec = os.path.join(d, "model.glb"), os.path.join(d, "asset.json")
        if not os.path.exists(glb) or os.path.exists(os.path.join(d, "skip")):
            continue
        saved = json.load(open(rec)) if os.path.exists(rec) else {}
        if saved.get("id"):
            fresh = {k: it[k] for k in ("yaw", "height") if it.get(k)}  # их в списке могли поменять после загрузки
            if any(saved.get(k) != v for k, v in fresh.items()):
                json.dump(dict(saved, **fresh), open(rec, "w"))
            print("%-20s уже загружено" % name)
            continue
        if saved.get("operation"):
            # прошлый запуск отправил файл, но не дождался ответа: продолжаем ждать ту же операцию,
            # а не загружаем второй ассет
            opid, op = saved["operation"], {}
            print("%-20s жду начатую загрузку" % name)
        else:
            opid, op = None, None
        if op is None:
            opid, op = start_upload(key, creator, name, glb)
            if not opid:
                continue
            json.dump({"operation": opid}, open(rec, "w"))
        asset = None
        for _ in range(60):
            if op.get("done"):
                asset = (op.get("response") or {}).get("assetId")
                break
            time.sleep(5)
            code, raw, _ = http("GET", "%s/operations/%s" % (ROBLOX, opid), {"x-api-key": key})
            if code < 300:
                op = json.loads(raw)
        if not asset:
            print("%-20s загрузка ещё идёт или не удалась (операция %s), запустите upload ещё раз" % (name, opid))
            continue
        entry = {"id": int(asset)}
        for k in ("yaw", "height"):
            if it.get(k):
                entry[k] = it[k]
        if it.get("attrs"):
            entry["attrs"] = it["attrs"]
        json.dump(entry, open(rec, "w"))
        print("%-20s ассет %s" % (name, asset))
    write_assets(manifest, outdir)


def start_upload(key, creator, name, glb):
    """Отправляет .glb в Roblox. Возвращает (id операции, первый ответ) или (None, None)."""
    req = {"assetType": "Model", "displayName": name, "description": "Base Wars HD: " + name,
           "creationContext": {"creator": creator}}
    b = "----hdcloud" + uuid.uuid4().hex
    body = b"".join([
        ("--%s\r\nContent-Disposition: form-data; name=\"request\"\r\n\r\n" % b).encode(), json.dumps(req).encode(), b"\r\n",
        ("--%s\r\nContent-Disposition: form-data; name=\"fileContent\"; filename=\"%s.glb\"\r\nContent-Type: model/gltf-binary\r\n\r\n" % (b, name)).encode(),
        open(glb, "rb").read(), ("\r\n--%s--\r\n" % b).encode()])
    code, raw, _ = http("POST", ROBLOX + "/assets", {"x-api-key": key, "Content-Type": "multipart/form-data; boundary=" + b}, body, 300)
    if code >= 300:
        print("%-20s ОШИБКА загрузки %d: %s" % (name, code, raw[:300].decode("utf8", "replace")))
        return None, None
    op = json.loads(raw)
    return (op.get("path") or "").split("/")[-1] or op.get("operationId"), op


def write_assets(manifest, outdir):
    path = os.path.join(ROOT, "src", "shared", "HDAssets.lua")
    entries = {}
    for name, _ in jobs(manifest, None):
        rec = os.path.join(outdir, name, "asset.json")
        if os.path.exists(rec) and not os.path.exists(os.path.join(outdir, name, "skip")):
            entries[name] = json.load(open(rec))
    old = open(path, encoding="utf8").read() if os.path.exists(path) else ""
    head = old.split("return {")[0] if "return {" in old else "-- ModuleScript \"HDAssets\" -> ReplicatedStorage.Shared\n"
    # сохраняем строки, которых нет в этом списке (другие пакеты моделей)
    keep = []
    if "return {" in old:
        for line in old.split("return {", 1)[1].splitlines():
            s = line.strip()
            if s.startswith("[\"") and s.split("\"")[1] not in entries:
                keep.append(line.rstrip())
    lines = keep[:]
    for name in sorted(entries):
        e = entries[name]
        extra = "".join(", %s = %s" % (k, json.dumps(e[k])) for k in ("yaw", "height") if k in e)
        if e.get("attrs"):  # атрибуты оболочки: комната, проём двери (см. HDModels.room)
            extra += ", attrs = { %s }" % ", ".join("%s = %s" % (k, json.dumps(v)) for k, v in sorted(e["attrs"].items()))
        lines.append("\t[\"%s\"] = { id = %d%s }," % (name, e["id"], extra))
    open(path, "w", encoding="utf8").write(head + "return {\n" + "\n".join(lines) + ("\n" if lines else "") + "}\n")
    print("записано:", os.path.relpath(path, ROOT), "(%d моделей)" % len(lines))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("cmd", choices=["generate", "check", "sheet", "upload", "assets"])
    ap.add_argument("manifest")
    ap.add_argument("--out", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "out"))
    ap.add_argument("--only", default="")
    a = ap.parse_args()
    manifest = json.load(open(a.manifest, encoding="utf8"))
    only = set(x for x in a.only.split(",") if x)
    os.makedirs(a.out, exist_ok=True)
    {"generate": generate, "check": check, "sheet": sheet, "upload": upload,
     "assets": lambda m, o, _: write_assets(m, o)}[a.cmd](manifest, a.out, only)


if __name__ == "__main__":
    main()
