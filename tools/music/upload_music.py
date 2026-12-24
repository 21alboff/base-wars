"""Загружает музыку в Roblox: python3 tools/music/upload_music.py ФАЙЛ.ogg ИМЯ → номер ассета.

Нужны ROBLOX_API_KEY и ROBLOX_CREATOR_ID (как у tools/hdcloud). Номер вписывается в SoundBank.Music руками.
Roblox даёт загрузить немного звуков в месяц, поэтому грузим только готовое.
"""
import json, os, sys, time, uuid

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "hdcloud"))
from hdcloud import ROBLOX, env, http  # noqa: E402


def upload(path, name):
    key = env("ROBLOX_API_KEY")
    kind = "groupId" if env("ROBLOX_CREATOR_TYPE", False) == "group" else "userId"
    req = {"assetType": "Audio", "displayName": name, "description": "Base Wars music, original",
           "creationContext": {"creator": {kind: env("ROBLOX_CREATOR_ID")}}}
    b = "----snd" + uuid.uuid4().hex
    body = b"".join([
        ("--%s\r\nContent-Disposition: form-data; name=\"request\"\r\n\r\n" % b).encode(), json.dumps(req).encode(), b"\r\n",
        ("--%s\r\nContent-Disposition: form-data; name=\"fileContent\"; filename=\"%s.ogg\"\r\nContent-Type: audio/ogg\r\n\r\n" % (b, name)).encode(),
        open(path, "rb").read(), ("\r\n--%s--\r\n" % b).encode()])
    code, raw, _ = http("POST", ROBLOX + "/assets", {"x-api-key": key, "Content-Type": "multipart/form-data; boundary=" + b}, body, 300)
    if code >= 300:
        sys.exit("ошибка загрузки %d %s" % (code, raw[:300].decode("utf8", "replace")))
    op = json.loads(raw)
    opid = op.get("operationId") or op["path"].split("/")[-1]
    for _ in range(40):
        if op.get("done"):
            res = op.get("response")
            if not res:
                sys.exit("Roblox отклонил звук: %s" % op.get("error"))
            return int(res["assetId"]), (res.get("moderationResult") or {}).get("moderationState")
        time.sleep(3)
        code, raw, _ = http("GET", "%s/operations/%s" % (ROBLOX, opid), {"x-api-key": key})
        op = json.loads(raw)
    sys.exit("Roblox не ответил за две минуты, операция " + opid)


if __name__ == "__main__":
    print(*upload(sys.argv[1], sys.argv[2]))
