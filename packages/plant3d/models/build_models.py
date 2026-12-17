"""Deterministic Blender 5.x equipment library. Run with the bpy Python in BRIEF.md.

Local pipe axis X, Blender Z up; glTF converts to Y up. All ports: ±1, 1.35.
Static parts are joined by material. Motion nodes retain origins at their pivots.
"""
import bpy, math, os, random, sys
from mathutils import Vector
from pathlib import Path

random.seed(37)
ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets'
OUT.mkdir(exist_ok=True)
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
M = {}
def mat(name, color, metal=0, rough=.4):
    m=bpy.data.materials.new(name); m.diffuse_color=(*color,1); m.use_nodes=True
    bs=m.node_tree.nodes.get('Principled BSDF')
    bs.inputs['Base Color'].default_value=(*color,1)
    bs.inputs['Metallic'].default_value=metal; bs.inputs['Roughness'].default_value=rough
    M[name]=m; return m
mat('machined',(.25,.30,.33),.94,.30)
mat('flange',(.38,.42,.43),.92,.24)
mat('cast',(.018,.029,.047),.22,.37)
mat('petrol',(.035,.105,.117),.42,.32)
mat('black',(.018,.025,.027),.3,.38)
mat('stud',(.33,.30,.205),.85,.29)
mat('ceramic',(.32,.38,.37),.15,.38)
mat('glass',(.025,.082,.082),.64,.14)
mat('lamp',(.45,.8,.65),.15,.25)
mat('grout',(.145,.17,.165),.05,.88)
mat('sightback',(.15,.24,.23),.1,.32)
mat('wetsteel',(.08,.13,.155),.9,.26)
bs=M['sightback'].node_tree.nodes.get('Principled BSDF')
bs.inputs['Emission Color'].default_value=(.08,.19,.17,1)
bs.inputs['Emission Strength'].default_value=.5

root=None
def parent(name):
    global root
    root=bpy.data.objects.new(name,None); bpy.context.collection.objects.link(root)
    return root
def finish(obj,name,material,bevel=.02):
    obj.name=name; obj.data.materials.append(M[material]); obj.parent=root
    if bevel:
        mod=obj.modifiers.new('Manufactured edge radii','BEVEL'); mod.width=bevel; mod.segments=1 if any(s in name for s in ['nut','bolt','stud','tick','rib']) else 2
        bpy.context.view_layer.objects.active=obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
    if obj.type=='MESH':
        for p in obj.data.polygons:p.use_smooth=True
        mod=obj.modifiers.new('Face weighted normals','WEIGHTED_NORMAL'); mod.keep_sharp=True; mod.weight=40
        bpy.context.view_layer.objects.active=obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return obj
def box(name,p,s,ma='machined',bevel=.025):
    bpy.ops.mesh.primitive_cube_add(size=1,location=p); o=bpy.context.object
    o.dimensions=s; bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    return finish(o,name,ma,bevel)
def cyl(name,p,r,h,ma='machined',axis='Z',n=24):
    # Axial rings prevent dark flange-end AO being interpolated across a long
    # unsegmented side face. Circumferential resolution is unchanged.
    segments=max(1,min(12,math.ceil(h/.20))) if h>r*1.8 else 1
    verts=[];faces=[]
    for j in range(segments+1):
        for k in range(n):
            a=k*math.tau/n;verts.append((r*math.cos(a),r*math.sin(a),-h/2+h*j/segments))
    for j in range(segments):
        for k in range(n):q=(k+1)%n;faces.append((j*n+k,j*n+q,(j+1)*n+q,(j+1)*n+k))
    faces += [tuple(reversed(range(n))),tuple(range(segments*n,(segments+1)*n))]
    me=bpy.data.meshes.new(name);me.from_pydata(verts,[],faces);me.update()
    o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o);o.location=p
    bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
    if axis=='X':o.rotation_euler[1]=math.pi/2
    if axis=='Y':o.rotation_euler[0]=math.pi/2
    bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
    return finish(o,name,ma,min(.012,h*.18,r*.12))
