"""Движения зверей художника Quaternius (Ultimate Animated Animals, CC0) → src/client/BeastClips.lua.

    python3 tools/hdcloud/beast_clips.py ПАПКА        # в папке Wolf.gltf и Bull.gltf с https://quaternius.com

Клип переводится в каналы BeastPose, а не в кости: место и поворот тела, грудь, таз, шея, голова, хвост и место каждой
стопы. Поэтому он играет на наших моделях с другими пропорциями, а лапы по-прежнему стоят на настоящей земле.
Отсчёт от первого кадра Idle: по нему сняты пропорции BEASTS в creep_sculpt.py.
"""
import base64, json, os, sys

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
CT = {5126: np.float32, 5123: np.uint16, 5121: np.uint8, 5125: np.uint32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
FLIP = np.diag([-1.0, 1.0, -1.0])  # у глТФ перёд +Z, в игре -Z
FPS = 24


def quat(q):
    x, y, z, w = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def ortho(M):
    u, _, vt = np.linalg.svd(M)
    return u @ vt


def angles(R):
    """Углы порядка CFrame.Angles: R = X · Y · Z."""
    return [np.arctan2(-R[1, 2], R[2, 2]), np.arcsin(np.clip(R[0, 2], -1, 1)), np.arctan2(-R[0, 1], R[0, 0])]


class Rig:
    def __init__(self, path):
        self.j = json.load(open(path))
        self.b = [base64.b64decode(b["uri"].split(",")[1]) for b in self.j["buffers"]]
        self.N = self.j["nodes"]
        self.par = {c: i for i, x in enumerate(self.N) for c in x.get("children", [])}
        self.an = {a["name"].split("|")[-1]: a for a in self.j["animations"]}

    def acc(self, i):
        a = self.j["accessors"][i]
        v, n, t = self.j["bufferViews"][a["bufferView"]], NC[a["type"]], CT[a["componentType"]]
        return np.frombuffer(self.b[v["buffer"]], t, a["count"] * n, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, n)

    def length(self, clip):
        return float(max(self.acc(s["input"]).max() for s in self.an[clip]["samplers"]))

    def world(self, clip, t):
        L = [[np.array(x.get("translation", [0, 0, 0]), float), np.array(x.get("rotation", [0, 0, 0, 1]), float), np.array(x.get("scale", [1, 1, 1]), float)] for x in self.N]
        for c in self.an[clip]["channels"]:
            s = self.an[clip]["samplers"][c["sampler"]]
            ix = {"translation": 0, "rotation": 1, "scale": 2}.get(c["target"]["path"])
            if ix is None:
                continue
            T, V = self.acc(s["input"])[:, 0], self.acc(s["output"]).astype(float)
            v = V[0]
            if len(T) > 1:
                k = int(np.clip(np.searchsorted(T, t) - 1, 0, len(T) - 2))
                u = np.clip((t - T[k]) / (T[k + 1] - T[k]), 0, 1)
                b = -V[k + 1] if ix == 1 and V[k] @ V[k + 1] < 0 else V[k + 1]
                v = V[k] + (b - V[k]) * u
            L[c["target"]["node"]][ix] = v / np.linalg.norm(v) if ix == 1 else v
        W = {}

        def w(i):
            if i not in W:
                M = np.eye(4)
                M[:3, :3], M[:3, 3] = quat(L[i][1]) * L[i][2], L[i][0]
                W[i] = w(self.par[i]) @ M if i in self.par else M
            return W[i]
        out = {}
        for i, x in enumerate(self.N):
            M = w(i)
            out[x.get("name")] = (FLIP @ ortho(M[:3, :3]) @ FLIP, FLIP @ M[:3, 3])
        return out


def frame(rig, clip, t, ref, scale, origin):
    W = rig.world(clip, t)
    D = {n: W[n][0] @ ref[n][0].T for n in W}
    # тело — среднее между тазом и грудью
    body = ortho(D["Back"] + D["Torso2"])
    at = np.mean([W[n][1] + D[n] @ (origin - ref[n][1]) for n in ("Back", "Torso2")], 0) - origin
    own = lambda up, n: angles(up.T @ D[n])
    out = {"Body": [*(at * scale), *angles(body)], "Hips": own(body, "Back"), "Chest": own(body, "Torso2"),
           "Neck": own(D["Torso2"], "Neck2"), "Head": own(D["Neck2"], "Head"), "Tail": own(D["Back"], "Tail3"), "TailTip": own(D["Tail3"], "Tail6")}
    for fb, side in (("F", "Front"), ("B", "Back")):
        for lr in "LR":
            ik, low = "IK%sLeg.%s" % (side, lr), "%sLowerLeg.%s" % (side, lr)
            p = (W[ik][1] - ref[ik][1]) * scale
            out[fb + lr] = [*p, angles(D[ik])[0], angles(D[low])[0]]  # место, наклон стопы и голени в мире
    return out


CLIPS = {
    "wolf": ("Wolf", 1.4, (0, 1.571, -0.143), {"Walk": 1, "Gallop": 1, "Attack": 0, "Idle_2_HeadLow": 1, "Idle_HitReact1": 0, "Idle_HitReact2": 0, "Gallop_Jump": 0, "Death": 0}),
    "boar": ("Bull", 0.58, (0, 3.0, 0.0), {"Walk": 1, "Gallop": 1, "Attack_Headbutt": 0, "Idle_Headlow": 1, "Idle_HitReact1": 0, "Idle_HitReact2": 0, "Gallop_Jump": 0, "Death": 0}),
}
ORDER = ["Body", "Chest", "Hips", "Neck", "Head", "Tail", "TailTip", "FL", "FR", "BL", "BR"]


def main():
    src, text = sys.argv[1], []
    for kind, (name, scale, origin, clips) in CLIPS.items():
        rig = Rig(os.path.join(src, name + ".gltf"))
        ref, rows = rig.world("Idle", 0), []
        for clip, loop in clips.items():
            L = rig.length(clip)
            n = max(2, round(L * FPS))
            F = [frame(rig, clip, L * i / n, ref, scale, np.array(origin)) for i in range(n if loop else n + 1)]
            speed = 0
            if loop:  # с какой скоростью должна идти земля: ход стопы, пока она внизу
                v = []
                for leg in ("FL", "FR", "BL", "BR"):
                    P = np.array([f[leg][:3] for f in F])
                    d = (np.roll(P[:, 2], -1) - P[:, 2]) * n / L
                    low = (P[:, 1] < P[:, 1].min() + 0.06) & (np.roll(P[:, 1], -1) < P[:, 1].min() + 0.06)
                    v += list(d[low & (d > 0)])
                speed = float(np.median(v)) if v else 0
            print("%s %-16s %.2f с, %d кадров, скорость %.2f" % (kind, clip, L, len(F), speed))
            body = ",\n".join("\t\t\t{ " + ", ".join(("%.3f" % x).rstrip("0").rstrip(".").replace("-0.", "-.").lstrip("0") or "0" for c in ORDER for x in f[c]).replace("-,", "0,") + " }" for f in F)
            rows.append("\t\t%s = { len = %.3f, loop = %s, speed = %.2f, frames = {\n%s,\n\t\t} },\n" % (clip, L, "true" if loop else "false", speed, body))
        text.append("\t%s = {\n%s\t},\n" % (kind, "".join(rows)))
    with open(os.path.join(ROOT, "src", "client", "BeastClips.lua"), "w", encoding="utf8") as f:
        f.write('-- ModuleScript "BeastClips" -> StarterPlayerScripts.Client\n'
                "-- Движения зверей художника Quaternius (Ultimate Animated Animals, CC0), переведённые в каналы BeastPose.\n"
                "-- Файл пишет tools/hdcloud/beast_clips.py. Кадр: Body (x y z rx ry rz), Chest, Hips, Neck, Head, Tail, TailTip\n"
                "-- (rx ry rz), лапы FL FR BL BR (x y z, наклон стопы, наклон голени). Сдвиги в стадах при scale = 1.\n"
                "return {\n" + "".join(text) + "}\n")


if __name__ == "__main__":
    main()
