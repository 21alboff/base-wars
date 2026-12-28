"""Рисует сцену, собранную заглушкой Roblox API, в PNG. Простой растеризатор с буфером глубины.

Запуск:  python3 tests/preview/render.py <сценарий> <папка для картинок>
Сценарии описаны в tests/preview/driver.luau. Нужны luau (в PATH или LUAU=...), numpy и Pillow.
"""
import glob
import math, os, re, subprocess, sys, tempfile
import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
LUAU = os.environ.get("LUAU", "luau")

MODULES = {
    "Profiles": "tests/preview/profiles_stub.luau",
    "Config": "src/shared/Config.lua",
    "BattleSim": "src/shared/BattleSim.lua",
    "MapGeo": "src/shared/MapGeo.lua",
    "Races": "src/shared/Races.lua",
    "NecroShapes": "src/shared/NecroShapes.lua",
    "HDAssets": "src/shared/HDAssets.lua",
    "UnitAnimator": "src/shared/UnitAnimator.lua",
    "UnitSkeleton": "src/shared/UnitSkeleton.lua",
    "LiteMode": "src/client/LiteMode.lua",
    "LightProfiles": "src/shared/LightProfiles/init.lua",
    "LightDirector": "src/client/LightDirector.lua",
    "Lobby": "src/shared/LightProfiles/Lobby.lua",
    "Kingdom": "src/shared/LightProfiles/Kingdom.lua",
    "Midnight": "src/shared/LightProfiles/Midnight.lua",
    "Temple": "src/shared/LightProfiles/Temple.lua",
    "Pirates": "src/shared/LightProfiles/Pirates.lua",
    "HypogeumLight": "src/shared/LightProfiles/Hypogeum.lua",
    "ArenaLight": "src/shared/LightProfiles/Arena.lua",
    "ArenaNight": "src/shared/LightProfiles/ArenaNight.lua",
    "ArenaHub": "src/client/ArenaHub.client.lua",
    "ArenaGuide": "src/client/ArenaGuide.client.lua",
    "UiFit": "src/client/UiFit.lua",
    "OneWindow": "src/client/OneWindow.lua",
    "CoreCorner": "src/client/CoreCorner.lua",
    "Theme": "src/client/Theme.lua",
    "Modes": "src/shared/Modes.lua",
    "Parties": "src/shared/Parties.lua",
    "Friends": "src/client/Friends.lua",
    "ModeSelect": "src/client/ModeSelect.lua",
    "Rooms": "src/server/Rooms.lua",
    "DraftUI": "src/client/DraftUI.client.lua",
    "ArcBar": "src/client/ArcBar.lua",
    "Glass": "src/client/Glass.lua",
    "LevelOrb": "src/client/LevelOrb.lua",
    "HintTip": "src/client/HintTip.lua",
    "ShopList": "src/shared/ShopList.lua",
    "UpgradeWindow": "src/client/UpgradeWindow.lua",
    "NewsQueue": "src/client/NewsQueue.lua",
    "GoblinLife": "src/client/GoblinLife.client.lua",
    "OgreLife": "src/client/OgreLife.client.lua",
    "SkillFilm": "src/client/SkillFilm.lua",
    "SkillFilms": "src/shared/SkillFilms.lua",
    "SkillPoses": "src/shared/SkillPoses.lua",
    "HeroClones": "src/shared/HeroClones.lua",
    "CloneShow": "src/client/CloneShow.client.lua",
    "HeroGhost": "src/client/HeroGhost.lua",
    "UltBody": "src/client/UltBody.lua",
    "UltShow": "src/client/UltShow.client.lua",
    "FormShow": "src/client/FormShow.client.lua",
    "ArmyChoice": "src/client/ArmyChoice.lua",
    "ArmyScore": "src/client/ArmyScore.lua",
    "CardStage": "src/client/CardStage.lua",
    "ItemStage": "src/client/ItemStage.lua",
    "SealPrice": "src/client/SealPrice.lua",
    "SetCover": "src/client/SetCover.lua",
    "BuildingLooks": "src/shared/BuildingLooks.lua",
    "LookDraw": "src/client/LookDraw.lua",
    "LookHouses": "src/client/LookHouses.lua",
    "LookRooms": "src/shared/LookRooms.lua",
    "LookPictures": "src/shared/LookPictures.lua",
    "LookStock": "src/server/HomeBase/LookStock.lua",
    "ArchitectUI": "src/client/ArchitectUI.client.lua",
    "Architect": "src/server/HomeBase/Architect.lua",
    "EmotePoses": "src/client/EmotePoses.lua",
    "Grounding": "src/shared/Grounding.lua",
    "GroundRigs": "src/shared/GroundRigs.lua",
    "GateLift": "src/shared/GateLift.lua",
    "CardScenes": "src/shared/CardScenes.lua",
    "ArmyAdvice": "src/shared/ArmyAdvice.lua",
    "LevelUpRules": "src/shared/LevelUpRules.lua",
    "XpShow": "src/client/XpShow.lua",
    "LevelShow": "src/client/LevelShow.lua",
    "GameFX": "src/client/GameFX.client.lua",
    "BlazeTex": "src/client/BlazeTex.lua",
    "BlazeFx": "src/client/BlazeFx.lua",
    "SkillShow": "src/client/SkillShow.lua",
    "LevelUpFX": "src/client/LevelUpFX.client.lua",
    "SkillsUI": "src/client/SkillsUI.client.lua",
    "ShopUI": "src/client/ShopUI.client.lua",
    "LaneDefenseUI": "src/client/LaneDefenseUI.client.lua",
    "CooldownDial": "src/client/CooldownDial.lua",
    "HornUI": "src/client/HornUI.client.lua",
    "BattleMap": "src/client/BattleMap.client.lua",
    "HomeWorkers": "src/client/HomeWorkers.client.lua",
    "HomeResidents": "src/client/HomeResidents.client.lua",
    "HomePlay": "src/client/HomePlay.client.lua",
    "HomeWorld": "src/client/HomeWorld.client.lua",
    "HomeTour": "src/client/HomeTour.lua",
    "HomePlots": "src/client/HomePlots.client.lua",
    "HomeQuestUI": "src/client/HomeQuestUI.client.lua",
    "HomeQuest": "src/shared/HomeQuest.lua",
    "Quest": "src/server/HomeBase/Quest.lua",
    "Works": "src/server/Visuals/Homes/Works.lua",
    "QuestGoblin": "src/server/Visuals/QuestGoblin.lua",
    "HomeBaseUI": "src/client/HomeBaseUI.client.lua",
    "ProfileClient": "src/client/ProfileClient.lua",
    "MatchRewardUI": "src/client/MatchRewardUI.client.lua",
    "CollectionUI": "src/client/CollectionUI.client.lua",
    "LobbyShopUI": "src/client/LobbyShopUI.client.lua",
    "Economy": "src/shared/Economy.lua",
    "ShopProducts": "src/shared/ShopProducts.lua",
    "StatsUI": "src/client/StatsUI.client.lua",
    "PlayerStats": "src/shared/PlayerStats.lua",
    "TutorialUI": "src/client/TutorialUI.client.lua",
    "IntroUI": "src/client/IntroUI.client.lua",
    "Intro": "src/shared/Intro.lua",
    "Tutorial": "src/shared/Tutorial.lua",
    "SoundBank": "src/shared/SoundBank.lua",
    "SoundLoader": "src/shared/SoundLoader.lua",
    "BattleFX": "src/client/BattleFX.client.lua",
    "StrikeFx": "src/client/StrikeFx.lua",
    "FxShapes": "src/shared/FxShapes.lua",
    "HitPunch": "src/client/HitPunch.lua",
    "DamageJuice": "src/shared/DamageJuice.lua",
    "HealthJuice": "src/client/HealthJuice.lua",
    "DamageNumbers": "src/client/DamageNumbers.lua",
    "NoteText": "src/client/NoteText.lua",
    "HealShow": "src/client/HealShow.client.lua",
    "ArmyBars": "src/client/ArmyBars.client.lua",
    "CreepBars": "src/client/CreepBars.client.lua",
    "Ambience": "src/client/Ambience.client.lua",
    "GrassRules": "src/shared/GrassRules.lua",
    "CanopyRules": "src/shared/CanopyRules.lua",
    "Canopy": "src/client/Canopy.client.lua",
    "Grass": "src/client/Grass.client.lua",
    "WaterRules": "src/shared/WaterRules.lua",
    "Water": "src/client/Water.client.lua",
    "PortalRules": "src/shared/PortalRules.lua",
    "PortalArt": "src/shared/PortalArt.lua",
    "LobbyPortals": "src/client/LobbyPortals.client.lua",
    "Puppet": "src/client/Puppet.lua",
    "LobbyLife": "src/client/LobbyLife.client.lua",
    "KingdomLife": "src/client/HomeLife/KingdomLife.lua",
    "MidnightLife": "src/client/HomeLife/MidnightLife.lua",
    "TempleLife": "src/client/HomeLife/TempleLife.lua",
    "PiratesLife": "src/client/HomeLife/PiratesLife.lua",
    "LobbyFolkClient": "src/client/LobbyFolk.client.lua",
    "LobbyFolkRules": "src/shared/LobbyFolkRules.lua",
    "LobbyLifeRules": "src/shared/LobbyLifeRules.lua",
    "BirdShapes": "src/shared/BirdShapes.lua",
    "BattleServer": "src/server/BattleServer.server.lua",
    "TableFigures": "src/client/TableFigures.lua",
    "Visuals": "src/server/Visuals/init.lua",
    "HouseStandins": "tests/preview/houses_standins.luau",
    "Army": "src/shared/Army.lua",
    "ArmyPower": "src/shared/ArmyPower.lua",
    "HomeBaseRules": "src/shared/HomeBaseRules.lua",
    "HomeWorlds": "src/shared/HomeWorlds/init.lua",
    "Homes": "src/server/Visuals/Homes/init.lua",
    "KingdomHome": "src/shared/HomeWorlds/KingdomHome.lua",
    "KingdomLand": "src/server/Visuals/Homes/KingdomLand.lua",
    "MidnightHome": "src/shared/HomeWorlds/MidnightHome.lua",
    "MidnightLand": "src/server/Visuals/Homes/MidnightLand.lua",
    "TempleHome": "src/shared/HomeWorlds/TempleHome.lua",
    "TempleLand": "src/server/Visuals/Homes/TempleLand.lua",
    "PiratesHome": "src/shared/HomeWorlds/PiratesHome.lua",
    "PiratesLand": "src/server/Visuals/Homes/PiratesLand.lua",
    "HomeBase": "src/server/HomeBase/init.lua",
    "HeroCombat": "src/shared/HeroCombat.lua",
    "Heroes": "src/server/Heroes/init.lua",
    "CreepShapes": "src/shared/CreepShapes.lua",
    "CampShapes": "src/shared/CampShapes.lua",
    "Creeps": "src/server/Heroes/Creeps.lua",
    "Rewards": "src/shared/Rewards.lua",
    "OgreFight": "src/server/OgreFight.lua",
    "OgreRules": "src/shared/OgreRules.lua",
    "OgrePose": "src/client/OgrePose.lua",
    "OgreClips": "src/client/OgreClips.lua",
    "OgreShow": "src/client/OgreShow.lua",
    "HeroLevels": "src/shared/HeroLevels.lua",
    "HeroMotion": "src/shared/HeroMotion.lua",
    "Skills": "src/server/Heroes/Skills.lua",
    "Sight": "src/shared/Sight.lua",
    "HandGrip": "src/shared/HandGrip.lua",
    "LaneDefense": "src/server/LaneDefense.lua",
    "BotHero": "src/server/BotHero.lua",
    "TreeTrunks": "src/server/TreeTrunks.lua",
    "Ground": "src/server/Ground.lua",
    "BotBrain": "src/shared/BotBrain.lua",
    "BotSkills": "src/shared/BotSkills.lua",
    "HeroUpgrades": "src/shared/HeroUpgrades.lua",
    "ProfileSchema": "src/shared/ProfileSchema.lua",
    "MatchRewards": "src/shared/MatchRewards.lua",
    "Cosmetics": "src/server/Cosmetics.lua",
    "TrialRules": "src/shared/TrialRules.lua",
    "TrialBosses": "src/shared/TrialBosses.lua",
    "TrialBoss": "src/client/TrialBoss.client.lua",
    "NightHero": "src/client/NightHero.client.lua",
    "MatchIntroRules": "src/shared/MatchIntroRules.lua",
    "MatchIntro": "src/server/MatchIntro.lua",
    "MatchIntroClient": "src/client/MatchIntro.client.lua",
    "MatchIntroStory": "src/client/MatchIntroStory.lua",
    "IntroRig": "src/shared/IntroRig.lua",
    "IntroBones": "tests/preview/introbones.luau",
    "CreepLife": "src/client/CreepLife.client.lua",
    "BossLife": "src/client/BossLife.client.lua",
    "BossFeet": "src/client/BossFeet.lua",
    "BeastPose": "src/client/BeastPose.lua",
    "BeastClips": "src/client/BeastClips.lua",
    "GiantPose": "src/client/GiantPose.lua",
    "ForestPose": "src/client/ForestPose.lua",
    "ForestClips": "src/client/ForestClips.lua",
    "BossActs": "src/client/BossActs.lua",
    "BossClips": "src/client/BossClips.lua",
    "RobotFx": "src/client/RobotFx.lua",
    "GravediggerFx": "src/client/GravediggerFx.lua",
    "YetiFx": "src/client/YetiFx.lua",
    "CityFx": "src/client/CityFx.lua",
    "CircusFx": "src/client/CircusFx.lua",
    "CircusShow": "src/client/CircusShow.lua",
    "CircusRules": "src/shared/CircusRules.lua",
    "CircusShapes": "src/shared/CircusShapes.lua",
    "Circus": "src/server/Trials/Circus.lua",
    "BossStyles": "src/client/BossStyles.lua",
    "BossMaze": "src/client/BossMaze.lua",
    "ThroneShow": "src/client/ThroneShow.lua",
    "PorterClips": "src/client/PorterClips.lua",
    "BossPuppet": "src/client/BossPuppet.lua",
    "Audio": "src/client/Audio.client.lua",
    "BossSign": "src/client/BossSign.lua",
    "BossSigns": "src/shared/BossSigns.lua",
    "CreepShow": "src/client/CreepShow.lua",
    "BossFx": "src/client/BossFx.lua",
    "ZoneShow": "src/client/ZoneShow.lua",
    "TrialUI": "src/client/TrialUI.client.lua",
    "Trials": "src/server/Trials/init.lua",
    "Build": "src/server/Trials/Build.lua",
    "Hypogeum": "src/server/Trials/Hypogeum.lua",
    "ArenaHD": "src/server/Trials/ArenaHD.lua",
    "ArenaArmsShapes": "src/shared/ArenaArmsShapes.lua",
    "ArenaWeapons": "src/shared/ArenaWeapons.lua",
    "ArmouryUI": "src/client/ArmouryUI.client.lua",
    "ArenaShapes": "src/shared/ArenaShapes.lua",
    "Arena": "src/server/Trials/Arena.lua",
    "ArenaMap": "src/shared/ArenaMap.lua",
    "ArenaRules": "src/shared/ArenaRules.lua",
    "ArenaCrowd": "src/client/ArenaCrowd.lua",
    "ArenaWallView": "src/client/ArenaWallView.lua",
    "BossView": "src/client/BossView.lua",
    "BossViewRules": "src/shared/BossViewRules.lua",
    "PaladinRules": "src/shared/PaladinRules.lua",
    "Paladin": "src/server/Trials/Paladin.lua",
    "PaladinFx": "src/client/PaladinFx.lua",
    "MinotaurRules": "src/shared/MinotaurRules.lua",
    "Minotaur": "src/server/Trials/Minotaur.lua",
    "RobotRules": "src/shared/RobotRules.lua",
    "CityRules": "src/shared/CityRules.lua",
    "City": "src/server/Trials/City.lua",
    "Robot": "src/server/Trials/Robot.lua",
    "GravediggerRules": "src/shared/GravediggerRules.lua",
    "YetiRules": "src/shared/YetiRules.lua",
    "Yeti": "src/server/Trials/Yeti.lua",
    "Gravedigger": "src/server/Trials/Gravedigger.lua",
    "Monsters": "src/server/Trials/Monsters.lua",
}
if os.path.exists(os.path.join(ROOT, "tests/preview/hdreal.luau")):
    MODULES["HDReal"] = "tests/preview/hdreal.luau"