def uv(name,p,s,ma='cast'):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32,ring_count=16,location=p)
    o=bpy.context.object; o.scale=s
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    return finish(o,name,ma,0)
def torus(name,p,major,minor,ma='machined',axis='Z'):
    bpy.ops.mesh.primitive_torus_add(major_segments=32,minor_segments=8,location=p,major_radius=major,minor_radius=minor)
    o=bpy.context.object
    if axis=='X':o.rotation_euler[1]=math.pi/2
    if axis=='Y':o.rotation_euler[0]=math.pi/2
    bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
    return finish(o,name,ma,0)
def tube(name,pts,r=.025,ma='black'):
    cu=bpy.data.curves.new(name,'CURVE');cu.dimensions='3D';cu.resolution_u=7;cu.bevel_depth=r;cu.bevel_resolution=2
    sp=cu.splines.new('BEZIER');sp.bezier_points.add(len(pts)-1)
    for b,p in zip(sp.bezier_points,pts):b.co=p;b.handle_left_type='AUTO';b.handle_right_type='AUTO'
    o=bpy.data.objects.new(name,cu);bpy.context.collection.objects.link(o);o.parent=root;cu.materials.append(M[ma])
    bpy.context.view_layer.objects.active=o;o.select_set(True);bpy.ops.object.convert(target='MESH');o.select_set(False)
    return o
def lathe(name,profile,ma='machined',segments=40):
    vertices=[];faces=[]
    for radius,z in profile:
        for k in range(segments):
            a=math.tau*k/segments;vertices.append((radius*math.cos(a),radius*math.sin(a),z))
    for j in range(len(profile)-1):
        for k in range(segments):
            q=(k+1)%segments;faces.append((j*segments+k,j*segments+q,(j+1)*segments+q,(j+1)*segments+k))
    me=bpy.data.meshes.new(name);me.from_pydata(vertices,[],faces);me.update()
    o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o);return finish(o,name,ma,0)
def ring_mesh(name,p,outer,inner,depth,axis='X',ma='machined'):
    # Turned annulus with a genuinely open bore.
    vs=[];fs=[];N=32
    for x,r in [(-depth/2,outer),(depth/2,outer),(-depth/2,inner),(depth/2,inner)]:
        for i in range(N):
            a=i*math.tau/N;v=[x,r*math.cos(a),r*math.sin(a)]
            if axis=='Z':v=[v[1],v[2],v[0]]
            if axis=='Y':v=[v[1],v[0],v[2]]
            vs.append(tuple(v[j]+p[j] for j in range(3)))
    for a,b in [(0,1),(1,3),(3,2),(2,0)]:
        for i in range(N):j=(i+1)%N;fs.append((a*N+i,a*N+j,b*N+j,b*N+i))
    me=bpy.data.meshes.new(name);me.from_pydata(vs,[],fs);me.update()
    o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o)
    return finish(o,name,ma,.006)
def flange(x,z=1.35,r=.29,axis='X',y=0):
    p=(x,y,z);ring_mesh('turned flange',p,r,.158,.105,axis,'flange')
    torus('gasket',p,r*.80,.011,'black',axis)
    for k in range(8):
        a=math.tau*k/8;v=[x,y+r*.79*math.cos(a),z+r*.79*math.sin(a)]
        if axis=='Z':v=[x+r*.79*math.cos(a),y+r*.79*math.sin(a),z]
        if axis=='Y':v=[x+r*.79*math.cos(a),y,z+r*.79*math.sin(a)]
        cyl('hex nut',v,.034,.145,'stud',axis,6)
def pivot(name,p,objects):
    bpy.context.view_layer.update()
    worlds=[o.matrix_world.copy() for o in objects]
    e=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(e);e.parent=root;e.location=p
    bpy.context.view_layer.update()
    for o,world in zip(objects,worlds):
        o.parent=e;o.matrix_world=world
    return e
def wheel(p):
    objs=[torus('handwheel rim',p,.255,.026,'black','X'),cyl('handwheel hub',p,.065,.10,'machined','X')]
    for a in [0,math.tau/3,math.tau*2/3]:
        o=box('wheel spoke',p,(.035,.44,.028),'black',.009);o.rotation_euler.x=a;objs.append(o)
    return pivot('handwheel',p,objs)
