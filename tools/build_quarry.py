"""Blender 5.2 --background --factory-startup --python tools/build_quarry.py"""
from pathlib import Path
from math import pi, cos, sin, tau
import bpy
import bmesh
from mathutils import Vector, Matrix

bpy.ops.wm.read_factory_settings(use_empty=True)
out = Path(__file__).resolve().parents[1] / 'assets/quarry/works.glb'
iron, coal, zinc, amber, clay, cream, teal = '404952','212830','949990','F1A21C','AE4725','DFD7B9','376067'
groups = {}

def group(color):
    return groups.setdefault(color, bmesh.new())

def pt(x,y,z):
    return Vector((x,-z,y))

def box(x,y,z,w,h,d,c):
    m=Matrix.Translation(pt(x,y,z)) @ Matrix.Diagonal((w,d,h,1))
    bmesh.ops.create_cube(group(c),size=1,matrix=m)

def pipe(a,b,r,c,end=None,n=12):
    a,b=pt(*a),pt(*b)
    m=Matrix.Translation((a+b)/2) @ (b-a).to_track_quat('Z','Y').to_matrix().to_4x4()
    bmesh.ops.create_cone(group(c),cap_ends=True,segments=n,radius1=r,
                          radius2=r if end is None else end,depth=(a-b).length,matrix=m)

# Braced ore hoppers, access platforms, safety cages and delivery pipes.
for x,h in [(-19,9),(-15,11),(17,8),(21,10)]:
    z=-26
    pipe((x,2,z),(x,4,z),.34,iron,1.83,32)
    pipe((x,4,z),(x,h,z),1.8,cream,n=32)
    pipe((x,h,z),(x,h+.7,z),1.84,zinc,.45,32)
    pipe((x,h+.7,z),(x,h+1,z),.46,iron)
    for y in (4,5,h-2,h-.4,h):
        pipe((x,y-.06,z),(x,y+.06,z),1.84,iron,n=32)
    pipe((x,h-1.96,z),(x,h-.46,z),1.82,clay,n=32)
    for s in (-1,1):
        for t in (-1,1):
            box(x+s*1.24,2,z+t*1.24,.2,4,.2,iron)
        pipe((x+s*1.24,0,z+1.24),(x-s*1.24,4,z+1.24),.075,iron)
        box(x+s*.24,h/2,z+1.93,.05,h+1.6,.07,amber)
    for i in range(h*3+2):
        box(x,i/3,z+1.93,.5,.04,.05,zinc)
    for i in range(16):
        def rim(j,y):
            return (x+1.78*cos(j*tau/16),h+y,z+1.78*sin(j*tau/16))
        pipe(rim(i,0),rim(i,.92),.024,amber,n=6)
        for y in (.49,.92):
            pipe(rim(i,y),rim(i+1,y),.027,amber,n=6)

# Lattice crane above the scale, suspended lifting block and twin stays.
for dx in (-.82,.82):
    for dz in (-.82,.82):
        box(7+dx,9,-28+dz,.19,18,.19,amber)
        for j in range(9):
            a=(7+dx,j*2,-28+dz)
            pipe(a,(7-dx,j*2+2,-28+dz),.066,amber,n=6)
            pipe(a,(7+dx,j*2+2,-28-dz),.066,amber,n=6)
for y in range(0,19,2):
    box(7,y,-28,1.9,.11,1.9,iron)
box(7,14,-28,3,.42,3,iron)
box(5.6,15,-26.92,1.4,1.75,1.55,teal)
for y in (14.25,15.86):
    box(5.6,y,-26.92,1.6,.17,1.66,amber)
for z in (-28.65,-27.35):
    box(2,16,z,30,.16,.16,amber)
    for i in range(-13,17):
        pipe((i,16,z),(i+1,17,-28),.062,amber,n=6)
    for x in (-12,-4,16):
        pipe((7,20,-28),(x,16,z),.035,coal,n=6)
box(2,17,-28,30,.14,.14,amber)
box(7,19,-28,.24,2,.24,iron)
box(15.5,15.4,-28,3,1.2,2.1,zinc)
for x in (-3.2,-2.8):
    pipe((x,16,-28),(x,8,-28),.027,coal)
box(-3,8,-28,.81,.65,.58,amber)
pipe((-3,7.7,-28),(-3,7.2,-28),.09,iron)

# Ribbed steel bays, roller doors, fluorescent strips, pipes and roof vents.
for x,c in [(-13,teal),(0,iron),(13,clay)]:
    for s in (-1,1):
        box(x+s*3.8,1.9,-19.8,.17,3.8,3.8,c)
        for j in range(14):
            box(x+s*3.8,1.9,-21.5+j*.26,.25,3.8,.09,zinc)
        box(x+s*2.85,1.8,-21,.32,3.6,.33,iron)
        box(x+s*2.85,1,-20.8,.28,2,.19,amber)
        for y in (.45,1.1,1.75):
            box(x+s*2.85,y,-20.69,.3,.27,.03,coal)
        box(x+s*2.1,3.7,-19,1.8,.12,.34,cream)
    box(x,1.62,-21.1,5.4,3.25,.25,coal)
    for j in range(19):
        box(x,.3+j*.15,-20.94,5.2,.134,.11,zinc if j>14 else iron)
    for j in range(3):
        box(x-1.9+j*1.9,2.13,-20.85,1.55,.48,.09,coal)
        box(x-1.9+j*1.9,2.13,-20.78,1.4,.38,.06,teal)
    box(x,4.4,-20,4.3,.74,1.9,zinc)
    for j in range(11):
        box(x,4.14+j*.052,-19,4,.028,.1,coal)
    for j in range(2):
        xx=x+2.8+j*.54
        pipe((xx,4,-20),(xx,5.5-j*.5,-20),.18,iron)
        pipe((xx,5.5-j*.5,-20),(xx,5.67-j*.5,-20),.28,zinc,.12)
# Paired industrial pipelines and elevated service catwalks around perimeter.
for s in (-1,1):
    for y in (2.8,3.47):
        pipe((s*25,y,-24),(s*25,y,24),.28,clay if y<3 else zinc)
    for z in range(-24,25,4):
        box(s*25,1.95,z,.2,3.9,.22,iron)
        for y in (2.8,3.47):
            pipe((s*25,y,z-.07),(s*25,y,z+.07),.33,iron)
    for x in (6.45,19.5):
        for j in range(3):
            xx=s*x+j*.77-.77
            pipe((xx,0,-18),(xx,1.16,-18),.35,clay if j%2 else teal,n=20)
            for y in (.1,.42,.88,1.12):
                pipe((xx,y,-18),(xx,y+.045,-18),.37,iron,n=20)

for c,bm in groups.items():
    bmesh.ops.bevel(bm,geom=list(bm.edges),offset=.018,segments=2,affect='EDGES',
                    clamp_overlap=True)
    mesh=bpy.data.meshes.new(c)
    bm.to_mesh(mesh)
    bm.free()
    obj=bpy.data.objects.new('Mill '+c,mesh)
    bpy.context.collection.objects.link(obj)
    mat=bpy.data.materials.new(c)
    mat.diffuse_color=tuple((int(c[i:i+2],16)/255)**2.2 for i in (0,2,4))+(1,)
    mat.metallic=.46
    mat.roughness=.61
    mat.use_nodes=True
    shader=mat.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value=mat.diffuse_color
    shader.inputs['Metallic'].default_value=mat.metallic
    shader.inputs['Roughness'].default_value=mat.roughness
    mesh.materials.append(mat)
bpy.ops.export_scene.gltf(filepath=str(out),export_yup=True)