for f in sorted(os.listdir(os.path.join(ROOT, "src/server/Visuals"))) if os.path.isdir(os.path.join(ROOT, "src/server/Visuals")) else []:
    if f.endswith(".lua") and f != "init.lua":
        MODULES[f[:-4]] = "src/server/Visuals/" + f

REQ = re.compile(r"require\(((?:[^()]|\([^()]*\))*)\)")


def bundle(scenario, driver="tests/preview/driver.luau", out="tests/preview/_bundle.luau"):
    # driver и out — свои у tests/roomflow.py
    parts = [open(os.path.join(ROOT, "tests/preview/shim.luau"), encoding="utf8").read()]
    parts.append("local __MODULES, __CACHE = {}, {}\nlocal function __req(n)\n\tif __CACHE[n] == nil then\n\t\tassert(__MODULES[n], 'нет модуля ' .. n)\n\t\t__CACHE[n] = __MODULES[n]()\n\tend\n\treturn __CACHE[n]\nend\n")

    alias = {}

    def fix(src):
        def sub(m):
            expr = m.group(1)
            names = re.findall(r'"([A-Za-z_]\w*)"', expr) or re.findall(r"\.([A-Za-z_]\w*)", expr)
            return '__req("%s")' % alias.get(names[-1], names[-1])
        return REQ.sub(sub, src)

    for name, path in MODULES.items():
        if path.endswith("LightProfiles/init.lua"):  # эти два имени заняты постройками Арены
            alias = dict(Hypogeum="HypogeumLight", Arena="ArenaLight")
        else:
            alias = {}
        src = open(os.path.join(ROOT, path), encoding="utf8").read()
        if name == "BossClips":  # клипы лежат папкой модулей: здесь это таблица
            data = "\n".join("folder.%s = (function()\n%s\nend)()" % (os.path.basename(p)[:-4], open(p, encoding="utf8").read()) for p in sorted(glob.glob(os.path.join(ROOT, "src/client/BossClipData/*.lua"))))
            for a, b in (('local folder = script.Parent:WaitForChild("BossClipData")', "local folder = {}\n" + data),
                         ("folder:FindFirstChild(look)", "folder[look]"), ("require(folder:WaitForChild(look))", "folder[look]")):
                assert a in src, a
                src = src.replace(a, b)
        src = fix(src)
        parts.append("__MODULES[%r] = function()\nlocal script = {}\n%s\nend\n" % (name, src))
    drv = fix(open(os.path.join(ROOT, driver), encoding="utf8").read())
    scenario, _, race = scenario.partition("@")
    parts.append("local SCENARIO = %r\nlocal RACE = %s\n%s\n" % (scenario, ("%r" % race) if race else "nil", drv))
    out = os.path.join(ROOT, out)
    open(out, "w", encoding="utf8").write("\n".join(parts))
    return out


