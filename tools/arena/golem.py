# вставляется в scene_arena.py: голем в воротах
arm, ms = figure(gol, g @ T(0, 8.5) @ RZ(180), {'Head': (0, 0, 14)}, 1.3); bpy.context.view_layer.update()
zs = [(ms[0].matrix_world @ Vector(c)).z for c in ms[0].bound_box]; arm.location.z -= min(zs)
