import bpy,sys
# облегчает модели эффектов: склейка вершин, до N треугольников, картинка 1024
for n,N in(('cherep',14000),('ruka',9000),('prizrak',16000)):
    bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=f'/mnt/project-files/tripo/ishodniki/tripo_u_{n}.glb')
    o=[x for x in bpy.data.objects if x.type=='MESH'];bpy.context.view_layer.objects.active=o[0]
    for x in o:x.select_set(True)
    if len(o)>1:bpy.ops.object.join()
    o=bpy.context.object;bpy.ops.object.mode_set(mode='EDIT');bpy.ops.mesh.select_all(action='SELECT');bpy.ops.mesh.remove_doubles(threshold=1e-5);bpy.ops.object.mode_set(mode='OBJECT')
    c=len(o.data.polygons);m=o.modifiers.new('d','DECIMATE');m.ratio=min(1,N/c);bpy.ops.object.modifier_apply(modifier='d')
    for i in bpy.data.images:
        if i.size[0]>1024:i.scale(1024,1024)
    print(n,c,len(o.data.polygons),[round(v,2) for v in o.dimensions],[i.name for i in bpy.data.images]);bpy.ops.export_scene.gltf(filepath=f'/tmp/vfx/tex/{n}.glb',export_image_format='JPEG')
    bpy.context.scene.render.engine='CYCLES';s=bpy.context.scene;s.cycles.samples=16;s.cycles.device='CPU';w=bpy.data.worlds.new('w');s.world=w;w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(.6,.6,.65,1)
    import mathutils,math
    d=max(o.dimensions)*2.2;s.render.resolution_x=s.render.resolution_y=420
    cd=bpy.data.cameras.new('c');cam=bpy.data.objects.new('c',cd);s.collection.objects.link(cam);s.camera=cam
    L=bpy.data.lights.new('l','SUN');L.energy=3;l=bpy.data.objects.new('l',L);l.rotation_euler=(.8,.3,.6);s.collection.objects.link(l)
    bb=[o.matrix_world@mathutils.Vector(q) for q in o.bound_box];ctr=sum(bb,mathutils.Vector())/8
    for k,a in(('f',0),('s',90)):
        A=math.radians(a);p=ctr+mathutils.Vector((math.sin(A)*d,-math.cos(A)*d,0));cam.location=p;cam.rotation_euler=(ctr-p).to_track_quat('-Z','Y').to_euler();s.render.filepath=f'/tmp/vfx/p_{n}_{k}.png';bpy.ops.render.render(write_still=True)
