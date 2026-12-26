# Облачные HD-модели (без Roblox Studio)

Конвейер для мелочей мира, а позже и для юнитов и построек: генерация в Meshy → проверка → загрузка в Roblox через Open Cloud → номер ассета в `src/shared/HDAssets.lua`. Игра на старте сервера сама скачивает эти модели в `ServerStorage.HDModels`, поэтому Studio для этого не нужен.

## Что нужно один раз
- Аккаунт Meshy с тарифом, где есть API, и ключ API.
- Ключ Roblox Open Cloud с доступом **Assets** (Read и Write). Игра должна быть опубликована тем же пользователем или группой, которой принадлежат модели: `InsertService:LoadAsset` грузит только свои ассеты.
- Переменные окружения: `MESHY_API_KEY`, `ROBLOX_API_KEY`, `ROBLOX_CREATOR_ID`, при игре в группе ещё `ROBLOX_CREATOR_TYPE=group`.

## Как пользоваться
```
python3 tools/hdcloud/hdcloud.py generate tools/hdcloud/pilot.json   # 10–15 минут на всю пачку
python3 tools/hdcloud/hdcloud.py sheet    tools/hdcloud/pilot.json   # лист всех превью: out/sheet.png
python3 tools/hdcloud/hdcloud.py check    tools/hdcloud/pilot.json   # треугольники и габариты
# неудачную модель: пустой файл out/<имя>/skip или удалить папку и снова generate
python3 tools/hdcloud/hdcloud.py upload   tools/hdcloud/pilot.json   # загрузка и запись HDAssets.lua
```

## Как модели попадают в игру
- `Prop_Что` заменяет мелочь мира из деталей: `Oak`, `Pine`, `Birch`, `DeadTree`, `Bush`, `Rocks`, `Stump`, `Log`, `Fence`, `Rowboat`. Варианты `Prop_Oak_2`, `Prop_Oak_3` берутся случайно.
- Модель вписывается в габарит старой (таблица `HDModels.PropBox`) и ставится на землю; если смотрит не туда, впишите `yaw` в пачку или в `HDAssets.lua`.
- `Раса_Что` (например, `Kingdom_Spear`) работает так же, как модели, положенные в Studio. Модель из Studio с тем же именем главнее.
- `Config.Graphics.HDModels = false` выключает всё сразу.

Проверка без Studio: `python3 tests/preview/render.py props out` ставит заготовки рядом со старыми моделями и печатает их габариты.

## Дома двора с входом
Пачка `houses.json` — закрытые дома с одной большой дверью посередине фасада (чайный дом Ордена, лаборатория Полуночи). Проём, комнату и мебель делает игра (`HDModels.house`, `Visuals/Furnish.lua`). Для нового дома снимите замеры: `python3 tools/hdcloud/measure.py out/Имя/model.glb ВЫСОТА 8 X0 X1 ВЕРХ_ДВЕРИ` и впишите строку в `HOUSES` в `Visuals/RaceBuildings.lua`.

## Бойцы со скелетом (руки и ноги двигаются отдельно)
Пешие бойцы (копейщики и стрелки всех рас) получают скелет в Meshy, остальные двигаются целиком.
```
python3 tools/hdcloud/rig.py rig tools/hdcloud/units-rig.json --src out-units --out out-rig   # 5 кредитов за модель
python3 tools/hdcloud/rig.py fix tools/hdcloud/units-rig.json --out out-rig                    # оружие к кисти, без растяжек
python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/units-rig.json --out out-rig
```
Движения костей считает `src/shared/UnitSkeleton.lua`, ставит их клиент (`BattleFX`). Проверка без Studio:
`python3 tests/preview/rigpose.py out-rig/Kingdom_Spear/model.glb Kingdom_Spear attack out.png` (сценарии: walk, attack, idle, death, cheer).
Если у модели в игре нет костей (например, загрузка их потеряла), боец двигается целиком, как раньше.

### Дверь, вырезанная из модели дома

У домов с комнатой нарисованная дверь модели вырезается из меша (`cutdoor.py`) ровно по проёму настоящей двери, иначе при открытых створках в арке видна нарисованная. Если поменять `height`, `rect`, `roomHeight` или `door` у дома в `HOUSES`, поправьте те же числа в `houses-cut.json`, вырежьте заново и загрузите: `python3 hdcloud.py upload houses-cut.json --out <папка>` (старый `asset.json` удалить).

## Звери и всадники: свой скелет (beast_rig.py)

Риггинг Meshy ставит скелет только двуногим. Оборотню, тигру с монахом, рыцарю на коне и пирату на крабе скелет ставит
`beast_rig.py` по точкам из `beasts-rig.json`, бесплатно и локально:

    python3 tools/hdcloud/beast_rig.py tools/hdcloud/beasts-rig.json --src ПАПКА_ЮНИТОВ --out ПАПКА
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/beasts-rig.json --out ПАПКА

Позы считает `src/shared/UnitSkeleton.lua` (стили с `mount`), проверка без Studio: `tests/preview/skeleton.luau -a <модель> strike`.

