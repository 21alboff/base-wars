"""Сборка кадра из готовых игровых моделей: читает .glb с картинками, расставляет копии, ставит свет."""
import bpy, math, os, random, sys
from mathutils import Matrix, Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'
LIB = {}
def load(path, strip=False):
    before = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=path); new = set(bpy.data.objects) - before
    for o in new:
        for m in o.material_slots if o.type == 'MESH' else ():
            n = m.material.node_tree.nodes.get('Principled BSDF')
            if n: n.inputs['Roughness'].default_value = .82; n.inputs['Specular IOR Level'].default_value = .3
    return new
def lib(path):
    for o in load(path):
        if o.type == 'MESH': LIB[o.name.split('.')[0]] = o; o.hide_render = True; o.hide_viewport = True; o.parent = None
def put(name, m, tint=None):
    s = LIB[name]; o = s.copy(); o.hide_render = o.hide_viewport = False; o.matrix_world = m @ s.matrix_basis; sc.collection.objects.link(o)
    if tint: recolor(o, tint)
    return o
CACHE = {}
def recolor(o, col):
    """то же, что Color у SurfaceAppearance: картинка умножается на цвет"""
    o.data = o.data.copy()
    for i, m in enumerate(o.data.materials):
        k = (m.name, col)
        if k not in CACHE:
            c = m.copy(); nt = c.node_tree; b = nt.nodes['Principled BSDF']; l = b.inputs['Base Color'].links[0]; mx = nt.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = 1
            nt.links.new(l.from_socket, mx.inputs[6]); mx.inputs[7].default_value = tuple((x/255)**2.2 for x in col) + (1,); nt.links.new(mx.outputs[2], b.inputs['Base Color']); CACHE[k] = c
        o.data.materials[i] = CACHE[k]
