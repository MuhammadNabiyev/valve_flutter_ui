import * as T from "three";
import { box, mesh, H, mergeStatic, floorText, port } from "./geometry.js";
import { buildPipes } from "./pipes.js";
import { clamp, state, COLORS, MEDIA } from "./state.js";
class PlantWorld {
  constructor(scene, library, textures, labels) {
    this.scene = scene;
    this.library = library;
    this.textures = textures;
    this.labels = labels;
    this.records = /* @__PURE__ */ new Map();
    this.group = new T.Group();
    scene.add(this.group);
    this.owned = /* @__PURE__ */ new Set();
    this.batches = [];
    this.lampTime={value:0};
    this.flow = [];
    this.bounds = new T.Box3();
    this.selected = null;
    this.hover = null;
  }
  material(p) {
    const m = new T.MeshStandardMaterial(p);
    this.owned.add(m);
    return m;
  }
  clear() {
    this.labels.clear();
    this.records.clear();
    this.batches = [];
    this.flow = [];
    this.group.traverse((o) => {
      if (o.isMesh && !o.userData.library) {
        o.geometry.dispose();
        if (o.material?.isShaderMaterial) o.material.dispose();
      }
      ;
      if (o.userData.transientMaterial) {
        o.material.map?.dispose();
        o.material.dispose();
      }
    });
    this.group.clear();
    for (const m of this.owned) m.dispose();
    this.owned.clear();
    this.outlineMaterial = null;
  }
  build(input) {
    this.clear();
    const finite = (v) => typeof v === "number" && Number.isFinite(v) && Math.abs(v) < 1e7;
    this.design = { nodes: (Array.isArray(input.nodes) ? input.nodes : []).filter((n) => n && n.id != null && finite(n.x) && finite(n.y)).map((n) => ({ ...n, id: String(n.id), props: n.props || {}, turns: finite(n.turns) ? n.turns % 4 : 0 })), edges: (Array.isArray(input.edges) ? input.edges : []).filter(Boolean), boundary: input.boundary };
    const ns = this.design.nodes, bb = new T.Box3();
    for (const n of ns) {
      const w = n.kind === "tank" || n.kind === "zone" ? finite(n.w) ? Math.abs(n.w) / 80 : 2 : 1.5, d = n.kind === "tank" || n.kind === "zone" ? finite(n.h) ? Math.abs(n.h) / 80 : 2 : 1.5;
      bb.expandByPoint(new T.Vector3(n.x / 40 - w, 0, n.y / 40 - d));
      bb.expandByPoint(new T.Vector3(n.x / 40 + w, 3.5, n.y / 40 + d));
    }
    if (bb.isEmpty()) bb.set(new T.Vector3(-5, 0, -5), new T.Vector3(5, 3, 5));
    let boundary = (Array.isArray(input.boundary) ? input.boundary : []).filter((p) => Array.isArray(p) && finite(p[0]) && finite(p[1]));
    if (boundary.length < 3) {
      const a = bb.min, b = bb.max;
      const r = 0.9;
      const s = new T.Shape();
      s.moveTo(a.x - 1 + r, a.z - 1);
      s.lineTo(b.x + 1 - r, a.z - 1);
      s.quadraticCurveTo(b.x + 1, a.z - 1, b.x + 1, a.z - 1 + r);
      s.lineTo(b.x + 1, b.z + 1 - r);
      s.quadraticCurveTo(b.x + 1, b.z + 1, b.x + 1 - r, b.z + 1);
      s.lineTo(a.x - 1 + r, b.z + 1);
      s.quadraticCurveTo(a.x - 1, b.z + 1, a.x - 1, b.z + 1 - r);
      s.lineTo(a.x - 1, a.z - 1 + r);
      s.quadraticCurveTo(a.x - 1, a.z - 1, a.x - 1 + r, a.z - 1);
      boundary = s.getPoints(6).map((p) => [p.x * 40, p.y * 40]);
    }
    for (const p of boundary) bb.expandByPoint(new T.Vector3(p[0] / 40, 0, p[1] / 40));
    this.bounds.copy(bb);
    const concrete = this.material({ color: "#4c5d66", map: this.textures.diff, normalMap: this.textures.normal, normalScale: new T.Vector2(0.22, 0.22), roughnessMap: this.textures.rough, roughness: 0.82, aoMap: this.textures.ao, aoMapIntensity: 0.8, metalness: 0.08 });
    const zones=ns.filter(n=>n.kind==='zone').slice(0,16);
    concrete.onBeforeCompile=shader=>{
      shader.vertexShader='varying vec2 vSlab;\n'+shader.vertexShader;
      shader.vertexShader=shader.vertexShader.replace('#include <begin_vertex>','#include <begin_vertex>\nvSlab=position.xy;');
      shader.fragmentShader='varying vec2 vSlab;\n'+shader.fragmentShader;
      shader.fragmentShader=shader.fragmentShader.replace('#include <roughnessmap_fragment>','#include <roughnessmap_fragment>\nroughnessFactor=max(.82,roughnessFactor);');
      shader.fragmentShader=shader.fragmentShader.replace('#include <map_fragment>',`#include <map_fragment>
float neutralConcrete=dot(diffuseColor.rgb,vec3(.2126,.7152,.0722));diffuseColor.rgb=mix(diffuseColor.rgb,vec3(neutralConcrete),.88)*vec3(.86,1.0,1.08);
${zones.map((n,k)=>`if(abs(vSlab.x-${(n.x/40).toFixed(4)})<${((n.w||160)/80).toFixed(4)}&&abs(vSlab.y+${(n.y/40).toFixed(4)})<${((n.h||160)/80).toFixed(4)})diffuseColor.rgb*=vec3(${[1.10,1.025,.95,1.07][k%4]},${[1.13,1.07,1.04,1.02][k%4]},${[1.14,1.10,1.08,.98][k%4]});`).join('\n')}`);
    };
    const edgeMat=this.material({color:'#48555c',roughness:.58,metalness:.12});
    const shape = new T.Shape(boundary.map((p) => new T.Vector2(p[0] / 40, -p[1] / 40)));
    const floor = mesh(new T.ExtrudeGeometry(shape, { depth: 0.27, bevelEnabled: true, bevelSegments: 3, steps: 1, bevelSize: 0.065, bevelThickness: 0.045 }), [concrete,edgeMat]);
    floor.rotation.x = -Math.PI / 2;
    floor.position.y = -0.29;
    floor.name = "slab";
    floor.castShadow=false;
    const pos = floor.geometry.attributes.position, uv = floor.geometry.attributes.uv;
    for (let i = 0; i < pos.count; i++) uv.setXY(i, pos.getX(i) / 4, pos.getY(i) / 4);
    floor.geometry.setAttribute("uv1", uv.clone());
    this.group.add(floor);
    const hallMat=new T.MeshBasicMaterial({color:'#1b2225',toneMapped:false});this.owned.add(hallMat);
    const hall=mesh(new T.PlaneGeometry(500,500),hallMat);
    hall.rotation.x=-Math.PI/2;hall.position.set(bb.getCenter(new T.Vector3()).x,-.365,bb.getCenter(new T.Vector3()).z);hall.name='hall';hall.castShadow=false;this.group.add(hall);
    const hc=bb.getCenter(new T.Vector3()),he=Math.max(bb.max.x-bb.min.x,bb.max.z-bb.min.z);
    hall.material.fog=false;hall.material.onBeforeCompile=shader=>{
      shader.vertexShader='varying vec2 vHall;\n'+shader.vertexShader;shader.vertexShader=shader.vertexShader.replace('#include <begin_vertex>','#include <begin_vertex>\nvHall=(modelMatrix*vec4(position,1.)).xz;');shader.fragmentShader='varying vec2 vHall;\n'+shader.fragmentShader;
      const bg=new T.Color('#0E1213');shader.fragmentShader=shader.fragmentShader.replace('#include <tonemapping_fragment>',`#include <tonemapping_fragment>\nfloat hallFade=smoothstep(${(he*.45).toFixed(4)},${(he*1.2).toFixed(4)},length(vHall-vec2(${hc.x.toFixed(4)},${hc.z.toFixed(4)})));gl_FragColor.rgb=mix(gl_FragColor.rgb,vec3(${bg.r},${bg.g},${bg.b}),hallFade);`);
    };
    const staticGroup = new T.Group();
    this.group.add(staticGroup);
    const mats = { pipe: this.material({ color: "#72838b", metalness: 0.96, roughness: 0.30 }), weld: this.material({ color: "#48595a", metalness: 0.85, roughness: 0.42 }), instrument: this.material({ color: "#829b9d", metalness: 0.9, roughness: 0.28 }), support: this.material({ color: "#374a51", metalness: 0.67, roughness: 0.46 }), arrow: this.material({ color: "#919f9e", metalness: 0.2, roughness: 0.65 }), media: {} };
    mats.pipe.onBeforeCompile=shader=>{shader.fragmentShader=shader.fragmentShader.replace('#include <roughnessmap_fragment>','#include <roughnessmap_fragment>\nfloat brush=sin(vViewPosition.y*440.)*max(0.,1.-fwidth(vViewPosition.y*440.));roughnessFactor=clamp(roughnessFactor+brush*.045,.22,.44);')};
    for (const [k, v] of Object.entries(MEDIA)) mats.media[k] = this.material({ color: new T.Color(v[0]).multiplyScalar(0.46), metalness: 0.25, roughness: 0.62 });
    const jointMat = this.material({ color: "#1e2827", roughness: 1 });
    const inside = (x, z) => {
      let yes = false;
      for (let i = 0, j = boundary.length - 1; i < boundary.length; j = i++) {
        const a = boundary[i].map((v) => v / 40), b = boundary[j].map((v) => v / 40);
        if (a[1] > z !== b[1] > z && x < (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]) + a[0]) yes = !yes;
      }
      return yes;
    };
    for (let x = Math.ceil(bb.min.x / 8) * 8; x < bb.max.x; x += 8) {
      for (let z = bb.min.z; z < bb.max.z; z += 0.3) if (inside(x, z) && inside(x, z + 0.3)) staticGroup.add(box(0.018, 6e-3, 0.3, jointMat, [x, -2e-3, z + 0.15]));
    }
    for (let z = Math.ceil(bb.min.z / 8) * 8; z < bb.max.z; z += 8) {
      for (let x = bb.min.x; x < bb.max.x; x += 0.3) if (inside(x, z) && inside(x + 0.3, z)) staticGroup.add(box(0.3, 6e-3, 0.018, jointMat, [x + 0.15, -2e-3, z]));
    }
    const paint = this.material({ color: "#85928d", transparent: true, opacity: 0.45, roughness: 1, polygonOffset: true, polygonOffsetFactor: -2 });
    for (const n of ns) {
      if (n.kind === "zone") {
        const w = Math.max(1, (n.w || 160) / 40), d = Math.max(1, (n.h || 160) / 40), x = n.x / 40, z = n.y / 40;
        for (let a = -w / 2; a < w / 2; a += 0.9) for (const side of [-1, 1]) staticGroup.add(box(Math.min(0.62, w / 2 - a), 8e-3, 0.035, paint, [x + a + 0.31, 8e-3, z + side * d / 2]));
        for (let a = -d / 2 + 0.6; a < d / 2 - 0.3; a += 0.9) for (const side of [-1, 1]) staticGroup.add(box(0.035, 8e-3, 0.62, paint, [x + side * w / 2, 8e-3, z + a + 0.31]));
        const tw=Math.min(w-1,Math.max(5,(n.title||'').length*.52)),th=tw/8;
        const candidates=[];
        for(const zz of [z+d/2-.7,z-d/2+.7,z+d/2-1.5,z-d/2+1.5])for(const xx of [x-w/2+tw/2+.5,x+w/2-tw/2-.5,x])candidates.push([xx,zz]);
        const occupied=(xx,zz)=>ns.some(o=>!['zone','label','junction','sensor'].includes(o.kind)&&Math.abs(xx-o.x/40)<tw/2+(o.kind==='tank'?(o.w||160)/80:1.15)&&Math.abs(zz-o.y/40)<th/2+(o.kind==='tank'?(o.h||160)/80:.65));
        const [tx,tz]=candidates.find(([xx,zz])=>!occupied(xx,zz))||candidates[0];
        const t = floorText((n.title || "").toLocaleUpperCase("az"),tw,'#a6b5b6');
        t.position.set(tx, 0.022, tz);
        this.group.add(t);
        continue;
      }
      if (n.kind === "label") {
        const t = floorText(n.title || n.tag || "", Math.max(2, (n.title || n.tag || "").length * 0.3));
        t.position.set(n.x / 40, 0.018, n.y / 40);
        t.rotation.z = -(n.turns || 0) * Math.PI / 2;
        this.group.add(t);
        continue;
      }
      if (n.kind === "junction") continue;
      let kind = n.kind === "valve" ? "valve_" + (["gate", "globe", "ball", "butterfly"].includes(n.props.style) ? n.props.style : "gate") : n.kind;
      const holder = new T.Group();
      holder.position.set(n.x / 40, 0, n.y / 40);
      holder.rotation.y = -(n.turns || 0) * Math.PI / 2;
      const rec = { node: n, holder, live: null, from: 0, target: 0, position: null, transition: 0, angle: 0, height: n.kind === "valve" ? n.props.style === "gate" ? 3.8 : 2.9 : n.kind === "tank" ? 3.2 : n.kind === "filter" ? 3.1 : n.kind === "sensor" ? 2 : n.kind==='pump'?4:1.6, moving: [], water: null, lcd: null };
      this.records.set(n.id, rec);
      if (n.kind === "tank") this.tank(rec);
      else if (this.library.getObjectByName(kind)) {
        const model = this.library.getObjectByName(kind).clone(true);
        // The modelled riser opens towards +x. A sink takes its pipe from the other side.
        if (n.kind === "terminal" && n.props.role === "sink") model.rotation.y += Math.PI;
        holder.add(model);
      }
      else {
        holder.add(box(0.8, 0.5, 0.8, mats.support, [0, 0.25, 0]));
        const t = floorText(n.tag || n.title || n.kind, 2);
        t.position.set(0, 0.52, 0);
        holder.add(t);
      }
      if (n.kind === "pump") {
        const drive = this.library.getObjectByName(n.props.drive === "vfd" ? "drive_vfd" : "drive_direct").clone(true);
        drive.position.set(0.8, 0, -0.85);
        holder.add(drive);
      }
      if (n.kind === "sensor") {
        const c = document.createElement("canvas");
        c.width = 256;
        c.height = 128;
        const tex = new T.CanvasTexture(c);
        tex.colorSpace = T.SRGBColorSpace;
        const lcd = mesh(new T.PlaneGeometry(0.285, 0.14), new T.MeshBasicMaterial({ map: tex }));
        lcd.position.set(0, 1.82, 0.172);
        lcd.castShadow=false;
        lcd.userData.keep = true;
        lcd.userData.transientMaterial = true;
        holder.add(lcd);
        rec.lcd = { canvas: c, tex, mesh: lcd, value: "" };
        const plate = floorText(n.props.letters || "PT", 0.24, "#1d2929",.075);
        plate.rotation.set(0, 0, 0);
        plate.position.set(0, 1.59, 0.158);
        holder.add(plate);
      }
      if (n.kind === "terminal") {
        if(n.title||n.tag){
        const t = floorText(n.title || n.tag || "", Math.max(2, (n.title || "").length * 0.23));
        t.position.set(0, 0.015, 1.0);
        holder.add(t);
        }
        const arrowShape=new T.Shape();arrowShape.moveTo(-.38,-.065);arrowShape.lineTo(.08,-.065);arrowShape.lineTo(.08,-.18);arrowShape.lineTo(.40,0);arrowShape.lineTo(.08,.18);arrowShape.lineTo(.08,.065);arrowShape.lineTo(-.38,.065);arrowShape.closePath();
        const arrow=mesh(new T.ShapeGeometry(arrowShape),this.material({color:'#9babaa',roughness:1,transparent:true,opacity:.8,depthWrite:false}));arrow.rotation.x=-Math.PI/2;if(n.props.role==='source')arrow.rotation.z=Math.PI;arrow.position.set(.5,.018,.6);arrow.castShadow=false;holder.add(arrow);
      }
      this.group.add(holder);
      holder.updateMatrixWorld(true);
      rec.bounds = new T.Box3().setFromObject(holder);
      this.labels.add(rec);
    }
    const flangeGeo = new T.TorusGeometry(0.245, 0.025, 8, 28);
    const portKeys = /* @__PURE__ */ new Set();
    for (const e of this.design.edges) for (const ref of [e.from, e.to]) {
      const n = ns.find((n2) => n2.id === ref?.[0]);
      if (!n || ["junction", "sensor", "zone", "label"].includes(n.kind)) continue;
      const key = n.id + ":" + ref[1];
      if (portKeys.has(key)) continue;
      portKeys.add(key);
      const p = port(n, ref[1]);
      const ring = mesh(flangeGeo.clone(), mats.pipe);
      ring.position.copy(p);
      const local=n.kind==='tank'?new T.Vector3(['l','lt','lb'].includes(ref[1])?-1:['r','rt','rb'].includes(ref[1])?1:0,0,ref[1]==='t'?-1:ref[1]==='b'?1:0).applyAxisAngle(new T.Vector3(0,1,0),-(n.turns||0)*Math.PI/2):p.clone().sub(new T.Vector3(n.x/40,H,n.y/40)).normalize();
      if (local.lengthSq() < 0.1) local.set(1, 0, 0);
      ring.quaternion.setFromUnitVectors(new T.Vector3(0, 0, 1), local);
      staticGroup.add(ring);
      if (n.kind === "tank") {
        const instrument=this.design.edges.some(e=>(e.from?.[0]===n.id&&e.from?.[1]===ref[1]&&ns.find(o=>o.id===e.to?.[0])?.kind==='sensor')||(e.to?.[0]===n.id&&e.to?.[1]===ref[1]&&ns.find(o=>o.id===e.from?.[0])?.kind==='sensor'));
        if(instrument){ring.removeFromParent();ring.geometry.dispose();staticGroup.add(cylinderBetweenSafe(p.clone().addScaledVector(local,-.04),p.clone().addScaledVector(local,.10),.028,mats.instrument));staticGroup.add(cylinderBetweenSafe(p.clone().addScaledVector(local,.10),p.clone().addScaledVector(local,.15),.043,mats.weld))}
        else {
          staticGroup.add(cylinderBetweenSafe(p.clone().addScaledVector(local,-.025),p.clone().addScaledVector(local,.04),.29,mats.weld));
          staticGroup.add(cylinderBetweenSafe(p,p.clone().addScaledVector(local,.26),.16,mats.pipe));
        }
      }
    }
    flangeGeo.dispose();
    this.flow = buildPipes(this.design, staticGroup, mats, this.library);
    mergeStatic(staticGroup);
    this.instance();
    // Contact grounding remains present when integrated-GPU quality disables
    // the shadow map. Detailed surface AO still comes from the Cycles bake.
    const contactCanvas=document.createElement('canvas');contactCanvas.width=contactCanvas.height=64;const cx=contactCanvas.getContext('2d'),gradient=cx.createRadialGradient(32,32,4,32,32,31);gradient.addColorStop(0,'rgba(0,0,0,.30)');gradient.addColorStop(.4,'rgba(0,0,0,.18)');gradient.addColorStop(1,'rgba(0,0,0,0)');cx.fillStyle=gradient;cx.fillRect(0,0,64,64);
    const contactTex=new T.CanvasTexture(contactCanvas),contactMat=new T.MeshBasicMaterial({map:contactTex,transparent:true,depthWrite:false,polygonOffset:true,polygonOffsetFactor:-1});this.owned.add(contactMat);
    const contact=new T.InstancedMesh(new T.PlaneGeometry(1,1),contactMat,this.records.size),matrix=new T.Matrix4(),rotation=new T.Quaternion().setFromAxisAngle(new T.Vector3(1,0,0),-Math.PI/2);let contactIndex=0;
    for(const r of this.records.values()){const n=r.node,w=n.kind==='tank'?(n.w||160)/40: n.kind==='pump'?1.9:1.3,d=n.kind==='tank'?(n.h||160)/40:n.kind==='pump'?1.55:1.1;matrix.compose(new T.Vector3(n.x/40,.015,n.y/40),rotation,new T.Vector3(w*1.25,d*1.25,1));contact.setMatrixAt(contactIndex,matrix);contact.setColorAt(contactIndex++,new T.Color(1,1,1))}contact.userData.transientMaterial=true;contact.frustumCulled=false;this.group.add(contact);this.contact=contact;
    this.selection = new T.Group();
    this.group.add(this.selection);
    this.outline = new T.Group();
    this.group.add(this.outline);
    document.querySelector("#empty").hidden = ns.length > 0;
  }
  tank(r) {
    const n = r.node, w = clamp((n.w || 160) / 40, 1, 30), d = clamp((n.h || 160) / 40, 1, 30);
    const edges = this.design.edges.filter((e) => e.from?.[0] === n.id || e.to?.[0] === n.id);
    const medium = edges.find((e) => e.medium && e.medium !== "water")?.medium || edges[0]?.medium || "water";
    const shell = tankTemplate(this.library.getObjectByName('tank_shell'),w,d);
    r.holder.add(shell);
    if (["chemical", "oil"].includes(medium)) {
      const lid = tankTemplate(this.library.getObjectByName('tank_lid'),w,d);
      lid.traverse(o=>{if(!o.isMesh||o.material.name!=='machined')return;const original=o.material;o.material=original.clone();o.material.onBeforeCompile=original.onBeforeCompile;o.material.color.set('#647780');o.material.roughness=.47;this.owned.add(o.material)});
      r.holder.add(lid);
    }
    const ladder = this.library.getObjectByName("tank_ladder").clone(true);
    ladder.position.set(-w / 2 + 0.5, 0, d / 2 + 0.2);
    r.holder.add(ladder);
    const glass = this.library.getObjectByName("tank_glass").clone(true);
    glass.position.set(w / 2 - 0.25, 0, d / 2 + 0.07);
    r.holder.add(glass);
    const waterMat = new T.MeshPhysicalMaterial({color:medium==='water'?'#1f6b82':medium==='oil'?'#54432c':'#604450',metalness:0,roughness:.075,transparent:true,opacity:1,transmission:.58,thickness:2.4,ior:1.333,attenuationColor:new T.Color('#165361'),attenuationDistance:1.2,clearcoat:.8,clearcoatRoughness:.055,envMapIntensity:1.5,depthWrite:false});
    this.owned.add(waterMat);waterMat.userData.water=true;
    const waterTime={value:0},waterDepth={value:1};r.waterTime=waterTime;r.waterDepth=waterDepth;
    waterMat.onBeforeCompile=shader=>{
      shader.uniforms.waterTime=waterTime;shader.uniforms.waterDepth=waterDepth;
      shader.vertexShader='varying vec2 vWater; varying vec3 vWaterT; varying vec3 vWaterB;\n'+shader.vertexShader;
      shader.vertexShader=shader.vertexShader.replace('#include <begin_vertex>','#include <begin_vertex>\nvWater=position.xy;vWaterT=normalize(normalMatrix*vec3(1.,0.,0.));vWaterB=normalize(normalMatrix*vec3(0.,1.,0.));');
      shader.fragmentShader='uniform float waterTime,waterDepth; varying vec2 vWater; varying vec3 vWaterT; varying vec3 vWaterB;\n'+shader.fragmentShader;
      shader.fragmentShader=shader.fragmentShader.replace('#include <normal_fragment_maps>',`#include <normal_fragment_maps>
normal=normalize(normal+vWaterT*.014*sin(vWater.x*2.2+waterTime*.32)+vWaterB*.010*cos(vWater.y*2.6+vWater.x*.4-waterTime*.24));`);
      shader.fragmentShader=shader.fragmentShader.replace('#include <color_fragment>','#include <color_fragment>\ndiffuseColor.rgb*=mix(1.1,.72,clamp(waterDepth/2.1,0.,1.));');
      // Seen from straight above, the lamps of the hall would mirror as a white sheet: compress the highlight.
      shader.fragmentShader=shader.fragmentShader.replace('#include <opaque_fragment>','outgoingLight=mix(outgoingLight,vec3(.035,.16,.20)*(dot(outgoingLight,vec3(.2126,.7152,.0722))/.126),smoothstep(.12,.6,dot(outgoingLight,vec3(.2126,.7152,.0722)))*.75);float waterLum=dot(outgoingLight,vec3(.2126,.7152,.0722));outgoingLight*=min(1.,(.15+.05*(1.-exp(-max(0.,waterLum-.15)*1.2)))/max(waterLum,.0001));\n#include <opaque_fragment>');
      shader.fragmentShader=shader.fragmentShader.replace('#include <clearcoat_normal_fragment_maps>','#include <clearcoat_normal_fragment_maps>\n#ifdef USE_CLEARCOAT\nclearcoatNormal=normal;\n#endif');
    };
    const simpleWater=new T.MeshStandardMaterial({color:medium==='water'?'#20586a':'#54432c',metalness:.12,roughness:.075,transparent:true,opacity:.88,envMapIntensity:1.5,depthWrite:false});simpleWater.onBeforeCompile=waterMat.onBeforeCompile;this.owned.add(simpleWater);
    const waterShape=new T.Shape(),radius=Math.min(.58,w*.12,d*.12),ww=w/2-.055,dd=d/2-.055;
    waterShape.moveTo(-ww+radius,-dd);waterShape.lineTo(ww-radius,-dd);waterShape.quadraticCurveTo(ww,-dd,ww,-dd+radius);waterShape.lineTo(ww,dd-radius);waterShape.quadraticCurveTo(ww,dd,ww-radius,dd);waterShape.lineTo(-ww+radius,dd);waterShape.quadraticCurveTo(-ww,dd,-ww,dd-radius);waterShape.lineTo(-ww,-dd+radius);waterShape.quadraticCurveTo(-ww,-dd,-ww+radius,-dd);
    const water = mesh(new T.ShapeGeometry(waterShape,16), waterMat);
    water.rotation.x = -Math.PI / 2;
    water.position.y = 0.3;
    water.userData.keep = true;
    water.userData.waterPair={high:waterMat,simple:simpleWater};
    water.castShadow = false;
    water.visible = false;
    r.holder.add(water);
    r.water = water;
    const meniscus=tankTemplate(this.library.getObjectByName('tank_meniscus'),w,d);meniscus.userData.keep=true;meniscus.traverse(o=>{if(o.isMesh){o.userData.keep=true;o.castShadow=false;o.material=this.material({color:'#759d9e',metalness:.25,roughness:.12,transparent:true,opacity:.7})}});r.holder.add(meniscus);r.meniscus=meniscus;
    const level = mesh(new T.CylinderGeometry(0.088, 0.088, 1, 12), new T.MeshBasicMaterial({color:medium==='water'?'#6faab1':'#b19561'}));this.owned.add(level.material);
    level.position.set(w / 2 - 0.25, 0.5, d / 2 + 0.19);
    level.userData.keep = true;
    level.visible = false;
    r.holder.add(level);
    r.levelGlass = level;
    r.medium = medium;
    if (w > 2.5 && d > 2.5) {
      const rail = this.material({ color: "#657674", metalness: 0.78, roughness: 0.34 });
      r.holder.add(box(w + 0.18, 0.055, 0.42, rail, [0, 2.60, -d / 2 - 0.12]));
      for (let x = -w / 2; x <= w / 2 + 0.01; x += Math.max(0.5, w / 4)) {
        r.holder.add(cylinderBetweenSafe(new T.Vector3(x, 2.62, -d / 2 - 0.3), new T.Vector3(x, 3.18, -d / 2 - 0.3), 0.025, rail));
      }
      for (const y of [2.93,3.18]) r.holder.add(cylinderBetweenSafe(new T.Vector3(-w / 2, y, -d / 2 - 0.3), new T.Vector3(w / 2, y, -d / 2 - 0.3), 0.025, rail));
    }
    const seam=this.material({color:'#41545c',metalness:.9,roughness:.38});
    for(const side of [-1,1])for(let x=-w/2+1;x<w/2-.7;x+=1.2){r.holder.add(box(.012,2.16,.012,seam,[x,1.4,side*(d/2+.009)]));for(const y of [.94,1.76])r.holder.add(box(.07,.13,.08,seam,[x,y-.04,side*(d/2+.02)]))}
    for(const side of [-1,1])for(let z=-d/2+1;z<d/2-.7;z+=1.2)r.holder.add(box(.012,2.16,.012,seam,[side*(w/2+.009),1.4,z]));
    r.height = 3.2;
  }
  instance() {
    const bins = /* @__PURE__ */ new Map();
    this.group.updateMatrixWorld(true);
    for (const r of this.records.values()) {
      r.holder.traverse((o) => {
        if (!o.isMesh || o.userData.keep || !o.geometry || !o.material) return;
        let mover = null;
        for (let p = o.parent; p && p !== r.holder; p = p.parent) if (["stem", "handwheel", "indicator", "beacon", "shaft"].includes(p.name)) {
          mover = p;
          break;
        }
        const lamp = o.name === "status_ring", key = o.geometry.uuid + "|" + (lamp ? "lamp" : o.material.uuid);
        if (!bins.has(key)) bins.set(key, { geo: o.geometry, mat: lamp ? this.lampMaterial(false) : o.material, slots: [], lamp });
        const entry = { object: o, record: r, mover, lamp, base: mover ? { position: mover.position.clone(), rotation: mover.rotation.clone() } : null };
        bins.get(key).slots.push(entry);
        if (mover) r.moving.push(entry);
      });
    }
    for (const b of bins.values()) {
      const im = new T.InstancedMesh(b.geo, b.mat, b.slots.length);
      im.instanceMatrix.setUsage(T.DynamicDrawUsage);
      im.castShadow = !b.lamp&&!b.slots[0].mover;
      im.receiveShadow = true;
      im.userData.library = true;
      im.userData.records = b.slots.map((s) => s.record);
      im.frustumCulled = false;
      b.mesh = im;
      if(!b.lamp){im.geometry=im.geometry.clone();im.userData.library=false;b.faultLight=new T.InstancedBufferAttribute(new Float32Array(b.slots.length*4),4);im.geometry.setAttribute('faultLight',b.faultLight)}
      if(b.lamp){
        const data=new T.InstancedBufferAttribute(new Float32Array(b.slots.length*3),3);
        // Geometry is shared by the dark glass band and its depth-tested glow.
        im.geometry=im.geometry.clone();im.userData.library=false;im.geometry.setAttribute('lampState',data);b.lampState=data;
      }
      this.group.add(im);
      b.slots.forEach((s, i) => {
        s.index = i;
        s.batch = b;
        im.setMatrixAt(i, s.object.matrixWorld);
        if (b.lamp) im.setColorAt(i, new T.Color("#1d2928"));
        s.object.visible = false;
      });
      this.batches.push(b);
      if(b.lamp){
        const glow=new T.InstancedMesh(im.geometry,this.lampMaterial(true),b.slots.length);glow.instanceMatrix=im.instanceMatrix;glow.instanceColor=im.instanceColor;glow.castShadow=false;glow.frustumCulled=false;glow.userData.library=true;this.group.add(glow);b.glow=glow;
      }
    }
  }
  lampMaterial(glow){
    const m=new T.MeshBasicMaterial({color:0xffffff,toneMapped:false,transparent:glow,opacity:glow?.22:1,depthWrite:!glow,blending:glow?T.AdditiveBlending:T.NormalBlending});this.owned.add(m);
    m.onBeforeCompile=shader=>{
      shader.uniforms.lampTime=this.lampTime;
      shader.vertexShader='attribute vec3 lampState; varying vec3 vLampState; varying float vLampAngle;\n'+shader.vertexShader;
      shader.vertexShader=shader.vertexShader.replace('#include <begin_vertex>',`#include <begin_vertex>\nvLampState=lampState;vLampAngle=atan(position.z,position.x);${glow?'transformed+=normal*.045;':''}`);
      shader.fragmentShader='uniform float lampTime; varying vec3 vLampState; varying float vLampAngle;\n'+shader.fragmentShader;
      shader.fragmentShader=shader.fragmentShader.replace('#include <color_fragment>',`#include <color_fragment>
float runner=fract(vLampAngle/6.283185-lampTime*.65*vLampState.x);
float intensity=abs(vLampState.x)>.1?mix(.28,1.75,smoothstep(.45,.85,runner)):1.15;
if(vLampState.y>.5)intensity*=.65+.35*(.5+.5*sin(lampTime*3.));
diffuseColor.rgb*=vLampState.z>.5?intensity:1.;
${glow?'diffuseColor.a*=vLampState.z*intensity;':''}`);
    };
    m.customProgramCacheKey=()=>glow?'lamp-halo-v2':'lamp-band-v2';return m;
  }
  applyLive(live, time) {
    for (const r of this.records.values()) {
      r.live = live?.[r.node.id] ?? (r.node.kind === "tank" ? live?.[r.node.props.sensorId] : null) ?? null;
      const pos = r.live?.position;
      r.from = r.position ?? (pos == null ? 0 : clamp(pos));
      r.target = pos == null ? r.from : clamp(pos);
      r.transition = time;
      if (r.lcd) {
        const text = r.live?.valueText ?? "\u2014";
        if (text !== r.lcd.value) {
          const ctx = r.lcd.canvas.getContext("2d");
          ctx.fillStyle = "#182b2a";
          ctx.fillRect(0, 0, 256, 128);
          ctx.fillStyle = "#c5dbcc";
          ctx.textAlign = "center";
          ctx.textBaseline = "middle";
          ctx.font = "500 66px Archivo";
          ctx.fillText(text, 128, 66, 246);
          r.lcd.tex.needsUpdate = true;
          r.lcd.value = text;
        }
      }
    }
    for (const b of this.batches) if (!b.lamp) {
      for (const e of b.slots) {
        const base = b.mat.color || new T.Color(1, 1, 1), c = new T.Color(1, 1, 1);
        if (e.record.live?.online === false) {
          const gray = base.r * 0.2126 + base.g * 0.7152 + base.b * 0.0722;
          c.setRGB((base.r * 0.6 + gray * 0.4) / Math.max(1e-3, base.r), (base.g * 0.6 + gray * 0.4) / Math.max(1e-3, base.g), (base.b * 0.6 + gray * 0.4) / Math.max(1e-3, base.b));
        }
        b.mesh.setColorAt(e.index, c);
      }
      b.mesh.instanceColor.needsUpdate = true;
    }
  }
  update(t, dt, flows, reduced) {
    let animated = false, shadowMoved = false;
    this.lampTime.value=reduced?0:t/1000;
    const flowing=Object.values(flows||{}).some(v=>v>0);
    for (const r of this.records.values()) {
      const l = r.live, s = state(r.node, l), moving = !!l?.motion && l.motion !== "none", lerp = Math.min(1, (t - r.transition) / 100);
      r.faultIntensity=s==='fault'?(reduced?1:.65+.35*(.5+.5*Math.sin(t*.003))):0;
      const p = r.from + (r.target - r.from) * lerp;
      const old = r.position;
      r.position = p;
      if (lerp < 1 && Math.abs(r.target - r.from) > 1e-5) animated = true;
      const spin = !reduced && (r.node.kind === "pump" && l?.running && l?.speed > 0 || moving);
      if (spin) {
        r.angle += dt * (r.node.kind === "pump" ? (l.speed || 0) * 20 : 3);
        animated = true;
      }
      const used = /* @__PURE__ */ new Set();
      for (const e of r.moving) {
        const m = e.mover;
        if (used.has(m)) continue;
        used.add(m);
        m.position.copy(e.base.position);
        m.rotation.copy(e.base.rotation);
        if (m.name === "stem") m.position.y += p * 0.35;
        if (m.name === "indicator") m.rotation.z = -p * Math.PI / 2;
        if (m.name === "beacon") m.rotation.y = -p * Math.PI / 2;
        if (m.name === "handwheel") m.rotation.x += r.angle;
        if (m.name === "shaft") m.rotation.y += r.angle;
      }
      if (r.water) {
        const sensor = this.records.get(r.node.props.sensorId)?.live;
        const known = Number.isFinite(sensor?.value) && sensor?.online !== false;
        r.water.visible = known && r.medium === "water";
        r.levelGlass.visible = known;
        if (known) {
          const level = clamp(sensor.value);
          r.water.position.y = 0.26 + level * 2.12;
          r.meniscus.position.y=r.water.position.y;r.meniscus.visible=r.water.visible;
          r.waterDepth.value=level*2.12;r.waterTime.value=reduced?0:t/1000;
          if(flowing&&!reduced&&r.water.visible)animated=true;
          r.levelGlass.scale.y = Math.max(3e-3, level * 2.04);
          r.levelGlass.position.y = 0.37 + level * 1.02;
        }
        else r.meniscus.visible=false;
      }
      if (moving && old !== p) shadowMoved = true;
      for (const b of this.batches) if (b.lamp) {
        for (const e of b.slots) if (e.record === r) {
          const active=!!l&&s!=='offline',c = new T.Color(active ? COLORS[s] : "#102125");
          if (s === "fault" && !reduced) {
            c.multiplyScalar(0.65 + 0.35 * (0.5 + 0.5 * Math.sin(t * 3e-3)));
            animated = true;
          }
          b.mesh.setColorAt(e.index, c);
          b.mesh.instanceColor.needsUpdate = true;
          b.lampState.setXYZ(e.index,moving&&!reduced?(l.motion==='closing'?-1:1):0,s==='fault'?1:0,active?1:0);b.lampState.needsUpdate=true;
        }
      }
      r.holder.updateMatrixWorld(true);
      for (const e of r.moving) {
        e.batch.mesh.setMatrixAt(e.index, e.object.matrixWorld);
        e.batch.mesh.instanceMatrix.needsUpdate = true;
      }
    }
    for(const b of this.batches)if(b.faultLight){for(const e of b.slots){const r=e.record;b.faultLight.setXYZW(e.index,r.node.x/40,r.height-.35,r.node.y/40,r.faultIntensity)}b.faultLight.needsUpdate=true}
    for (const f of this.flow) {
      const amount = clamp(flows?.[f.id] ?? 0);
      f.mesh.visible = true;
      f.halo.visible=amount>0;
      f.material.uniforms.amount.value = amount;
      f.material.uniforms.time.value = reduced ? 0 : t / 1e3;
      if (amount > 0 && !reduced) animated = true;
    }
    if (this.outline) {
      for (const o of this.outline.children) if (o.userData.source) o.matrix.copy(o.userData.source.matrixWorld);
    }
    return { animated, shadowMoved };
  }
  select(ids) {
    this.selected=new Set(Array.isArray(ids)?ids:ids?[ids]:[]);
    for(const ring of this.selection.children){ring.geometry.dispose();ring.material.dispose()}
    this.selection.clear();
    for(const id of this.selected){const r=this.records.get(id);if(!r)continue;const n=r.node,ring=mesh(new T.RingGeometry(1.17,1.19,64),new T.MeshBasicMaterial({color:'#D3BC86',transparent:true,opacity:.85,side:T.DoubleSide,depthWrite:false}));ring.rotation.x=-Math.PI/2;ring.position.set(n.x/40,.03,n.y/40);ring.scale.set(n.kind==='tank'?Math.max(1,(n.w||160)/80):1,n.kind==='tank'?Math.max(1,(n.h||160)/80):1,1);ring.castShadow=false;ring.userData.transientMaterial=true;this.selection.add(ring)}
    this.highlight(null);
  }
  highlight(id, selected = false) {
    if (!this.outline) return;
    this.outline.clear();
    const ids=new Set(this.selected||[]);if(id)ids.add(id);
    let mat = this.outlineMaterial;
    if (!mat) {
      mat = new T.MeshBasicMaterial({ color: "#D3BC86", side: T.BackSide });
      this.outlineMaterial = mat;
      this.owned.add(mat);
      mat.onBeforeCompile = (shader) => {
        shader.vertexShader = shader.vertexShader.replace("#include <begin_vertex>", "#include <begin_vertex>\ntransformed += normal * 0.006;");
      };
    }
    mat.color.set(ids.size&&this.selected?.size ? "#D3BC86" : "#b8c7c5");
    for(const recordId of ids){const r=this.records.get(recordId);if(!r)continue;r.holder.updateMatrixWorld(true);
    r.holder.traverse((o) => {
      if (!o.isMesh || o.userData.keep) return;
      const outline = new T.Mesh(o.geometry, mat);
      outline.matrixAutoUpdate = false;
      outline.matrix.copy(o.matrixWorld);
      outline.userData.library = true;
      outline.userData.source = o;
      this.outline.add(outline);
    });
    }
  }
}
function tankTemplate(template,w,d){
  const clone=template.clone(true),r=Math.min(.65,w*.12,d*.12);
  const stretch=(v,size)=>Math.sign(v)*(Math.abs(v)>.4?size/2-r+(Math.abs(v)-.4)*r/.1:Math.abs(v)/.4*(size/2-r));
  clone.traverse(o=>{if(!o.isMesh)return;o.updateMatrix();o.geometry=o.geometry.clone().applyMatrix4(o.matrix);o.position.set(0,0,0);o.rotation.set(0,0,0);o.scale.set(1,1,1);const p=o.geometry.attributes.position;for(let i=0;i<p.count;i++)p.setXYZ(i,stretch(p.getX(i),w),p.getY(i),stretch(p.getZ(i),d));o.geometry.computeVertexNormals();o.geometry.computeBoundingBox();o.userData.library=false});
  return clone;
}
function cylinderBetweenSafe(a, b, r, m) {
  const delta = b.clone().sub(a);
  const o = mesh(new T.CylinderGeometry(r, r, Math.max(1e-3, delta.length()), 12), m);
  o.position.copy(a).add(b).multiplyScalar(0.5);
  o.quaternion.setFromUnitVectors(new T.Vector3(0, 1, 0), delta.normalize());
  return o;
}
export {
  PlantWorld
};