TERRAIN_COLORS = {
    "Grass": (0.36, 0.52, 0.22), "LeafyGrass": (0.30, 0.46, 0.20), "Ground": (0.45, 0.36, 0.25), "Mud": (0.33, 0.26, 0.19),
    "Sand": (0.76, 0.70, 0.52), "Rock": (0.45, 0.45, 0.44), "Slate": (0.36, 0.37, 0.39), "Snow": (0.93, 0.94, 0.96),
    "Cobblestone": (0.52, 0.50, 0.46), "Pavement": (0.58, 0.57, 0.54), "Water": (0.20, 0.42, 0.55), "Limestone": (0.72, 0.69, 0.60),
    "Salt": (0.60, 0.57, 0.45), "Basalt": (0.25, 0.25, 0.27), "Sandstone": (0.70, 0.60, 0.42),
}


# Сколько проверок сценарий обязан пройти: пропавшая проверка — тоже поломка. Добавили или убрали проверки — поправьте число.
CHECKS = {"lobby": 193}


def failures(scenario, out):
    """Поломки, которые сценарий напечатал, но код выхода остался 0: проверка внутри матча падает под xpcall самой игры
    (runMatch), и та принимает её за сбой матча, а все следующие проверки молча пропадают (отчёт dot 233)."""
    bad = [l for l in out.splitlines() if l.startswith("-- ") and re.search(r": НЕТ |Матч прерван", l)]
    need = CHECKS.get(scenario)
    if need:
        found = re.search(r": проверок (\d+)", out)
        n = int(found.group(1)) if found else 0
        if n < need:
            bad.append("-- %s: проверок %d, а должно быть не меньше %d" % (scenario, n, need))
    return bad


