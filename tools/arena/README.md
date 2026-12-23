# Модели арены в Blender

Нужны `bpy`, `numpy`, `scipy`, `scikit-image`, `pillow`. `kit.py`, `setkit.py`, `citykit.py`, `sculpt.py` — общий набор лобби и баз (копии из файлов проекта).

    python3 sheet.py out/sh S 2048      # полосы камня, кирпича, досок и железа; M — светлый камень арены, F — плиты пола
    python3 hypogeum.py out/hy 2048     # своды, стены, столбы, пол
    BIG=1 python3 props.py out/pb 2048  # крупные вещи: стойка, скамья, лавка, жаровня, амфора, бочка, знамя, доски
    python3 props.py out/pr 2048        # оружие, факел, огонь, солома, цепь
    python3 statue_body.py out/st/statue_body.npz        # тело статуи из MakeHuman
    python3 statue.py out/st 2048                        # бронзовая статуя, около 7 минут
    python3 statue_body.py out/st/dummy_body.npz dummy
    python3 dummy.py out/st 2048                         # манекен бойца
    python3 ogre_smith.py out/og 1024   # огр-оружейник
    python3 people.py out/pe 1024       # глашатай, трубач, восемь зрителей
    python3 coliseum.py out/co 2048     # ворота, трибуны, аркада, навес
    python3 sand.py out/co              # песок
    python3 gallery.py out/ri 2048      # галерея с арками, комната с платформой, проходы, ложа императора, 4 минуты
    python3 scene_hypo.py out kadr1.jpg 1920 80
    python3 scene_arena.py out kadr2.jpg 1920 80
    python3 scene_ring.py out kadr3.jpg 1920 48 galereya

    python3 shot_model.py out/st/_statue.glb statuya.jpg Statue 1800 64 1   # модель крупно

**Камень на полосах.** Стены, своды, арки, пол и столбы не запекаются в общую картинку: на такой площади выходило 5–14 точек на стад, и вблизи всё было мылом. Их грани берут повторяющиеся полосы из `sheet.py` (32 стада на 2048 точек, 64 точки на стад), раскладка полос в `trims.py`. Такие грани уходят в отдельную сетку `Имя_T` (камень, дерево, железо) или `Имя_F` (плиты пола), мелкие детали остаются в `Имя` со своей картинкой. `ArenaHD.put` ставит все три сразу. Порядок такой: сначала `sheet.py`, потом сборки. `python3 sheet.py out/sh S 2048 post` заново кладёт только мелкое зерно, без запекания. Крупность детали на общей картинке задаёт `setkit.DENSITY`.

Папки `out/*` создайте заранее. Телам нужен аддон MPFB: папку `src/mpfb` из github.com/makehumancommunity/mpfb2 скопируйте в `extensions/user_default/mpfb` настроек Blender. `DUMP=файл.npz` у `statue.py` и `dummy.py` сохраняет высокую модель без запекания. Город за ареной (`city.py`) собран из моделей лобби в `/mnt/project-files/blender-proba`.

## В игру

    python3 shapes.py out up                                                        # up/Arena_Имя/model.glb, src/shared/ArenaShapes.lua, tools/hdcloud/arena.json
    python3 ../hdcloud/hdcloud.py upload ../hdcloud/arena.json --out up             # номера попадают в HDAssets.lua; для новой версии сетки удалите её asset.json, а строку исчезнувшей модели уберите из HDAssets.lua руками
    python3 ../textures/upload_textures.py ПАПКА_С_PNG                              # общие картинки Arena*_color.png, _normal.png → assets/materials

Расставляет сетки `src/server/Trials/ArenaHD.lua`: места переписаны из `scene_hypo.py`, `ring_props.py` и `scene_arena.py`, поэтому правку сцены повторяйте там. Под моделями остаются невидимые детали из `Hypogeum.lua` и `Arena.lua`: на них держатся столкновения, и они видны, если модели не скачались.

Проверка без Studio, детали ровно там, где их ставит игра:

    python3 ../../tests/preview/render.py trials@hd /tmp/out > детали.txt
    python3 scene_game.py детали.txt up out kadr.jpg zal                            # виды: zal, prohod, galereya, kletka, ogr, vorota, lozha, podyom

В конце `shapes.py` облегчает пламя, цепи, манекены и дальнюю статую (`StatueFar`), доли в функции `lighter`. Чего не видно за стенами зала, прячет клиент: `REACH` и `LAMPS` в `ArenaHub.client.lua`.

## Рябь

Рябь при ходьбе дают три вещи: грани, лежащие друг на друге, щели в кладке, сквозь которые светится небо, и слишком резкий рельеф камня у факелов. После правки моделей или расстановки проверяйте первую:

    python3 flicker.py детали.txt up hall 0.05        # пары деталей ближе 0,05 стада, площадь и место

Правила, чтобы её не было: все сетки пола стоят на одной высоте и не перекрываются (под платформой вырез в `Cell_Floor`), стена не строится выше пяты свода, столб на стыке пролётов один (`Ring_Rib`), плоскость за нишей чуть шире проёма. Простые стены и пол клиент прячет, когда приехали сетки, а до этого прячет сетки (`ArenaHub`). Рельеф задаёт строка `height` в `sheet.py`, матовость камня общая картинка `ArenaMatte_rough`.