def actuator(z,quarter=False):
    gear=box('gearcase',(0,0,z),(.60,.52,.40),'petrol',.055)
    # Recess cut into the cast gearbox, rather than a plate floating on its face.
    bpy.ops.mesh.primitive_cube_add(size=1,location=(.08,-.27,z));cut=bpy.context.object;cut.dimensions=(.29,.12,.24);cut.data.materials.append(M['petrol'])
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    mod=gear.modifiers.new('Machined indicator recess','BOOLEAN');mod.operation='DIFFERENCE';mod.object=cut
    bpy.context.view_layer.objects.active=gear;bpy.ops.object.modifier_apply(modifier=mod.name);bpy.data.objects.remove(cut,do_unlink=True)
    for x in [-.255,.255]:
        box('gearbox endcap',(x,0,z),(.055,.55,.43),'petrol',.02)
    for i in range(7):box('cooling rib',(.12,-.23+i*.077,z+.20),(.52,.025,.045),'petrol',.005)
    cyl('motor',(.04,.47,z),.195,.46,'petrol','Y')
    for i in range(6):torus('motor rib',(.04,.28+i*.065,z),.195,.012,'petrol','Y')
    wheel((-.43,0,z))
    for y in [-.15,.13]:
        cyl('cable gland',(.34,y,z-.07),.05,.15,'stud','X',12)
        tube('cable drop',[(.43,y,z-.07),(.53,y,z-.3),(.54,y,.20),(.60,y,.055)],.018)
        box('floor conduit box',(.60,y,.045),(.20,.16,.09),'black',.015)
    box('local glazing',(.08,-.277,z),(.26,.023,.21),'glass',.015)
    o=box('indicator',(0,-.295,z),(.023,.015,.14),'ceramic',.002)
    pivot('indicator',(0,-.295,z),[o])
    cyl('beacon base',(0,0,z+.28),.15,.10,'black')
    lamp=ring_mesh('status lamp',(0,0,z+.30),.31,.27,.105,'Z','lamp')
    lamp.name='status_ring'
    o=box('position vane',(0,0,z+.37),(.22,.045,.05),'ceramic',.007)
    pivot('beacon',(0,0,z+.37),[o])
def valve(style):
    parent('valve_'+style)
    for x in [-.94,.94]:flange(x)
    for x in [-.69,.69]:cyl('spool neck',(x,0,1.35),.178,.92 if style=='butterfly' else .48,'cast','X')
    if style=='gate':
        uv('cast gate body',(0,0,1.35),(.46,.29,.45))
        box('bonnet flange',(0,0,1.68),(.73,.58,.13),'cast',.06)
        box('tapered bonnet',(0,0,1.96),(.42,.37,.53),'cast',.12)
        for x in [-.29,.29]:
            for y in [-.2,.2]:cyl('bonnet stud',(x,y,1.78),.037,.15,'stud','Z',6)
        cyl('packing',(0,0,2.27),.14,.17,'machined')
        cyl('fixed exposed spindle',(0,0,2.50),.045,.62,'machined')
        for x in [-.23,.23]:box('yoke',(x,0,2.52),(.07,.15,.52),'cast',.018)
        box('yoke bridge',(0,0,2.78),(.55,.29,.1),'cast',.025)
        o=cyl('rising spindle',(0,0,2.59),.048,.54,'machined')
        # The spindle comes out through the crown, so an open gate valve is taller than a closed one.
        top=cyl('rising spindle crown',(0,0,3.13),.052,.60,'machined')
        cap=cyl('spindle cap',(0,0,3.44),.082,.05,'ceramic')
        pivot('stem',(0,0,2.59),[o,top,cap]);actuator(2.99)
        cyl('crown collar',(0,0,3.34),.092,.05,'machined')
    elif style=='globe':
        uv('globular casting',(0,0,1.35),(.56,.42,.49))
        cyl('bonnet neck',(0,0,1.87),.22,.42,'cast')
        cyl('gland follower',(0,0,2.12),.15,.09,'petrol')
        cyl('gland bush',(0,0,2.19),.085,.07,'machined')
        ring_mesh('bonnet joint',(0,0,1.83),.32,.09,.12,'Z','cast')
        for k in range(6):
            a=k*math.tau/6;cyl('bonnet bolt',(.26*math.cos(a),.26*math.sin(a),1.94),.034,.15,'stud','Z',6)
        for x in [-.19,.19]:box('yoke',(x,0,2.22),(.055,.12,.36),'cast',.012)
        o=cyl('spindle',(0,0,2.22),.043,.36);pivot('stem',(0,0,2.22),[o]);actuator(2.58)
    elif style=='butterfly':
        ring_mesh('wafer body',(0,0,1.35),.365,.16,.19,'X','cast')
        for x in [-.19,.19]:flange(x,r=.325)
        cyl('quarter turn neck',(0,0,1.88),.13,.46,'cast')
        actuator(2.24,True)
    else:
        cyl('ball housing',(0,0,1.35),.34,.70,'cast','X')
        for x in [-.39,.39]:flange(x,r=.3)
        cyl('drive stem',(0,0,1.79),.1,.26,'machined');actuator(2.04,True)
        cyl('beacon crown',(0,0,2.43),.20,.13,'glass')
        for o in root.children:
            if o.name.startswith('status_ring') or o.type=='EMPTY' and o.name.startswith('beacon'):o.location.z+=.18
    # A bolted pedestal carries the body down to the slab.
    cyl('pedestal post',(0,0,.56),.07,1.0,'cast')
    cyl('pedestal saddle',(0,0,.95),.15,.10,'cast')
    box('pedestal base',(0,0,.035),(.46,.36,.07),'cast',.014)
    for x in [-.17,.17]:
        for y in [-.12,.12]:cyl('pedestal stud',(x,y,.085),.022,.05,'stud',n=6)