def load(scenario):
    name = scenario.partition("@")[0]
    with open(os.path.join(ROOT, "tests/preview/driver.luau"), encoding="utf8") as f:
        known = set(re.findall(r'SCENARIO == "(\w+)"', f.read())) | set(VIEWS)
    if name not in known:
        raise SystemExit("нет такого сценария: %s. Есть: %s" % (name, ", ".join(sorted(known))))
    with tempfile.TemporaryDirectory() as tmp:  # у каждого запуска свой файл: два сразу не портят друг друга
        b = bundle(scenario, out=os.path.join(tmp, "bundle.luau"))
        res = subprocess.run([LUAU, b], capture_output=True, text=True, cwd=tmp)
    bad = failures(scenario, res.stdout) if res.returncode == 0 else []
    if bad:
        sys.stderr.write("\n".join(bad) + "\n")
        raise SystemExit("проверка не удалась")
    if res.returncode == 0 and not VIEWS.get(scenario.partition("@")[0]):
        # сценарий-проверка без картинки (например, lobby): печатаем его отчёт и выходим
        sys.stdout.write("".join(l + "\n" for l in res.stdout.splitlines() if l.startswith("-- ")))
        raise SystemExit(0)
    if res.returncode != 0 or "|" not in res.stdout:
        sys.stderr.write(res.stdout[-3000:] + res.stderr[-3000:])
        raise SystemExit("сборка сцены не удалась")
    parts, terrain, info = [], [], []
    for line in res.stdout.splitlines():
        f = line.split("|")
        if f[0] not in ("P", "T"):
            info.append(line)
            continue
        size = np.array(list(map(float, f[3].split(","))))
        pos = np.array(list(map(float, f[4].split(","))))
        rot = np.array(list(map(float, f[5].split(",")))).reshape(3, 3)
        colr = tuple(map(float, f[6].split(",")))
        rec = dict(cls=f[1], shape=f[2], size=size, pos=pos, rot=rot, color=colr, transp=float(f[7]), mat=f[8])
        (parts if f[0] == "P" else terrain).append(rec)
    return parts, terrain, info


