"""Проверяет, что левая кисть мушкетёра не отрывается от ствола во всех позах.

Запуск:  LUAU=... python3 tests/preview/musketgrip.py <model.glb модели Pirates_Archer> [допуск, доля роста]
Печатает самый большой зазор по каждому сценарию; код 1, если зазор больше допуска. Нужны luau, numpy, Pillow, pygltflib.
"""
import subprocess, sys
import numpy as np
import rigpose as rp

SCENES = ("walk", "shoot", "attack", "idle", "cheer")


def main():
    rig = rp.Rig(sys.argv[1])
    limit = float(sys.argv[2]) if len(sys.argv) > 2 else 0.03
    names = [rig.g.nodes[j].name for j in rig.skin.joints]
    height = np.ptp(rig.P[:, 1])
    own = lambda bone: (rig.W * (rig.J == names.index(bone))).sum(1) > 0.9
    left, right = own("LeftHand"), own("RightHand")
    grip = rig.P[left].mean(0)
    # правая кисть с мушкетом движется как одно твёрдое тело: по нему находим, где сейчас место левой ладони
    solid, centre = rig.P[right], rig.P[right].mean(0)
    bad = False
    for scene in SCENES:
        out = subprocess.run([rp.LUAU, rp.ROOT + "/tests/preview/skeleton.luau", "-a", "Pirates_Archer", scene],
                             capture_output=True, text=True, check=True).stdout.strip().splitlines()
        worst = 0
        for line in out:
            rots = {}
            for part in filter(None, line.split(";")):
                b, x, y, z = part.split()
                rots[b] = rp.euler(float(x), float(y), float(z))
            V = rig.pose(rots)
            now = V[right]
            U, _, Vt = np.linalg.svd((solid - centre).T @ (now - now.mean(0)))
            D = np.diag([1, 1, np.sign(np.linalg.det(Vt.T @ U.T))])
            place = Vt.T @ D @ U.T @ (grip - centre) + now.mean(0)
            gap = np.linalg.norm(V[left].mean(0) - place)
            worst = max(worst, gap / height)
        bad |= worst > limit
        print("%-7s зазор %.1f%% роста%s" % (scene, worst * 100, "  СЛИШКОМ МНОГО" if worst > limit else ""))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