for s in ['gate','globe','butterfly','ball']:valve(s)

parent('pump')
box('grouted plinth',(0,0,.10),(1.75,1.42,.20),'grout',.055)
box('baseplate',(0,0,.25),(1.57,1.24,.13),'cast',.035)
for x in [-.65,.65]:
    for y in [-.49,.49]:cyl('anchor bolt',(x,y,.37),.042,.17,'stud','Z',6)
for x in [-.31,.31]:box('cast foot',(x,0,.65),(.18,.62,.72),'cast',.035)
uv('inline volute',(0,0,1.35),(.52,.49,.43),'cast')
for x in [-.72,.72]:cyl('inline neck',(x,0,1.35),.185,.48,'cast','X')
for x in [-.96,.96]:flange(x,r=.33)
for z in [1.10,1.24,1.40,1.55]:torus('volute rib',(0,0,z),.45,.018,'cast')
ring_mesh('lantern foot',(0,0,1.79),.39,.19,.12,'Z','cast')
for x,y in [(-.28,-.22),(.28,-.22),(-.28,.22),(.28,.22)]:box('open lantern',(x,y,2.18),(.065,.065,.76),'cast',.012)
shaft=cyl('coupling shaft',(0,0,2.18),.13,.55,'machined')
key=box('rotating coupling key',(.133,0,2.18),(.035,.075,.27),'ceramic',.006)
hub=cyl('coupling hub',(0,0,2.17),.19,.16,'black')
pivot('shaft',(0,0,2.18),[shaft,key,hub])
for z in [1.94,2.15,2.39]:torus('coupling guard',(0,0,z),.245,.012,'black')
for k in range(8):
    a=k*math.tau/8;cyl('guard wire',(.245*math.cos(a),.245*math.sin(a),2.16),.008,.46,'black')
ring_mesh('motor flange',(0,0,2.58),.41,.13,.13,'Z','cast')
cyl('vertical motor',(0,0,3.15),.365,1.05,'petrol')
for k in range(24):
    a=k*math.tau/24;o=box('vertical cooling fin',(.37*math.cos(a),.37*math.sin(a),3.15),(.09,.022,.93),'petrol',.005);o.rotation_euler.z=a