def creep_mesh(line, src):
    """Подробная модель существа в позе сцены: строка «-- creep|модель|масштаб|кость матрица;...» → вершины, грани, цвета."""
    from creeps import skin
    from rigpose import Rig
    _, name, scale, rest = line.split("|")
    rig = Rig(os.path.join(src, name, "model.glb"))
    if name.startswith("Boss_"):  # у боссов с клипами ноль модели на полу, а не в середине туловища
        rig.P[:, 1] -= {"Boss_Robot": 5.6, "Boss_Gravedigger": 5.5, "Boss_Yeti": 5.6, "Boss_Fakir": 5, "Boss_Juggler": 3, "Boss_Drummer": 4}.get(name, 8)
    rig.P = rig.P * float(scale)
    mats = {}
    for part in rest.split(";"):
        b, *nums = part.split()
        v = np.array(nums, float)
        M = np.eye(4)
        M[:3, 3], M[:3, :3] = v[:3], v[3:].reshape(3, 3)
        mats[b] = M
    uv = rig.UV[rig.I].mean(1)
    h, w, _ = rig.tex.shape
    col = rig.tex[np.clip((uv[:, 1] * h).astype(int), 0, h - 1), np.clip((uv[:, 0] * w).astype(int), 0, w - 1)] / 255.0
    return skin(rig, mats), rig.I, col


UNIT_BOX = np.array([[x, y, z] for x in (-.5, .5) for y in (-.5, .5) for z in (-.5, .5)])
BOX_FACES = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]


def prism(n):
    # цилиндр Roblox: ось вдоль X
    v, tris = [], []
    for i in range(n):
        a = 2 * math.pi * i / n
        v.append((-.5, .5 * math.cos(a), .5 * math.sin(a)))
        v.append((.5, .5 * math.cos(a), .5 * math.sin(a)))
    v.append((-.5, 0, 0)); v.append((.5, 0, 0))
    for i in range(n):
        j = (i + 1) % n
        tris += [(2 * i, 2 * j, 2 * j + 1), (2 * i, 2 * j + 1, 2 * i + 1), (2 * n, 2 * j, 2 * i), (2 * n + 1, 2 * i + 1, 2 * j + 1)]
    return np.array(v), tris


def sphere(seg, rings):
    v, tris = [(0, .5, 0)], []
    for r in range(1, rings):
        ph = math.pi * r / rings
        for s in range(seg):
            th = 2 * math.pi * s / seg
            v.append((.5 * math.sin(ph) * math.cos(th), .5 * math.cos(ph), .5 * math.sin(ph) * math.sin(th)))
    v.append((0, -.5, 0))
    last = len(v) - 1
    for s in range(seg):
        t = (s + 1) % seg
        tris.append((0, 1 + t, 1 + s))
        tris.append((last, last - seg + s, last - seg + t))
    for r in range(rings - 2):
        for s in range(seg):
            t = (s + 1) % seg
            a, b, c, d = 1 + r * seg + s, 1 + r * seg + t, 1 + (r + 1) * seg + s, 1 + (r + 1) * seg + t
            tris += [(a, b, d), (a, d, c)]
    return np.array(v), tris


# клин Roblox: высокая сторона сзади (+Z), скат спускается вперёд (-Z)
WEDGE = np.array([(-.5, -.5, -.5), (.5, -.5, -.5), (-.5, -.5, .5), (.5, -.5, .5), (-.5, .5, .5), (.5, .5, .5)])
WEDGE_TRIS = [(0, 1, 3), (0, 3, 2), (2, 3, 5), (2, 5, 4), (0, 4, 5), (0, 5, 1), (0, 2, 4), (1, 5, 3)]

PRISM = {n: prism(n) for n in (6, 12, 40)}
SPHERE = {k: sphere(*k) for k in ((6, 4), (10, 6), (32, 18))}


def build_mesh(parts, terrain):
    V, T, Cc = [], [], []

    def add(verts, tris, color):
        base = sum(len(v) for v in V)
        V.append(verts)
        T.append(np.array(tris) + base)
        Cc.append(np.tile(np.array(color), (len(tris), 1)))

    for p in parts:
        if p["transp"] >= 0.85:
            continue
        s = p["size"]
        if p["cls"] == "WedgePart":
            lv, tris = WEDGE * s, WEDGE_TRIS
        elif p["shape"] == "Ball":
            lv, tris = SPHERE[(32, 18) if s[0] > 20 else (10, 6) if s[0] > 2.5 else (6, 4)]
            lv = lv * min(s)
        elif p["shape"] == "Cylinder":
            lv, tris = PRISM[40 if max(s[1], s[2]) > 15 else 12 if max(s[1], s[2]) > 1.2 else 6]
            lv = lv * np.array([s[0], min(s[1], s[2]), min(s[1], s[2])])
        else:
            lv = UNIT_BOX * s
            tris = []
            for a, b, c, d in BOX_FACES:
                tris += [(a, b, c), (a, c, d)]
        add(lv @ p["rot"].T + p["pos"], tris, p["color"])

    # рельеф: по столбикам строим сетку высот
    cols, water = {}, []
    for t in terrain:
        s, c = t["size"], t["pos"]
        if t["mat"] == "Water":
            water.append(t)
            continue
        if t["shape"] != "B" or abs(s[0] - s[2]) > 0.01 or s[0] > 8:
            lv = UNIT_BOX * s
            tris = []
            for a, b, cc, d in BOX_FACES:
                tris += [(a, b, cc), (a, cc, d)]
            add(lv @ t["rot"].T + c, tris, TERRAIN_COLORS.get(t["mat"], (.5, .5, .5)))
            continue
        # крупная клетка (дальний рельеф лобби) — четыре мелких, чтобы сетка сшилась без щелей
        for dx in ((-2, 2) if s[0] == 8 else (0,)):
            for dz in ((-2, 2) if s[0] == 8 else (0,)):
                cols[(round(c[0] + dx, 2), round(c[2] + dz, 2))] = (c[1] + s[1] / 2, t["mat"], 4 if s[0] == 8 else s[0])
    if cols:
        step = next(iter(cols.values()))[2]
        verts, tris, colors, idx = [], [], [], {}
        for (x, z), (h, m, _) in cols.items():
            idx[(x, z)] = len(verts)
            verts.append((x, h, z))
        for (x, z), (h, m, _) in cols.items():
            a = idx[(x, z)]
            b = idx.get((round(x + step, 2), z)); c = idx.get((x, round(z + step, 2))); d = idx.get((round(x + step, 2), round(z + step, 2)))
            if b is not None and c is not None and d is not None:
                tris += [(a, c, d), (a, d, b)]
                colors += [TERRAIN_COLORS.get(m, (.5, .5, .5))] * 2
        base = sum(len(v) for v in V)
        V.append(np.array(verts)); T.append(np.array(tris) + base); Cc.append(np.array(colors))
    for t in water:
        s, c = t["size"], t["pos"]
        y = c[1] + s[1] / 2
        # дробим воду на клетки, чтобы большие треугольники не отбрасывались целиком у камеры
        # (вода клетками рельефа: у маленького блока просто четыре угла)
        xs = np.linspace(c[0] - s[0] / 2, c[0] + s[0] / 2, max(2, int(np.ceil(s[0] / 8.0)) + 1))
        zs = np.linspace(c[2] - s[2] / 2, c[2] + s[2] / 2, max(2, int(np.ceil(s[2] / 8.0)) + 1))
        verts = np.array([(x, y, z) for x in xs for z in zs])
        nzs = len(zs)
        tris = []
        for i in range(len(xs) - 1):
            for j in range(nzs - 1):
                a0 = i * nzs + j
                tris += [(a0, a0 + nzs + 1, a0 + nzs), (a0, a0 + 1, a0 + nzs + 1)]
        add(verts, tris, TERRAIN_COLORS["Water"])
    return np.vstack(V), np.vstack(T), np.vstack(Cc)