## Модели из Tripo (декор, оружие, гиганты)

Правка сырых моделей лежит в файлах проекта (`tripo/skripty`), готовые модели в `tripo/gotovo`. Дальше:

    python3 tools/hdcloud/tripo_props.py ГОТОВЫЕ --out ПАПКА                 # разворот и размер, строки в CampShapes.lua
    python3 tools/hdcloud/tripo_weapons.py ГОТОВЫЕ --out ПАПКА               # оружие по частям, строки в WeaponShapes.lua
    python3 tools/hdcloud/beast_rig.py tools/hdcloud/tripo-rig.json --src ПАПКА/bez-kostey --out ПАПКА
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/tripo.json --out ПАПКА
    python3 tools/hdcloud/groundrigs.py --rigs ПАПКА_RIGS --elite ПАПКА_ELITE --tripo ПАПКА

Вернуть прежние модели: отменить слияние ветки `feat/tripo-models` (прежние номера ассетов вернутся вместе с `HDAssets.lua`).

## Существа лагерей: лепка кодом (creep_sculpt.py)

Волк, вожак, кабан, голем и тролль собраны из гладко слитых объёмов прямо в скрипте, без Meshy и кредитов. Кости стоят
в точках суставов из `Heroes/Creeps.lua`, поэтому их двигает `CreepLife.client.lua`. Форма, цвета и рисунок правятся в скрипте.

    python3 tools/hdcloud/creep_sculpt.py --out ПАПКА                                  # модели и src/shared/CreepShapes.lua
    python3 tests/preview/creeps.py ПАПКА out.png                                      # все существа с трёх сторон
    python3 tests/preview/creeps.py ПАПКА out.png --poses Creep_Troll                  # позы из настоящего CreepLife и проверка костей
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/creeps.json --out ПАПКА      # старый asset.json сначала удалить

Зубы, глаза и челюсть волка — отдельные оболочки (`m.part`), каждая на одной кости: слитые с мордой они тянулись за челюстью. Модели с такими частями `--rig` не принимает, их лепят целиком. Быстрый черновик: `ROUGH=1.4 … --size 1024`.

Прежний кабан лежит в `/mnt/project-files/hdcloud/creeps-v4`, голем и тролль — в `creeps`. Скелет зверей — таблица `BEASTS`, те же точки в `src/client/BeastPose.lua`.

Шаг и галоп кабана — клипы художника Quaternius (Ultimate Animated Animals, CC0), переведённые `beast_clips.py` в `src/client/BeastClips.lua`. Вся пачка в 2K лепится 6 минут, для примерки хватает `--size 512`. После правки формы загружайте модель заново вместе с `CreepShapes.lua`.

### Голем лагерей: модель Tripo (golem_rig.py, golem_motion.py)

В лагерях и заставке матча стоит `Creep_ForestGolem` (лесной страж из Tripo). Босс Арены остаётся с лепной моделью `Creep_Golem`.
Файлы — в `/mnt/project-files/tripo/golem-lagerya`, исходник — `/mnt/project-files/tripo/ishodniki/tripo_camp_golem.glb`.

    python3 tools/hdcloud/golem_rig.py tripo_camp_golem.glb --out ПАПКА                       # рот, скелет, веса, строка в CreepShapes.lua
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/creeps.json --out ПАПКА --only Creep_ForestGolem
    python3 tools/hdcloud/golem_motion.py export golem.blend                                  # движения из Blender в ForestClips.lua

Сервер помечает голема лагеря атрибутом `Forest`, по нему `CreepLife` отдаёт движения в `ForestPose.lua`. Замах броска подогнан под
полёт валуна (`StrikeFx.boulder`: последние 0,38 с). Вернуть прежнего: в `buildGiant` (`Heroes/Creeps.lua`) убрать атрибут и
поставить `Creep_Golem`, то же имя — в `MatchIntroRules.lua`.

### Волк и вожак: модель Tripo (wolf_rig.py)

В игре стоят не лепные волки, а модель из Tripo: `wolf_rig.py` ровняет ей стойку, ставит скелет и веса, красит вожака и
обновляет `CreepShapes.lua`. Исходник и готовые модели — в `/mnt/project-files/hdcloud/creeps-tripo`.

    python3 tools/hdcloud/wolf_rig.py wolf-source.glb --out ПАПКА
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/creeps.json --out ПАПКА --only Creep_Wolf,Creep_WolfLeader

`creep_sculpt.py` без `--only` перезапишет размеры волка в `CreepShapes.lua` лепными: после него запускайте `wolf_rig.py` ещё раз.
Вернуть прежних волков — отменить коммит целиком: точки суставов в `BeastPose.lua` и `TrialBosses.lua` подходят только к своей
модели. Прежние ассеты: волк 97478377144976, вожак 87974204291390, их файлы в `creeps-v4`.

