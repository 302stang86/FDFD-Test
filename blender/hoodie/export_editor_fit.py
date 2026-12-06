"""Export a fitted editor mesh snapshot (positions, indices and normalized weights)
to a shared armature GLB. Input coordinates are Three.js Y-up, Z-forward.
Usage: blender -b -P export_editor_fit.py -- snapshot.json output.glb
"""
import bpy, bmesh, json, sys
from mathutils import Vector
src, dst, *flags = sys.argv[sys.argv.index("--")+1:]
data = json.load(open(src))
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
def xyz(p): return Vector((p[0], -p[2], p[1]))
arm = bpy.data.armatures.new("EditorSkeleton")
rig = bpy.data.objects.new("EditorSkeleton", arm)
bpy.context.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
for b in data['bones']:
    bone = arm.edit_bones.new(b['name'])
    bone.head = xyz(b['pos'])
    bone.tail = bone.head + Vector((0,0,0.035))
    if b['parent'] >= 0:
        bone.parent = arm.edit_bones[data['bones'][b['parent']]['name']]
bpy.ops.object.mode_set(mode='OBJECT')
for part in data['parts']:
    if '--hoodie-only' in flags and part['name']=='Skin': continue
    p, ix = part['pos'], part['idx']
    mesh = bpy.data.meshes.new(part['name'])
    mesh.from_pydata([xyz(p[i:i+3]) for i in range(0,len(p),3)], [], [ix[i:i+3] for i in range(0,len(ix),3)])
    mesh.update()
    # Recalculate closed rebuilt collar/hood surfaces only. Original body and
    # sleeves are never selected or transformed. New meshes have no stale
    # custom split-normal layer; affected hem normals come from the editor.
    if part['name'] in ('HoodieCollar', 'HoodieRestingHood'):
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
    ob = bpy.data.objects.new(part['name'], mesh)
    bpy.context.collection.objects.link(ob)
    ob.parent = rig
    for b in data['bones']: ob.vertex_groups.new(name=b['name'])
    for i in range(len(p)//3):
        for j,w in enumerate(part['sw'][4*i:4*i+4]):
            if w>0: ob.vertex_groups[part['si'][4*i+j]].add([i],w,'REPLACE')
    mod=ob.modifiers.new("Shared editor skeleton",'ARMATURE');mod.object=rig
    mat=bpy.data.materials.new(part['name'])
    mat.diffuse_color=(0.5,0.33,0.24,1) if part['name']=='Skin' else (0.48,0.50,0.54,1) if part['name'] in ('HoodieZip','HoodieZipPull') else (0.10,0.11,0.13,1) if part['name']=='HoodieZipTape' else (0.19,0.21,0.24,1)
    mat.use_backface_culling=False
    mesh.materials.append(mat)
    for face in mesh.polygons: face.use_smooth=True
    ob.select_set(True)
bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB', export_animations=False, export_skins=True)