def clip_near(mesh, eye, f, near=1.1):
    """Режет треугольники, которые пересекают плоскость камеры: иначе большой пол под ногами пропадает целиком."""
    V, T, Cc = mesh
    dist = (V - eye) @ f - near
    front = dist[T] > 0
    cut = front.any(axis=1) & ~front.all(axis=1)
    verts, tris, cols = [], [], []
    for i in np.nonzero(cut)[0]:
        poly = []
        for a, b in ((0, 1), (1, 2), (2, 0)):
            pa, pb, da, db = V[T[i, a]], V[T[i, b]], dist[T[i, a]], dist[T[i, b]]
            if da > 0:
                poly.append(pa)
            if (da > 0) != (db > 0):
                poly.append(pa + (pb - pa) * da / (da - db))
        base = len(V) + len(verts)
        verts += poly
        for j in range(1, len(poly) - 1):
            tris.append((base, base + j, base + j + 1))
            cols.append(Cc[i])
    if not tris:
        return mesh
    return np.vstack([V, verts]), np.vstack([T[~cut], tris]), np.vstack([Cc[~cut], cols])


def render(mesh, eye, target, path, fov=55, W=1500, H=950, sun=(0.45, 0.8, 0.35)):
    eye, target = np.array(eye, float), np.array(target, float)
    f = target - eye; f /= np.linalg.norm(f)
    V, T, Cc = clip_near(mesh, eye, f)
    r = np.cross(f, [0, 1, 0]); r /= np.linalg.norm(r)
    u = np.cross(r, f)
    rel = V - eye
    cx, cy, cz = rel @ r, rel @ u, rel @ f
    k = (H / 2) / math.tan(math.radians(fov) / 2)
    ok = cz > 1.0
    czs = np.where(ok, cz, 1.0)
    sx = W / 2 + cx / czs * k
    sy = H / 2 - cy / czs * k

    a, b, c = V[T[:, 0]], V[T[:, 1]], V[T[:, 2]]
    n = np.cross(b - a, c - a)
    ln = np.linalg.norm(n, axis=1); ln[ln == 0] = 1
    n /= ln[:, None]
    # нормаль к камере (двусторонняя закраска)
    facing = np.einsum("ij,ij->i", n, a - eye)
    n[facing > 0] *= -1
    sun = np.array(sun, float); sun /= np.linalg.norm(sun)
    light = 0.45 + 0.6 * np.clip(n @ sun, 0, 1)
    col = np.clip(Cc * light[:, None], 0, 1)

    tri_ok = ok[T].all(axis=1)
    X, Y, Z = sx[T], sy[T], cz[T]
    minx = np.floor(X.min(axis=1)).astype(int); maxx = np.ceil(X.max(axis=1)).astype(int)
    miny = np.floor(Y.min(axis=1)).astype(int); maxy = np.ceil(Y.max(axis=1)).astype(int)
    tri_ok &= (maxx >= 0) & (minx < W) & (maxy >= 0) & (miny < H)

    img = np.zeros((H, W, 3), np.float32)
    img[:] = (0.62, 0.76, 0.90)
    zbuf = np.full((H, W), np.inf, np.float32)
    for i in np.nonzero(tri_ok)[0]:
        x0, x1 = max(minx[i], 0), min(maxx[i], W - 1)
        y0, y1 = max(miny[i], 0), min(maxy[i], H - 1)
        if x1 < x0 or y1 < y0:
            continue
        ax, ay, bx, by, cx_, cy_ = X[i, 0], Y[i, 0], X[i, 1], Y[i, 1], X[i, 2], Y[i, 2]
        den = (by - cy_) * (ax - cx_) + (cx_ - bx) * (ay - cy_)
        if abs(den) < 1e-9:
            continue
        xs = np.arange(x0, x1 + 1) + 0.5
        ys = np.arange(y0, y1 + 1) + 0.5
        gx, gy = np.meshgrid(xs, ys)
        w0 = ((by - cy_) * (gx - cx_) + (cx_ - bx) * (gy - cy_)) / den
        w1 = ((cy_ - ay) * (gx - cx_) + (ax - cx_) * (gy - cy_)) / den
        w2 = 1 - w0 - w1
        inside = (w0 >= -1e-4) & (w1 >= -1e-4) & (w2 >= -1e-4)
        if not inside.any():
            continue
        z = 1 / np.maximum(w0 / Z[i, 0] + w1 / Z[i, 1] + w2 / Z[i, 2], 1e-6)  # глубина по экрану идёт не ровно: у большого пола иначе врёт
        zb = zbuf[y0:y1 + 1, x0:x1 + 1]
        m = inside & (z < zb)
        zb[m] = z[m]
        img[y0:y1 + 1, x0:x1 + 1][m] = col[i]
    # лёгкая дымка вдали
    fog = np.clip((zbuf - 150) / 900, 0, 0.45)
    fog[~np.isfinite(zbuf)] = 0
    img = img * (1 - fog[..., None]) + np.array([0.70, 0.80, 0.90]) * fog[..., None]
    Image.fromarray((img * 255).astype(np.uint8)).save(path)