cyl('top fan cowl',(0,0,3.78),.415,.23,'petrol')
for r in [.12,.23,.34]:torus('fan grille',(0,0,3.905),r,.009,'black')
box('terminal box',(.36,-.10,3.18),(.32,.40,.34),'petrol',.03)
for z in [3.10,3.25]:cyl('motor cable gland',(.55,-.10,z),.045,.12,'stud','X',12)
tube('motor cable',[(.62,-.10,3.1),(.72,-.12,2.8),(.68,-.3,.23),(.68,-.3,.055)],.024)
box('floor conduit box',(.68,-.3,.045),(.23,.20,.09),'black',.015)
lamp=ring_mesh('status lamp',(0,0,3.84),.435,.405,.115,'Z','lamp');lamp.name='status_ring'

parent('drive_vfd')
box('cabinet',(0,0,1.2),(.64,.34,1.10),'ceramic',.035)
box('door',(0,-.185,1.2),(.57,.025,.99),'cast',.012)
box('display',(0,-.205,1.44),(.31,.02,.18),'glass',.012)
for i in range(5):box('cabinet vent',(0,-.21,.85+i*.05),(.39,.02,.014),'black',.002)
cyl('pedestal',(0,0,.4),.065,.8,'machined');box('pedestal foot',(0,0,.06),(.47,.4,.1),'cast',.02)
parent('drive_direct')
box('starter',(0,0,1.05),(.39,.24,.53),'ceramic',.025)
for x in [-.09,.09]:cyl('starter switch',(x,-.14,1.07),.04,.04,'black','Y')
cyl('pedestal',(0,0,.4),.055,.8);box('foot',(0,0,.05),(.35,.3,.09),'cast')

def gauge(p):
    x,y,z=p;cyl('gauge case',p,.125,.09,'machined','Y')
    cyl('gauge face',(x,y-.052,z),.109,.012,'ceramic','Y')
    o=box('gauge needle',(x,y-.064,z+.025),(.012,.008,.14),'black',.001);o.rotation_euler.y=-.55
    for k in range(9):
        a=k*math.pi/6+.5;box('gauge tick',(x+.087*math.sin(a),y-.065,z+.087*math.cos(a)),(.009,.006,.012),'black',0)
parent('filter')
for x,y in [(-.46,-.4),(.46,-.4),(0,.48)]:
    box('vessel leg',(x,y,.47),(.12,.12,.94),'cast',.018);box('anchor shoe',(x,y,.07),(.27,.25,.11),'machined',.012)
profile=[(.59*math.sin(k*math.pi/16),.84-.25*math.cos(k*math.pi/16)) for k in range(9)]
profile += [(.59,.84+(2.68-.84)*k/12) for k in range(1,13)]
profile += [(.59*math.cos(k*math.pi/16),2.68+.25*math.sin(k*math.pi/16)) for k in range(1,9)]
lathe('formed pressure vessel',profile)
for z in [.84,2.68]:torus('circumferential weld',(0,0,z),.591,.010,'stud')
for x in [-.78,.78]:cyl('inline nozzle',(x,0,1.35),.16,.45,'machined','X')
for x in [-.96,.96]:flange(x)
cyl('manway',(0,-.59,1.85),.23,.11,'cast','Y')
torus('manway gasket',(0,-.66,1.85),.24,.016,'black','Y')
for k in range(8):
    a=k*math.tau/8;cyl('manway bolt',(.205*math.cos(a),-.67,1.85+.205*math.sin(a)),.027,.06,'stud','Y',6)
cyl('gauge stem',(.24,-.23,2.92),.025,.24);gauge((.24,-.26,3.03))

parent('exchanger')
cyl('tube shell',(0,0,1.35),.43,1.40,'machined','X')
for x in [-.72,.72]:
    cyl('end bonnet',(x,0,1.35),.47,.19,'cast','X');flange(x,r=.48)
for x in [-.96,.96]:flange(x)
for x in [-.5,.5]:
    box('saddle',(x,0,.69),(.16,.62,.65),'cast',.03);box('saddle base',(x,0,.30),(.32,.84,.14),'cast',.02)
for x in [-.4,.4]:cyl('service nozzle',(x,0,1.89),.11,.3);flange(x,2.04,.19,'Z')