T = lambda x=0, y=0, z=0: Matrix.Translation((x, y, z)); RZ = lambda d: Matrix.Rotation(math.radians(d), 4, 'Z'); RX = lambda d: Matrix.Rotation(math.radians(d), 4, 'X'); RY = lambda d: Matrix.Rotation(math.radians(d), 4, 'Y')
SC = lambda x=1, y=None, z=None: Matrix.Diagonal((x, x if y is None else y, x if z is None else z, 1))
def light(kind, loc, energy, col, size=.5, to=None, **k):
    d = bpy.data.lights.new('L', kind); d.energy = energy; d.color = col; o = bpy.data.objects.new('L', d); sc.collection.objects.link(o); o.location = loc
    if kind in ('POINT', 'SPOT'): d.shadow_soft_size = size
    if kind == 'AREA': d.size = size
    if to: o.rotation_euler = (Vector(to) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    for a, b in k.items(): setattr(d, a, b)
    return o
def emis(name, col, s):
    m = bpy.data.materials.new(name); m.use_nodes = True; n = m.node_tree; n.nodes.clear(); e = n.nodes.new('ShaderNodeEmission'); e.inputs[0].default_value = tuple(col) + (1,); e.inputs[1].default_value = s; o = n.nodes.new('ShaderNodeOutputMaterial'); n.links.new(e.outputs[0], o.inputs[0]); return m
def world(col, s):
    w = bpy.data.worlds.new('W'); sc.world = w; w.use_nodes = True; b = w.node_tree.nodes['Background']; b.inputs[0].default_value = tuple(col) + (1,); b.inputs[1].default_value = s; return w
def fog(lo, hi, dens, aniso=.5, col=(1,.9,.75)):
    bpy.ops.mesh.primitive_cube_add(size=1); o = bpy.context.object; o.scale = [b-a for a, b in zip(lo, hi)]; o.location = [(a+b)/2 for a, b in zip(lo, hi)]
    m = bpy.data.materials.new('fog'); m.use_nodes = True; n = m.node_tree; n.nodes.clear(); v = n.nodes.new('ShaderNodeVolumeScatter'); v.inputs['Density'].default_value = dens; v.inputs['Anisotropy'].default_value = aniso; v.inputs['Color'].default_value = tuple(col)+(1,); u = n.nodes.new('ShaderNodeOutputMaterial'); n.links.new(v.outputs[0], u.inputs['Volume']); o.data.materials.append(m); return o
def shot(path, cam, to, fov, w, h, samples, look='AgX - Medium High Contrast', exposure=0):
    c = bpy.data.cameras.new('C'); o = bpy.data.objects.new('C', c); sc.collection.objects.link(o); o.location = cam; o.rotation_euler = (Vector(to) - Vector(cam)).to_track_quat('-Z', 'Y').to_euler(); c.angle = math.radians(fov); sc.camera = o; c.clip_end = 2000
    sc.render.resolution_x, sc.render.resolution_y = w, h; sc.cycles.samples = samples; sc.cycles.use_denoising = True; sc.cycles.max_bounces = 5; sc.cycles.volume_bounces = 0; sc.cycles.sample_clamp_indirect = 6
    sc.view_settings.view_transform = 'AgX'; sc.view_settings.look = look; sc.view_settings.exposure = exposure; sc.render.image_settings.file_format = 'JPEG' if path.endswith('jpg') else 'PNG'; sc.render.image_settings.quality = 93; sc.render.filepath = path; bpy.ops.render.render(write_still=True)
def figure(path, m, poses={}, scale=1):
    """фигура с костями: poses кость -> повороты в градусах вокруг осей x, y, z (фигура смотрит в +y)"""
    new = load(path); arm = [o for o in new if o.type == 'ARMATURE'][0]; bpy.context.view_layer.update()
    order = [b.name for b in arm.data.bones]
    for n in order:
        if n in poses:
            pb = arm.pose.bones[n]; h = pb.matrix.translation.copy(); rx, ry, rz = poses[n]; W = arm.matrix_world.to_3x3().normalized().to_4x4(); R_ = W.inverted() @ (RZ(rz) @ RY(ry) @ RX(rx)) @ W
            pb.matrix = Matrix.Translation(h) @ R_ @ Matrix.Translation(-h) @ pb.matrix; bpy.context.view_layer.update()
    arm.matrix_world = m @ SC(scale) @ arm.matrix_world; bpy.context.view_layer.update(); return arm, [o for o in new if o.type == 'MESH' and o.parent == arm]
def frozen(name, path, poses):
    """застывшая поза одной сеткой: так зрители и будут стоять на трибунах"""
    arm, ms = figure(path, Matrix(), poses); o = ms[0]; me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); n = bpy.data.objects.new(name, me); sc.collection.objects.link(n); n.matrix_world = o.matrix_world.copy(); bpy.context.view_layer.update(); n.hide_render = n.hide_viewport = True; LIB[name] = n
    for x in ms + [arm]: bpy.data.objects.remove(x)
def flame():
    """огонь: у основания жёлтый, к кончику рыжий"""
    m = bpy.data.materials.new('flame'); m.use_nodes = True; n = m.node_tree; n.nodes.clear(); N = n.nodes.new; tc = N('ShaderNodeTexCoord'); sp = N('ShaderNodeSeparateXYZ'); r = N('ShaderNodeValToRGB'); e = N('ShaderNodeEmission'); o = N('ShaderNodeOutputMaterial')
    n.links.new(tc.outputs['Generated'], sp.inputs[0]); n.links.new(sp.outputs[2], r.inputs[0]); n.links.new(r.outputs[0], e.inputs[0]); n.links.new(e.outputs[0], o.inputs[0]); e.inputs[1].default_value = 1.7
    c = r.color_ramp; c.elements[0].color = (1, .72, .22, 1); c.elements[0].position = .1; c.elements[1].color = (.75, .05, .0, 1); c.elements[1].position = 1; q = c.elements.new(.5); q.color = (1, .30, .02, 1); return m
