# Модели арены в Blender

Нужны `bpy`, `numpy`, `scipy`, `scikit-image`, `pillow`. `kit.py`, `setkit.py`, `citykit.py`, `sculpt.py` — общий набор лобби и баз (копии из файлов проекта).

    python3 hypogeum.py out/hy 1024     # своды, стены, столбы, пол
    python3 props.py out/pr 1024        # стойка, оружие, лавка, факел, огонь, солома
    python3 statue_body.py out/st/statue_body.npz        # тело статуи из MakeHuman
    python3 statue.py out/st 2048                        # бронзовая статуя, около 7 минут
    python3 statue_body.py out/st/dummy_body.npz dummy
    python3 dummy.py out/st 2048                         # манекен бойца
    python3 ogre_smith.py out/og 1024   # огр-оружейник
    python3 people.py out/pe 1024       # глашатай, трубач, восемь зрителей
    python3 coliseum.py out/co 1024     # ворота, трибуны, аркада, навес
    python3 sand.py out/co              # песок
    python3 gallery.py out/ri 2048      # галерея с арками, комната с платформой, проходы, ложа императора, 4 минуты
    python3 scene_hypo.py out kadr1.jpg 1920 80
    python3 scene_arena.py out kadr2.jpg 1920 80
    python3 scene_ring.py out kadr3.jpg 1920 48 galereya

    python3 shot_model.py out/st/_statue.glb statuya.jpg Statue 1800 64 1   # модель крупно

Папки `out/*` создайте заранее. Телам нужен аддон MPFB: папку `src/mpfb` из github.com/makehumancommunity/mpfb2 скопируйте в `extensions/user_default/mpfb` настроек Blender. `DUMP=файл.npz` у `statue.py` и `dummy.py` сохраняет высокую модель без запекания. Город за ареной (`city.py`) собран из моделей лобби в `/mnt/project-files/blender-proba`.

## В игру

    python3 shapes.py out up                                                        # up/Arena_Имя/model.glb, src/shared/ArenaShapes.lua, tools/hdcloud/arena.json
    python3 ../hdcloud/hdcloud.py upload ../hdcloud/arena.json --out up             # номера попадают в HDAssets.lua; для новой версии сетки удалите её asset.json
    python3 ../textures/upload_textures.py ПАПКА_С_PNG                              # общие картинки Arena*_color.png, _normal.png → assets/materials

Расставляет сетки `src/server/Trials/ArenaHD.lua`: места переписаны из `scene_hypo.py`, `ring_props.py` и `scene_arena.py`, поэтому правку сцены повторяйте там. Под моделями остаются невидимые детали из `Hypogeum.lua` и `Arena.lua`: на них держатся столкновения, и они видны, если модели не скачались.

Проверка без Studio, детали ровно там, где их ставит игра:

    python3 ../../tests/preview/render.py trials@hd /tmp/out > детали.txt
    python3 scene_game.py детали.txt up out kadr.jpg zal                            # виды: zal, prohod, galereya, kletka, ogr, vorota, lozha, podyom