VIEWS = {
    "world": [("overview", (0, 440, 470), (0, 0, 30)), ("river", (-60, 40, 10), (5, -2, 45)), ("lane", (-78, 14, -80), (0, 4, -80)), ("hills", (-110, 60, 110), (-20, 5, 20)), ("bridge", (-34, 12, 22), (4, 2, 0)), ("rally", (-96, 12, -64), (-60, 6, -80))],
    "castledecor": [("yard", (0, 130, -120), (0, 10, 0)), ("back", (0, 90, 110), (0, 10, 20))],
    "castle": [("front", (-104, 90, 90), (-239, 14, 0)), ("yard", (-204, 130, -170), (-249, 10, -5)), ("roof", (-298, 78, 26), (-252, 50, 0)),
               ("gate", (-146, 26, 22), (-188, 14, 0)), ("sidegate", (-176, 26, -112), (-219, 14, -57)), ("towers", (-50, 30, 0), (-86, 12, 0)),
               ("plot", (-230, 24, 30), (-260, 12, 52)), ("court", (-190, 30, 0), (-244, 16, 0)), ("top", (-170, 520, 1), (-170, 10, 0)),
               ("approach", (-70, 40, 30), (-186, 10, 0))],
    "units": [("lineup", (0, 12, 44), (0, 3.5, 0)), ("spear", (-27, 5.5, 13), (-26, 3, 0)), ("cavalry", (-9, 6.5, 15), (-8, 3.6, 0)),
              ("archer", (9, 5.5, 13), (10, 3, 0)), ("siege", (29, 7, 17), (28, 3.2, 0))],
    "battle": [("siege", (-66, 20, 96), (-94, 8, 68)), ("archers", (36, 14, 16), (60, 7, 2)), ("wide", (-30, 80, 150), (-80, 5, 60))],
    "anim": [("spear", (0, 10, -19), (0, 3, -45)), ("cavalry", (0, 11, 13), (0, 3.5, -15)),
             ("archer", (0, 10, 41), (0, 3, 15)), ("siege", (0, 12, 73), (0, 3.5, 45))],
    "hd": [("units", (-25, 7, 20), (-25, 3, 0)), ("barracks", (25, 22, 40), (25, 6, 0)), ("interior", (14, 50, -6), (14, 10, 30)), ("interior_back", (14, 50, 66), (14, 10, 30))],
    "fx": [("all", (0, 26, 62), (4, 6, 0)), ("collapse", (30, 14, 26), (30, 10, -10))],
    "landmarks": [("watermill", (6, 16, 60), (28, 4, 84)), ("pier", (-44, 12, -54), (-18, 0, -34)), ("windmill", (-142, 44, -100), (-112, 34, -68)),
                  ("camp", (-120, 38, 106), (-96, 18, 80)), ("trollcamp", (-55, 40, -102), (-55, 22, -65)), ("ruin", (144, 58, -62), (120, 28, -88)),
                  ("field", (126, 58, 28), (94, 18, 58))],
    "table": [("player", (-255.5, 53.6, 0), (-246.7, 48.6, 0)), ("close", (-250.5, 51.4, 2.6), (-246.2, 48.9, -0.6))],
    "lobby": [],
    "grass": [],
    "water": [],
    "portals": [],
    "sites": [],
    "canopy": [],
    "homeguard": [],
    "residents": [],
    # локация базы расы: home@Kingdom. Центр в (0, 12, -1800)
    "home": [("top", (0, 520, -1799), (0, 10, -1800)), ("spawn", None, None), ("high", (-190, 150, -1990), (0, 10, -1800)), ("back", (190, 150, -1610), (0, 10, -1800))],
    "cosmetics": [("banners", (-19, 9, 10), (-19, 7, -12)), ("parade", (0, 14, 36), (0, 4, 6)), ("close", (-34, 6, 18), (-34, 3.5, 6))],
    "trials": [],
    # выход босса глазами игрока: trialintro@зал:секунда, например trialintro@5:4.2; камеру сообщает сам сценарий
    "trialintro": [("shot", None, None)],
    # заставка матча глазами игрока: matchintro@раса+раса:full1:20.5 — вид заставки, сторона игрока, секунда
    "matchintro": [("shot", None, None)],
    # постройки Арены без боя. Подземелье: центр (0, 40, 1500), сама арена: (0, 110, 1500)
    "arenaview": [("hall", (24, 53, 1434), (-12, 43, 1384)), ("ogre", (-20, 47, 1412), (-30, 46, 1436)), ("spot", (6, 46, 1396), (-7, 45, 1378)),
                  ("gallery", (91, 48, 1476), (88, 46, 1540)), ("arch", (55.6, 48.5, 1580.5), (38, 47, 1557)), ("cell", (49, 48, 1566.5), (30, 43, 1546)),
                  ("sand", (0, 118, 1476), (0, 124, 1547)), ("stands", (30, 122, 1520), (-40, 128, 1470)), ("wide", (-10, 200, 1395), (0, 112, 1505))],
    "arenatop": [("top", (0, 330, 1470), (0, 40, 1489)), ("slant", (0, 180, 1310), (0, 40, 1470))],
    "houses": [("p1", (-260, 22, -18), (-260, 6, -52)), ("p2", (-260, 22, 18), (-260, 6, 52)), ("p3", (-274, 20, -6), (-296, 6, -31)),
               ("p4", (-274, 20, 6), (-296, 6, 31)), ("all", (-200, 80, 0), (-275, 4, 0)),
               ("d1", (-260, 17, -32), (-260, 14, -52)), ("d2", (-260, 17, 32), (-260, 14, 52)), ("d3", (-291, 16, -19.5), (-296, 14, -31)),
               ("d4", (-291, 16, 19.5), (-296, 14, 31))],
    "housesin": [("p1", (-260, 30, -40), (-260, 0, -52)), ("p2", (-260, 30, 40), (-260, 0, 52)), ("p3", (-296, 30, -19), (-296, 0, -31)),
                 ("p4", (-296, 30, 19), (-296, 0, 31))],
    "props": [("rows", (0, 34, 105), (0, 6, -6))],
    "homebase": [("top", (0, 330, -1799), (0, 10, -1800)), ("yard", (-20, 60, -1710), (0, 10, -1800)), ("plaza", (-30, 18, -1830), (-18, 8, -1856)),
                 ("gate", (0, 30, -1500), (0, 10, -1840))],
    "lobbycastle": [("spawn", (1446, 68, 30), (1560, 68, 0)), ("cliff", (1530, 72, 24), (1400, 72, -4)), ("shop", (1524, 68, 9), (1564, 66, 0)),
                    ("portals", (1512, 70, 22), (1545, 68, -50)), ("edge", (1440, 66, 14), (1330, 74, -10)), ("lesson", (1462, 68, 16), (1452, 70, 49)),
                    ("over", (1330, 230, 190), (1520, 62, 0)), ("top", (1500, 330, 1), (1500, 50, 0)), ("falls", (1425, 95, 130), (1325, 45, 10)), ("falls2", (1425, 95, -130), (1325, 45, -10)), ("island", (1150, 420, 620), (1280, 70, 0))],
    "lobbyhd": [("spawn", (1446, 68, 30), (1560, 68, 0))],
    # голуби клюют, смена караула; lobbylife@fly — стая вспорхнула от игрока
    "lobbylife": [("pigeons", (1452, 65, -12), (1462, 60, -26)), ("guard", (1390, 88, 26), (1320, 86, 0)), ("sky", (1446, 68, 30), (1420, 92, -30))],
    # жители площади: настоящий LobbyFolk на фигурах-заглушках; строки @F — рамки и позы для картинки в Blender
    "lobbyfolk": [],
    "nature": [("forest", (0, 14, 40), (0, 6, 0)), ("props", (0, 10, 24), (0, 2, 0))],
}

