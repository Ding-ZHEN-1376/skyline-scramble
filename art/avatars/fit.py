"""Bind user-supplied A-pose meshes. Run via Blender --background --disable-autoexec.
Never overwrite input files. All measurements are fractions of the source height.
"""
import bpy, sys
from pathlib import Path
import numpy as np
from math import sin, cos, pi
from mathutils import Matrix

here=Path(__file__).resolve().parent
catalog=here.parent/'collection'/'模型'
models=here.parents[1]/'game'/'avatars'
work=here/'fitted'
work.mkdir(exist_ok=True)
names={2:'ClaudeV3',3:'GPTV2',4:'GeminiV2',5:'GLM',6:'Grok',7:'Qwen',8:'Kimi',9:'MiniMax',10:'Doubao'}
# center, shoulder, elbow, wrist, ankle, skirt bottom, hip plane
# XYZ here means lateral position, forward distance, height over the sole.
markers={
    'ClaudeV3':(.057,(.08,.057,.783),(.132,.081,.655),(.192,.102,.555),(.08,.061,.064),.139,.545),
    'GPTV2':(.105,(.076,.104,.776),(.128,.105,.651),(.195,.111,.533),(.052,.105,.07),.088,.528),
    'GeminiV2':(.041,(.079,.039,.78),(.139,.056,.652),(.214,.068,.536),(.077,.018,.071),.42,.532),
    'GLM':(.040,(.08,.04,.785),(.14,.039,.659),(.191,.057,.545),(.094,.02,.069),.17,.55),
    'Grok':(.110,(.072,.105,.764),(.121,.107,.674),(.189,.156,.578),(.068,.079,.096),.16,.516),
    'Qwen':(.052,(.084,.045,.78),(.149,.063,.661),(.211,.095,.55),(.088,.024,.063),.156,.54),
    'Kimi':(.045,(.081,.045,.789),(.145,.051,.657),(.201,.086,.545),(.057,.031,.063),.24,.544),
    'MiniMax':(.025,(.078,.018,.77),(.136,.016,.642),(.19,.037,.536),(.044,.022,.064),.38,.534),
    'Doubao':(-.01,(.079,-.018,.766),(.13,-.016,.641),(.176,-.001,.53),(.086,-.017,.063),.42,.525),
}
def smooth(x,a,b):
    t=np.clip((x-a)/(b-a),0,1)
    return t*t*(3-2*t)

def islands(edges,mask):
    # Connectivity constrained to an anatomical section distinguishes sleeves
    # from adjacent braids and the shoes from the edge of a long train.
    p,q=edges.T
    inside=mask[p]&mask[q]
    p=p[inside]; q=q[inside]
    idx=np.arange(len(mask))
    for _ in range(28):
        old=idx.copy()
        left=idx[p]; right=idx[q]
        np.minimum.at(idx,np.maximum(left,right),np.minimum(left,right))
        idx=idx[idx[idx]]
        if np.array_equal(old,idx): break
    subset=np.flatnonzero(mask)
    order=np.argsort(idx[subset])
    ordered=subset[order]
    return np.split(ordered,np.flatnonzero(np.diff(idx[ordered]))+1)