parent('sensor')
cyl('instrument stand',(0,0,.77),.045,1.54)
box('stand foot',(0,0,.06),(.40,.32,.10),'cast',.015)
box('transmitter housing',(0,0,1.77),(.45,.24,.42),'petrol',.045)
box('LCD bezel',(0,-.14,1.82),(.34,.04,.23),'black',.015)
box('LCD',(0,-.164,1.82),(.29,.012,.16),'glass',.008)
box('nameplate',(0,-.14,1.59),(.26,.016,.08),'machined',.004)
cyl('cable gland',(.26,0,1.7),.04,.11,'stud','X',12)
tube('instrument cable',[(.31,0,1.7),(.38,0,1.46),(.21,0,.3),(.30,0,.045)],.012)
box('floor conduit box',(.30,0,.035),(.16,.14,.07),'black',.01)
tube('impulse connection',[(0,0,1.53),(0,-.22,1.35),(0,-.63,1.35),(0,-1,1.35)],.005,'machined')

parent('terminal')
tube('floor entry elbow',[(.50,0,1.35),(.28,0,1.35),(.03,0,1.13),(0,0,.8),(0,0,.14)],.16,'machined')
flange(.50)
ring_mesh('floor sleeve',(0,0,.14),.35,.17,.12,'Z','flange')
for x in [-.52,.52]:box('grating frame',(x,0,.055),(.065,1.10,.11),'cast',.012)
for y in [-.52,.52]:box('grating frame',(0,y,.055),(1.10,.065,.11),'cast',.012)
for x in [-.43,-.32,-.21,.21,.32,.43]:box('grating bar',(x,0,.07),(.025,.96,.045),'machined',.004)
for k in range(6):
    a=k*math.tau/6;cyl('sleeve bolt',(.285*math.cos(a),.285*math.sin(a),.22),.027,.08,'stud','Z',6)

parent('pipe_stub')
cyl('brushed stub',(0,0,1.35),.158,.65,'machined','X')
for x in [-.325,.325]:flange(x)

# Welded fittings. Boolean union and a real fillet replace intersecting tubes
# at a tee. Local centre is zero; the renderer places it at process height.
for fitting in ['tee','cross']:
    parent(fitting)
    run=cyl('forged run',(0,0,0),.15,.86,'machined','X',24)
    branch=cyl('branch', (0,-.215 if fitting=='tee' else 0,0),.15,.43 if fitting=='tee' else .86,'machined','Y',24)
    mod=run.modifiers.new('Welded branch union','BOOLEAN');mod.operation='UNION';mod.object=branch
    bpy.context.view_layer.objects.active=run;bpy.ops.object.modifier_apply(modifier=mod.name);bpy.data.objects.remove(branch,do_unlink=True)
    bevel=run.modifiers.new('Branch weld fillet','BEVEL');bevel.width=.025;bevel.segments=3
    bpy.context.view_layer.objects.active=run;bpy.ops.object.modifier_apply(modifier=bevel.name)
    for x in [-.40,.40]:torus('run weld',(x,0,0),.152,.008,'stud','X')
    for y in ([-.40] if fitting=='tee' else [-.40,.40]):torus('branch weld',(0,y,0),.152,.008,'stud','Y')

# Rounded-rectangle open tank; thickness and base are real geometry.
def rounded_ring(w,d,r,z):
    v=[]
    for cx,cy,start in [(w/2-r,d/2-r,0),(-w/2+r,d/2-r,90),(-w/2+r,-d/2+r,180),(w/2-r,-d/2+r,270)]:
        for k in range(9):
            a=math.radians(start+k*90/8);v.append((cx+r*math.cos(a),cy+r*math.sin(a),z))
    return v
parent('tank_shell')
v=[]
for w,d,r,z in [(1,1,.10,.18),(1,1,.10,2.55),(.976,.976,.088,2.55),(.976,.976,.088,.24)]:v+=rounded_ring(w,d,r,z)
N=36;f=[]
for a,b in [(0,1),(1,2),(2,3)]:
    for i in range(N):j=(i+1)%N;f.append((a*N+i,a*N+j,b*N+j,b*N+i))