if __name__ == "__main__":
    scenario = sys.argv[1]
    outdir = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "tests/preview/out")
    only = sys.argv[3] if len(sys.argv) > 3 else None
    os.makedirs(outdir, exist_ok=True)
    parts, terrain, info = load(scenario)
    print("\n".join(info))
    print("деталей: %d, заливок рельефа: %d" % (len(parts), len(terrain)))
    if only == "dump":  # сцена для homehd.mjs: детали и сетка рельефа
        import json
        land = next(l for l in info if l.startswith("-- land|")).split("|")
        rows = [l.split("|")[1].split(",") for l in info if l.startswith("-- landrow|")]
        json.dump([dict(k=q["cls"], s=q["shape"], z=[round(float(v), 3) for v in q["size"]], p=[round(float(v), 3) for v in q["pos"]], r=[round(float(v), 4) for v in q["rot"].flatten()], c=q["color"], m=q["mat"])
                   for q in parts if q["transp"] < 0.99], open(os.path.join(outdir, "parts.json"), "w"))
        json.dump(dict(origin=[float(v) for v in land[1].split(",")], reach=float(land[2]), step=float(land[3]), water=float(land[4]) if land[4] != "nil" else None, n=len(rows),
                       cells=[[float(c.split(":")[0]), c.split(":")[1]] for r in rows for c in r]), open(os.path.join(outdir, "land.json"), "w"))
        raise SystemExit(0)
    mesh = build_mesh(parts, terrain)
    if os.environ.get("CREEP_GLB"):  # папка моделей tools/hdcloud/creep_sculpt.py: существа сцены рисуются ими
        for line in [l for l in info if l.startswith("-- creep|")]:
            if not os.path.exists(os.path.join(os.environ["CREEP_GLB"], line.split("|")[1], "model.glb")):
                continue
            v, t, c = creep_mesh(line, os.environ["CREEP_GLB"])
            mesh = (np.vstack([mesh[0], v]), np.vstack([mesh[1], t + len(mesh[0])]), np.vstack([mesh[2], c]))
    print("треугольников: %d" % len(mesh[1]))
    base, _, race = scenario.partition("@")
    for name, eye, target in VIEWS[base]:
        if only and name != only:
            continue
        if eye is None:  # вид из точки появления сообщает сам сценарий
            eye, target = [tuple(map(float, q.split(","))) for q in next(l for l in info if l.startswith("-- spawn|")).split("|")[1:]]
        p = os.path.join(outdir, "%s_%s%s.png" % (base, name, ("_" + race.replace(":", "_")) if race else ""))
        if base in ("lobbycastle", "lobbylife", "home"):  # солнце игры (15:18) светит с запада; угол обзора камеры Roblox 70
            render(mesh, eye, target, p, fov=70, W=1400, H=788, sun=(-0.65, 0.65, 0.3))
        elif base in ("trialintro", "matchintro"):
            render(mesh, eye, target, p, fov=float(next(l for l in info if l.startswith("-- fov|"))[7:]), W=960, H=540, sun=(-0.4, 0.7, -0.5))
        else:
            render(mesh, eye, target, p)
        print("нарисовано", p)
