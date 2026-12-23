# Модели арены в Blender

Нужны `bpy`, `numpy`, `scipy`, `scikit-image`, `pillow`. `kit.py`, `setkit.py`, `citykit.py`, `sculpt.py` — общий набор лобби и баз (копии из файлов проекта).

    python3 hypogeum.py out/hy 1024     # своды, стены, столбы, пол
    python3 props.py out/pr 1024        # манекен, стойка, оружие, лавка, статуя
    python3 ogre_smith.py out/og 1024   # огр-оружейник
    python3 people.py out/pe 1024       # глашатай, трубач, восемь зрителей
    python3 coliseum.py out/co 1024     # ворота, трибуны, аркада, навес
    python3 sand.py out/co              # песок
    python3 scene_hypo.py out kadr1.jpg 1920 80
    python3 scene_arena.py out kadr2.jpg 1920 80

Папки `out/*` создайте заранее. В игру модели пока не загружены.