f.append(tuple(range(3*N,4*N)))
me=bpy.data.meshes.new('formed tank shell');me.from_pydata(v,[],f);me.update()
o=bpy.data.objects.new('formed tank shell',me);bpy.context.collection.objects.link(o);finish(o,'formed tank shell','machined',.005)
me=o.data;me.materials.append(M['wetsteel'])
for polygon in me.polygons:
    # Inward-facing side panels and the base retain a darker wet finish.
    center=polygon.center;normal=polygon.normal
    if normal.x*center.x+normal.y*center.y<-.02 or normal.z>.8 and center.z<.3:polygon.material_index=1
for z in [.23,.94,1.76,2.54]:
    pts=rounded_ring(1.014,1.014,.10,z);tube('stiffening rib',pts+[pts[0]],.012,'machined')
parent('tank_lid');box('sealed lid',(0,0,2.57),(1.01,1.01,.06),'machined',.06)
cyl('manhole',(0,0,2.66),.19,.14,'cast');torus('manhole rim',(0,0,2.72),.20,.018)
parent('tank_ladder')
for x in [-.20,.20]:cyl('ladder rail',(x,0,1.36),.023,2.72)
for k in range(10):cyl('rung',(0,0,.2+k*.25),.019,.42,'machined','X')
for z in [.5,2.2]:
    for x in [-.2,.2]:cyl('ladder bracket',(x,.10,z),.018,.20,'machined','Y')
parent('tank_glass')
box('sightglass channel',(0,0,1.39),(.50,.12,2.30),'cast',.018)
box('backlit scale',(0,-.075,1.39),(.35,.025,2.13),'sightback',.01)
cyl('sightglass',(0,-.10,1.39),.12,2.13,'glass')
for k in range(21):box('graduation',(.19,-.135,.37+k*.102),(.09 if k%5==0 else .05,.015,.014),'ceramic',.001)
for z in [.29,2.49]:cyl('sightglass gland',(0,0,z),.14,.1,'stud','Z',12)
parent('tank_meniscus')
pts=rounded_ring(.972,.972,.086,0);tube('meniscus',pts+[pts[0]],.004,'glass')

def consolidate():
    # One mesh per material and template; named pivots remain separate.
    for r in [o for o in bpy.context.scene.objects if o.type=='EMPTY' and not o.parent]:
        groups={}
        for o in list(r.children):
            if o.type=='MESH':groups.setdefault(o.data.materials[0].name,[]).append(o)
        for ma,obs in groups.items():
            if ma=='lamp':continue
            bpy.ops.object.select_all(action='DESELECT')
            for o in obs:o.select_set(True)
            bpy.context.view_layer.objects.active=obs[0];bpy.ops.object.join()
            obs[0].name=r.name+'__'+ma
consolidate()
# Actual Cycles ambient occlusion baked to vertex colour, exported in GLB.
scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.samples=8
scene.render.threads_mode='FIXED';scene.render.threads=6
scene.render.bake.target='VERTEX_COLORS'
if '--no-ao' not in sys.argv:
    for r in [o for o in scene.objects if o.type=='EMPTY' and not o.parent]:
        # Move templates apart for a physically meaningful individual AO bake.
        r.location.x=list(o for o in scene.objects if o.type=='EMPTY' and not o.parent).index(r)*8
    bpy.context.view_layer.update()
    for o in list(scene.objects):
        if o.type!='MESH' or not o.data.polygons or 'lamp' in [m.name for m in o.data.materials if m]:continue
        bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
        attr=o.data.color_attributes.new(name='AO',type='BYTE_COLOR',domain='CORNER');o.data.color_attributes.active_color=attr
        bpy.ops.object.bake(type='AO')
    for r in [o for o in scene.objects if o.type=='EMPTY' and not o.parent]:r.location=(0,0,0)
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=str(OUT/'models.glb'),export_format='GLB',export_yup=True,export_apply=True,export_materials='EXPORT',export_normals=True,export_texcoords=False,export_attributes=False,export_vertex_color='ACTIVE',export_all_vertex_colors=False,export_active_vertex_color_when_no_material=True)
print('BUILT',OUT/'models.glb',(OUT/'models.glb').stat().st_size)