Все движения волка (шаг, рысь, бег, удары, боль, гибель) поставлены в Blender: `/mnt/project-files/hdcloud/creeps-tripo/volk.blend`. Подвинули ключи и сохранили файл — перенесите в игру:

    python3 tools/hdcloud/wolf_motion.py export volk.blend        # пишет все движения волка в src/client/BeastClips.lua

`build` собирает файл заново из таблиц скрипта и стирает правки. После `beast_clips.py` запускайте `export` ещё раз: он переписывает `BeastClips.lua` целиком.

### Кабан: модель Tripo (boar_rig.py, boar_motion.py)

`boar_rig.py` прорезает модели из Tripo пасть, ставит скелет и веса и обновляет `CreepShapes.lua`. Бег, замах и удар клыками поставлены в Blender
(`kaban.blend`), файл устроен как `volk.blend`. Исходник, модель и файл Blender — в `/mnt/project-files/hdcloud/creeps-tripo`.

    python3 tools/hdcloud/boar_rig.py boar-source.glb --out ПАПКА
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/creeps.json --out ПАПКА --only Creep_Boar
    python3 tools/hdcloud/boar_motion.py export kaban.blend       # пишет Run, ChargeWindup и Gore кабана в src/client/BeastClips.lua

Вернуть прежнего кабана — отменить коммиты ветки `feat/tripo-boar` целиком: точки суставов подходят только к своей модели. Прежний ассет — 125988212703519, файл в `creeps-v4`.
`creep_sculpt.py` и `beast_clips.py` перезаписывают размеры и клипы: после них запускайте `boar_rig.py` и `export` ещё раз.

## Оружие героев: лепка кодом (weapon_sculpt.py)

Посох, длинный меч и кинжал, без Meshy и кредитов. Рукоять, гарда и посох с текстурой, клинок без неё: его цвет меняется
с уровнем меча. `--sheet` рисует лист для просмотра.

    python3 tools/hdcloud/weapon_sculpt.py --out ПАПКА --sheet лист.png            # модели и src/shared/WeaponShapes.lua
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/weapons.json --out ПАПКА  # в Roblox и HDAssets.lua

## Скелет и костяная стена: лепка кодом (bones_sculpt.py)

    python3 tools/hdcloud/bones_sculpt.py --out ПАПКА --sheet лист.png             # около двух минут; пишет src/shared/NecroShapes.lua
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/bones.json --out ПАПКА    # в Roblox и HDAssets.lua

## Птицы лобби: лепка кодом (bird_sculpt.py)

    python3 tools/hdcloud/bird_sculpt.py --out ПАПКА --sheet лист.png              # несколько секунд; пишет src/shared/BirdShapes.lua
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/birds.json --out ПАПКА    # старый asset.json сначала удалить

Голубь и чайка, у каждой тело и два крыла. Двигает их `src/client/LobbyLife.client.lua`, проверка без Studio:
`luau tests/lobbylife.luau` и `python3 tests/preview/render.py lobbylife out` (`lobbylife@fly` — стая вспорхнула).

## Тяжёлые бойцы и гиганты поздних волн
Облик бойцов растёт с уровнем армии (`Config.Army.looks`, `Army.look`): `Раса_Класс` — обычный, `Раса_Класс_2` — тяжёлый, `Раса_Cavalry_3` — гигант. Модели делает `elite_units.py` из обычных бойцов: те же кости, поэтому движения общие, а сверху броня, рога, шипы и светящиеся трещины (набор деталей в `elite_kit.py`, нужны numpy, scipy, Pillow, pygltflib). Рост тела задан последним числом в `UNITS`, рост с рогами считается сам и попадает в `elite.json`.

    python3 tools/hdcloud/elite_units.py --rigs ПАПКА_RIGS --units ПАПКА_UNITS --out ПАПКА
    python3 tools/hdcloud/hdcloud.py upload tools/hdcloud/elite.json --out ПАПКА   # старый asset.json сначала удалить

Обычный `Kingdom_Cavalry` тоже берётся отсюда: у исходной модели рваный бок и левая рука, `rider_plate` закрывает их латами. Прежний ассет — 124810291798617, вернуть его можно одной строкой в `HDAssets.lua`.

Гиганты Полуночи, Лотоса и Братства (`*_Cavalry_3`: сшитый исполин, дракон, боевой попугай) вылеплены кодом в `giant_sculpt.py`, без Meshy и кредитов. `elite_units.py` сажает на них всадника обычного бойца и надевает доспехи. Лепка одного тела идёт 2–3 минуты и хранится в `--cache`; для черновика есть `--rough 1.5`. Скелет у них свой, поэтому и движения свои: стили `Раса_Cavalry_3` в `UnitSkeleton.lua`. После правок формы или костей запустите `groundrigs.py` и `tests/grounding.py --meshes`.

Поменять только рост: `height` в `elite.json` и в `HDAssets.lua`, загружать заново не нужно. Выше `Config.Army.giantTop` гигант не вырастет ни на каком ранге: иначе он не пройдёт в ворота (`Config.Map.GateHeight`).
