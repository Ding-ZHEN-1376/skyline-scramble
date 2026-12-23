"""Run in Blender with --factory-startup --disable-autoexec and the original V7 blend.
All transformations apply in memory only. Preserves rest skin and original packed maps.
"""
import bpy, math, sys
from pathlib import Path
from mathutils import Matrix

here = Path(__file__).resolve().parent
scene = bpy.context.scene
out = here/'DeepSeek.glb'
rig, = [o for o in scene.objects if o.type=='ARMATURE']
meshes = [o for o in scene.objects if o.type=='MESH' and not o.hide_render]
assert len(meshes)==2
rig.data.pose_position='REST'
bpy.context.view_layer.update()

# The source faces Blender +X and the controller expects Blender -Y.
# Transform the bind pose and both geometries together, never moving bones alone.
correction = (Matrix.Scale(1.6,4) @ Matrix.Rotation(-math.pi/2,4,'Z')
              @ Matrix.Translation((-.0878,-.002,0.)))
world_matrices = {o:correction@o.matrix_world.copy() for o in [rig]+meshes}
rig.data.transform(world_matrices[rig])
rig.matrix_world=Matrix.Identity(4)
for obj in meshes:
    obj.data.transform(world_matrices[obj])
    obj.parent = rig
    obj.matrix_parent_inverse=Matrix.Identity(4)
    obj.matrix_basis=Matrix.Identity(4)

rename={'mixamorig:Hips':'Bone_Pelvis','mixamorig:Spine':'Bone_Spine','mixamorig:Head':'Bone_Head'}
for side in ('Right','Left'):
    for source,target in [('UpLeg','UpperLeg'),('Leg','LowerLeg'),('Foot','Foot'),('Arm','UpperArm'),
                          ('ForeArm','LowerArm'),('Hand','Hand')]:
        rename['mixamorig:'+side+source]='Bone_'+target+'_'+side[0]
for b in rig.data.bones:
    if b.name.startswith(('Hair_','Skirt_')) and b.name.endswith('_01'):
        rename[b.name]=b.name[:-2]+'1'
    elif b.name.startswith('mixamorig:') and b.name not in rename:
        rename[b.name]=b.name.replace(':','_')
for src,dst in rename.items():
    rig.data.bones[src].name=dst
for obj in meshes:
    for group in obj.vertex_groups:
        if group.name in rename:
            group.name=rename[group.name]
    print('missing',obj.name,[g.name for g in obj.vertex_groups if g.name not in rig.data.bones])

def texture(name, tag):
    im=bpy.data.images[name]
    assert im.packed_file and im.size[0]
    im.name='DeepSeek_'+tag
    mat=bpy.data.materials.new(im.name)
    mat.use_nodes=True
    nodes=mat.node_tree.nodes
    src=nodes.new('ShaderNodeTexImage')
    src.image=im
    shader=nodes.get('Principled BSDF')
    shader.inputs['Roughness'].default_value=.96
    mat.node_tree.links.new(src.outputs['Color'],shader.inputs['Base Color'])
    return mat

body = texture('tripo_image_dca8b6a7_0','Costume')
tail = texture('tripo_image_f7372d8b_0','Tail')
repair = texture('clean_skin_without_duplicate_brows.png.001','Face')
for obj in meshes:
    mesh=obj.data
    obj.name = 'WhaleTail' if 'WhaleTail' in obj.name else 'DeepSeek'
    if obj.name=='WhaleTail':
        mesh.materials.clear()
        mesh.materials.append(tail)
    else:
        # V7 projects the retouched face onto a second UV set. Flatten this
        # per-loop mapping into UV0 before exporting the game's single-UV shader.
        uv=mesh.uv_layers[0]
        uv_face=mesh.uv_layers['FaceRepairProjection']
        ids=[]
        for p in mesh.polygons:
            src = mesh.materials[p.material_index].name
            assert src not in ['Hidden components','Diagnostic hidden']
            face = src=='Toon face 4'
            if face:
                for i in p.loop_indices:
                    uv.data[i].uv=uv_face.data[i].uv
            ids.append(int(face))
        mesh.uv_layers.remove(uv_face)
        mesh.materials.clear()
        mesh.materials.append(body)
        mesh.materials.append(repair)
        mesh.polygons.foreach_set('material_index',ids)
    mesh.update()
    print(obj.name, [(min(v.co[k] for v in mesh.vertices),max(v.co[k] for v in mesh.vertices)) for k in range(3)])
bpy.context.view_layer.update()
bpy.ops.object.select_all(action='DESELECT')
for obj in meshes+[rig]:
    obj.select_set(True)
for part in rename.values():
    if part.startswith('Bone_'):
        print(part,rig.data.bones[part].head_local)
bpy.ops.export_scene.gltf(filepath=str(out),use_selection=True,export_format='GLB',
    export_animations=False,export_skins=True,export_morph=True,export_morph_normal=False,
    export_yup=True,export_vertex_color='NONE',export_cameras=False,export_lights=False)