def fit(name):
    objects=[o for o in bpy.context.scene.objects if o.type=='MESH' and not o.hide_render]
    mesh=max(objects,key=lambda o:len(o.data.vertices))
    bpy.ops.object.select_all(action='DESELECT')
    mesh.select_set(True)
    bpy.context.view_layer.objects.active=mesh
    body_count=len(mesh.data.vertices)
    if len(objects)>1:
        for other in objects:
            if other==mesh: continue
            if not other.data.uv_layers:
                uv=other.data.uv_layers.new(name=mesh.data.uv_layers.active.name)
                for loop in uv.data:
                    loop.uv=(.5,.5)
            other.select_set(True)
        bpy.ops.object.join()
    old=np.array([list(mesh.matrix_world@v.co) for v in mesh.data.vertices])
    old[:,2]-=old[:,2].min()
    old/=old[:,2].max()
    forward,shoulder,elbow,wrist,ankle,hem,hips=markers[name]
    pos=np.stack((old[:,1],forward-old[:,0],old[:,2]),axis=-1)
    mesh.parent=None
    mesh.matrix_world=Matrix.Identity(4)
    mesh.data.vertices.foreach_set('co',pos.astype(np.float32).ravel())
    mesh.data.update()
    mesh.name=name+'_Mesh'
    texture=next(t for t in bpy.data.images if t.packed_file and t.size[0]>512)
    if texture.size[0]>2048:
        texture.scale(2048,2048)
        texture.pack()
    texture.name=name+'_Color'
    mat=bpy.data.materials.new(name+' Paint')
    mat.use_nodes=True
    tex=mat.node_tree.nodes.new('ShaderNodeTexImage')
    tex.image=texture
    mat.node_tree.links.new(tex.outputs['Color'],mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'])
    mesh.data.materials.clear()
    mesh.data.materials.append(mat)
    for mod in list(mesh.modifiers):
        mesh.modifiers.remove(mod)
    mesh.vertex_groups.clear()
    # Skinning in canonical armature coordinates. One control rig drives all profiles.
    bpy.ops.object.armature_add(enter_editmode=True,location=(0,0,0))
    arm=bpy.context.object
    arm.name=name+'_Rig'
    bones=arm.data.edit_bones
    bones.remove(bones[0])
    channels={}
    def add(key,p,q,parent=None):
        b=bones.new(key)
        b.head=p
        b.tail=q
        if parent: b.parent=bones[parent]
        channels[key]=len(channels)
    add('Bone_Pelvis',(0,0,hips),(0,0,hips+.045))
    add('Bone_Spine',(0,0,hips+.045),(0,0,.817),'Bone_Pelvis')
    add('Bone_Head',(0,0,.817),(0,0,.95),'Bone_Spine')
    for side,s in [('L',1),('R',-1)]:
        def local(p):return (p[0]*s,forward-p[1],p[2])
        a=local(shoulder); b=local(elbow); c=local(wrist)
        d=(c[0]+s*.039,c[1]-.022,c[2]-.058)
        add('Bone_UpperArm_'+side,a,b,'Bone_Spine')
        add('Bone_LowerArm_'+side,b,c,'Bone_UpperArm_'+side)
        add('Bone_Hand_'+side,c,d,'Bone_LowerArm_'+side)
        a=(.056*s,0,hips); c=local(ankle)
        b=((a[0]+c[0])*.5,c[1]*.45-.01,.29)
        add('Bone_UpperLeg_'+side,a,b,'Bone_Pelvis')
        add('Bone_LowerLeg_'+side,b,c,'Bone_UpperLeg_'+side)
        add('Bone_Foot_'+side,c,(c[0],c[1]-.077,.023),'Bone_LowerLeg_'+side)
        add('Hair_'+side+'_1',(.055*s,.05,.863),(.14*s,.16,.57),'Bone_Head')
    for k in range(12):
        a=k*pi/6
        add('Skirt_%02d_1'%k,(.070*sin(a),-.069*cos(a),hips+.022),(.151*sin(a),-.18*cos(a),hem),'Bone_Pelvis')
    bpy.ops.object.mode_set(mode='OBJECT')
    # Analytic landmark envelopes separated by garment radius and body depth.
    x,y,z=pos.T
    u=np.abs(x)
    v=old[:,0]
    edges=np.zeros((len(mesh.data.edges),2),np.int32)
    mesh.data.edges.foreach_get('vertices',edges.ravel())
    values=np.zeros((len(pos),len(channels)),np.float32)
    def put(k,w):
        values[:,channels[k]]+=w
    thick=name not in ['MiniMax','Doubao']
    target_lat=np.interp(z,[.44,wrist[2],elbow[2],shoulder[2],.825],[wrist[0]+.054,wrist[0],elbow[0],shoulder[0],.069])
    target_dep=np.interp(z,[.44,wrist[2],elbow[2],shoulder[2]],[wrist[1]+.028,wrist[1],elbow[1],shoulder[1]])
    depth=np.abs(v-target_dep)
    width=np.interp(z,[.45,.54,.61,.68,.78,.817],[.04,.052,.061,.044,.036,.023])
    if not thick: width*=.76
    arm_weight=smooth(u-target_lat,-width-.012,-width+.013)*smooth(depth,width*1.65,width*.92)
    arm_weight*=smooth(z,.442 if name!='Doubao' else .427,.479 if name!='Doubao' else .45)*smooth(z,.816,.775)
    arm_weight*=smooth(u,.044,.092)
    if name=='Grok':
        arm_weight*=smooth(v,.019,.069)
    if name not in ('GeminiV2','Qwen'):
        for a in islands(edges,(z<.715)&(z>.32)&(u>.102)):
            if len(a)<4: continue
            if z[a].min()<.417 or y[a].mean()>.045:
                arm_weight[a]=0
            elif u[a].max()>.145 and z[a].max()>.51 and np.mean(depth[a])<.061:
                arm_weight[a]=1
            elif len(a)<80:
                arm_weight[a]=float(np.mean(arm_weight[a])>.54)
    else:
        # Delicate ribbons are part of the dress. Only vertices close to the arm
        # line can belong to the wrist or hanging sleeve.
        arm_weight*=smooth(z,.482,.526)
        arm_weight*=smooth(y,.078,.026)
        for a in islands(edges,(z<.68)&(z>.32)&(u>.15)):
            if len(a)<4: continue
            if z[a].min()>.474 and y[a].mean()<.03:
                arm_weight[a]=1
            elif name=='GeminiV2' and z[a].min()<.40:
                arm_weight[a]=0
    if name=='Doubao':
        arm_weight[(u>.16)&(z>.414)&(z<.59)]=1
    hair= (smooth(y,.047,.098)*smooth(z,.43,.565)*smooth(z,.925,.833)) if thick else np.zeros(len(z))
    hair*=1-arm_weight
    available=np.clip(1-arm_weight-hair,0,1)
    head=smooth(z,.791,.842)
    chest=smooth(z,hips-.019,hips+.1)
    put('Bone_Head',head*available)
    put('Bone_Spine',(1-head)*chest*available)
    lower=available*(1-head)*(1-chest)
    # Provide the skirt with a ring of helper bones. The feet move independently.
    limb_near=np.sqrt((u-ankle[0])**2+(y-(forward-ankle[1]))**2)
    legs=smooth(z,hem+.052,hem-.027)*smooth(limb_near,.126 if thick else .089,.073 if thick else .058)
    legs=np.maximum(legs,smooth(z,.14,.103)*smooth(limb_near,.159,.111))
    if name in ('Grok','Qwen'):
        legs*=smooth(y,.152,.092)*smooth(u,.156,.106)
    for a in islands(edges,z<(.445 if name=='Kimi' else .47)):
        if len(a)<3: continue
        if u[a].max()<.165 and abs(y[a]).max()<.137 and z[a].min()<.12:
            legs[a]=1
        elif u[a].max()>.177 or abs(y[a]).max()>.152 or z[a].min()<.11:
            legs[a]=0
        elif len(a)>350:
            legs[a]=0
    if name=='Doubao':
        legs[z<.365]=1
    if name=='MiniMax':
        legs[z<.30]=1
    panel=lower*(1-legs)*smooth(z,hips+.028,hips-.067)
    put('Bone_Pelvis',lower*(1-legs)-panel)
    a=np.mod(np.arctan2(x,-y),2*pi)*6/pi
    for k in range(12):
        d=np.abs((a-k+6)%12-6)
        put('Skirt_%02d_1'%k,panel*np.clip(1-d,0,1))
    for side,s in [('L',1),('R',-1)]:
        side_mask=smooth(x*s,-.011,.011)
        put('Hair_'+side+'_1',hair*side_mask)
        sleeve=arm_weight*side_mask
        # Blend across joint planes perpendicular to the forearm.
        elbow_zone=smooth((z-elbow[2])-(u-elbow[0])*.42,-.046,.046)
        hand_zone=smooth((z-wrist[2])-(u-wrist[0])*.45,.029,-.029)
        put('Bone_UpperArm_'+side,sleeve*elbow_zone)
        put('Bone_LowerArm_'+side,sleeve*(1-elbow_zone)*(1-hand_zone))
        put('Bone_Hand_'+side,sleeve*hand_zone)
        leg=lower*legs*np.where(z<.36,(x*s>0).astype(float),side_mask)
        thigh=smooth(z,.235,.332)
        boot=smooth(z,.088,.042)
        put('Bone_UpperLeg_'+side,leg*thigh)
        put('Bone_LowerLeg_'+side,leg*(1-thigh)*(1-boot))
        put('Bone_Foot_'+side,leg*boot)
    # Diffuse only across true mesh edges, keeping disconnected hair off the arms.
    p,q=edges.T
    if name=='MiniMax':
        ok=(x[p]*x[q]>0)|(z[p]>.35)
        p=p[ok]; q=q[ok]
    i=np.concatenate((p,q)); j=np.concatenate((q,p))
    degree=np.bincount(i,minlength=len(pos))
    for _ in range(6):
        for k in range(len(channels)):
            acc=np.bincount(i,weights=values[j,k],minlength=len(pos))
            values[:,k]=(values[:,k]*2.0+acc)/(degree+2)
    if len(pos)>body_count:
        values[body_count:,:]=0
        values[body_count:,channels['Bone_Spine']]=1
    # Keep the four dominant skin influences and normalize after pruning.
    keep=np.argpartition(values,-4,axis=1)[:,-4:]
    filtered=np.zeros_like(values)
    np.put_along_axis(filtered,keep,np.take_along_axis(values,keep,axis=1),axis=1)
    filtered[filtered<.001]=0
    filtered/=np.maximum(filtered.sum(axis=1,keepdims=True),1e-6)
    assert np.isfinite(filtered).all() and filtered.sum(axis=1).min()>.99
    for key,k in channels.items():
        group=mesh.vertex_groups.new(name=key)
        weights=np.round(filtered[:,k]*255).astype(int)
        for w in np.unique(weights):
            if w>0:
                group.add(np.where(weights==w)[0].tolist(),float(w)/255,'REPLACE')
    mesh.parent=arm
    if name=='MiniMax':
        # A few sole faces in the generated mesh cross the centerline.
        # Separate them so lifting one shoe cannot stretch a face to the other.
        import bmesh
        bmesh_data=bmesh.new()
        bmesh_data.from_mesh(mesh.data)
        bad=[f for f in bmesh_data.faces if max(v.co.z for v in f.verts)<.30 and
             min(v.co.x for v in f.verts)<=0 and max(v.co.x for v in f.verts)>=0]
        bmesh.ops.delete(bmesh_data,geom=bad,context='FACES')
        bmesh_data.to_mesh(mesh.data)
        bmesh_data.free()
    mod=mesh.modifiers.new('Avatar Skin','ARMATURE')
    mod.object=arm
    bpy.ops.object.select_all(action='DESELECT')
    arm.select_set(True)
    mesh.select_set(True)
    bpy.context.view_layer.objects.active=arm
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(work/(name+'.blend')),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(models/(name+'.glb')),use_selection=True,
        export_format='GLB',export_animations=False,export_skins=True,export_morph=False,
        export_yup=True,export_vertex_color='NONE',export_cameras=False,export_lights=False)
    print('FITTED',name,len(pos),len(channels))

requested=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
for number,name in names.items():
    if requested and name not in requested: continue
    source=next(catalog.glob('%02d_*/model.blend'%number))
    bpy.ops.wm.open_mainfile(filepath=str(source),use_scripts=False,load_ui=False)
    fit(name)
