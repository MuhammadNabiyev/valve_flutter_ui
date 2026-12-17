import * as T from "three";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import { PlantWorld } from "./world.js";
import { Labels } from "./labels.js";
import { CameraRig } from "./camera.js";
import { clamp } from "./state.js";
const VERSION = "1.0.0", host = document.querySelector("#plant");
const pending = [], devices = {}, flows = {};
const timings = {};
let warmPrograms=new Set();
let world, renderer, rig, paused = false, raf = 0, timer=0, refineTimer=0, last = 0, lastRendered=0, ready = false, booted = false, dirty = true, frames = 0, statsStart = performance.now(), frameTimes = [], quality = "high", mode = "auto", reduced = false, textScale = 1, selected = null, selectedIds=new Set(), hover = null, loading = true, contextLost = false, firstFrameAt = null, compilePromise, gpu='';
const emit = (obj) => {
  window.chrome?.webview?.postMessage(obj);
  window.plant3d.onmessage?.(obj);
};
window.plant3d = { send, onmessage: null, version: VERSION, debug: { timings, get frames() {
  return frames;
}, get frameTimes() {
  return [...frameTimes];
}, get quality() {
  return quality;
}, get renderDpr(){return renderer?.getPixelRatio();
},get selection(){return [...selectedIds];
},get labelCoverage(){return world?.labels.coverage||0;
},get selectionRings(){return world?.selection.children.length||0;
},get projectedPlant(){if(!rig?.points)return null;const points=rig.points.map(p=>p.clone().project(rig.camera));return {left:Math.min(...points.map(p=>(p.x*.5+.5)*innerWidth)),right:Math.max(...points.map(p=>(p.x*.5+.5)*innerWidth)),top:Math.min(...points.map(p=>(.5-p.y*.5)*innerHeight)),bottom:Math.max(...points.map(p=>(.5-p.y*.5)*innerHeight))};
}, get records() {
  return world ? [...world.records.keys()] : [];
}, get firstFrameMs() {
  return firstFrameAt;
}, get drawCalls() {
  return renderer?.info.render.calls;
}, get triangles() {
  return renderer?.info.render.triangles;
}, get camera() {
  return rig ? { position: rig.camera.position.toArray(), target: rig.controls.target.toArray() } : null;
}, get statuses() {
  return world ? [...world.records.values()].map((r) => ({ id: r.node.id, position: r.position, live: r.live, water: r.water?.visible, waterY: r.water?.position.y })) : [];
} } };
window.chrome?.webview?.addEventListener("message", (e) => send(e.data));
function wake() {
  dirty = true;
  if(timer){clearTimeout(timer);timer=0}
  if (!raf && !paused && !contextLost) raf = requestAnimationFrame(frame);
}
function schedule(delay=0){
  if(raf||timer||paused||contextLost)return;
  if(delay>0)timer=setTimeout(()=>{timer=0;if(!paused&&!contextLost)raf=requestAnimationFrame(frame)},delay);
  else raf=requestAnimationFrame(frame);
}
// Resolution while the camera moves. A machine that cannot keep up gets one step less, for the rest of the session.
let orbitDpr=1,slowFrames=0;
function autoScale(orbit){
  if(mode!=='auto'||!renderer)return;
  quality=orbit?'medium':'high';
  const dpr=orbit?Math.min(devicePixelRatio||1,orbitDpr):devicePixelRatio||1;
  if(renderer.getPixelRatio()!==dpr){renderer.setPixelRatio(dpr);renderer.setSize(innerWidth,innerHeight);wake()}
}
function qualitySet(q) {
  quality = ["high", "medium", "low"].includes(q) ? q : "high";
  if (!renderer) return;
  const dpr = mode==='auto'?(devicePixelRatio||1):Math.min(devicePixelRatio || 1, quality === "high" ? 2 : 1);
  renderer.setPixelRatio(dpr);
  renderer.setSize(innerWidth, innerHeight);
  renderer.shadowMap.enabled = true;
  if(world) applyQuality();
  if (keyLight) {
    const size=mode==='auto'?1024:quality==='high'?2048:1024;keyLight.shadow.mapSize.set(size,size);
    keyLight.shadow.map?.dispose();
    keyLight.shadow.map = null;
    renderer.shadowMap.needsUpdate = true;
  }
  wake();
}
function applyQuality(){
  world.group.traverse(o=>{
    if(!o.isMesh)return;o.receiveShadow=mode!=='auto'||o.name==='slab';
    if(o.userData.waterPair)o.material=mode==='high'?o.userData.waterPair.high:o.userData.waterPair.simple;
  });
}
function send(message) {
  if (!message || typeof message !== "object") return;
  if (!booted) {
    pending.push(message);
    return;
  }
  try {
    const m = message;
    switch (m.type) {
      case "init":
        if(m.textScale!=null)textScale = clamp(Number(m.textScale) || 1, 0.6, 2);
        document.documentElement.style.setProperty("--text-scale", textScale);
        if(m.reducedMotion!=null)reduced = !!m.reducedMotion;
        rig.reduced = reduced;
        if(m.quality)mode = m.quality;
        qualitySet(mode === 'auto'?'high':mode);
        break;
      case "design": {
        const old = world.bounds.clone(), had = world.records.size > 0;
        const buildStart=performance.now();world.build(m);timings.designBuildMs=performance.now()-buildStart;
        applyQuality();
        world.applyLive(devices, performance.now());
        world.select([...selectedIds]);
        rig.setBounds(world.bounds,[...world.records.values()],world.design.boundary||[]);
        setupShadow();
        const moved = old.getCenter(new T.Vector3()).distanceTo(world.bounds.getCenter(new T.Vector3())), changed = old.getSize(new T.Vector3()).distanceTo(world.bounds.getSize(new T.Vector3()));
        if (!had || moved > 0.4 || changed > 0.6) rig.fit(false);
        renderer.shadowMap.needsUpdate = true;
        break;
      }
      case "live": {
        if (m.live === null || m.devices === null) {
          for (const k of Object.keys(devices)) delete devices[k];
          for (const k of Object.keys(flows)) delete flows[k];
        } else {
          for (const [id, l] of Object.entries(m.devices || {})) {
            if (l === null) delete devices[id];
            else devices[id] = { ...devices[id], ...l };
          }
          ;
          for (const [id, v] of Object.entries(m.flows || {})) flows[id] = clamp(v);
        }
        world.applyLive(devices, performance.now());
        break;
      }
      case "select":
        select(m.id, false, m.ids);
        if(m.focus&&selectedIds.size){const records=[...selectedIds].map(id=>world.records.get(id));if(records.length===1)rig.focus(records[0],[...world.records.values()]);else {const bounds=new T.Box3();for(const r of records)bounds.union(r.bounds);rig.focus({bounds,node:{},height:bounds.max.y},[...world.records.values()].filter(r=>!selectedIds.has(r.node.id)))}}
        break;
      case "view":
        rig.fit(true, ["iso", "top", "front"].includes(m.preset) ? m.preset : "iso");
        break;
      case "zoom":
        rig.zoom(Number(m.by));
        break;
      case "fit":
        rig.fit(true);
        break;
      case "insets":
        rig.insets = { left: Math.max(0, Number(m.left) || 0), right: Math.max(0, Number(m.right) || 0), top: Math.max(0, Number(m.top) || 0), bottom: Math.max(0, Number(m.bottom) || 0) };
        rig.offset();
        if (!rig.custom) rig.fit(false);
        break;
      case "pause":
        paused = !!m.on;
        if (paused && raf) {
          cancelAnimationFrame(raf);
          raf = 0;
        }
        if(paused&&timer){clearTimeout(timer);timer=0}
        break;
    }
    wake();
  } catch (e) {
    emit({ type: "error", message: String(e.message || e) });
  }
}
let scene, keyLight;
function setupShadow() {
  if (!keyLight || world.bounds.isEmpty()) return;
  const center = world.bounds.getCenter(new T.Vector3()), s = world.bounds.getSize(new T.Vector3()), extent = Math.max(s.x, s.z) * 0.69;
  keyLight.position.copy(center).add(new T.Vector3(-extent * 0.12, extent * 1.9, extent * 0.20));
  keyLight.target.position.copy(center);
  scene.add(keyLight.target);
  const c = keyLight.shadow.camera;
  c.left = c.bottom = -extent;
  c.right = c.top = extent;
  c.near = 0.1;
  c.far = extent * 5 + 20;
  c.updateProjectionMatrix();
  keyLight.shadow.normalBias = 0.035;
  keyLight.shadow.bias = -15e-5;
}
function select(id, out = true, ids) {
  selectedIds=new Set((Array.isArray(ids)?ids:id!=null?[id]:[]).map(String).filter(key=>world.records.has(key)));
  selected=selectedIds.has(String(id))?String(id):selectedIds.values().next().value||null;
  world.select([...selectedIds]);
  if (out) emit({ type: "select", id: selected, ids:[...selectedIds] });
  wake();
}
function pick(e) {
  const rect = renderer.domElement.getBoundingClientRect(), mouse = new T.Vector2((e.clientX - rect.left) / rect.width * 2 - 1, -(e.clientY - rect.top) / rect.height * 2 + 1);
  const ray = new T.Raycaster();
  ray.setFromCamera(mouse, rig.camera);
  for (const hit of ray.intersectObjects(world.group.children, true)) {
    if (hit.object.userData.records) return hit.object.userData.records[hit.instanceId]?.node.id;
    let o = hit.object;
    while (o) {
      for (const r of world.records.values()) if (r.holder === o) return r.node.id;
      o = o.parent;
    }
  }
  return null;
}
async function boot() {
  const start = performance.now();
  renderer = new T.WebGLRenderer({ antialias: true, alpha: true, powerPreference: "high-performance",preserveDrawingBuffer:new URLSearchParams(location.search).has('stills') });
  const context=renderer.getContext(),gpuExtension=context.getExtension('WEBGL_debug_renderer_info');gpu=gpuExtension?context.getParameter(gpuExtension.UNMASKED_RENDERER_WEBGL):context.getParameter(context.RENDERER);
  renderer.setClearColor("#0E1213");
  renderer.outputColorSpace = T.SRGBColorSpace;
  renderer.toneMapping = T.ACESFilmicToneMapping;
  renderer.toneMappingExposure = .92;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = T.PCFShadowMap;
  renderer.shadowMap.autoUpdate = false;
  host.append(renderer.domElement);
  scene = new T.Scene();
  scene.background = new T.Color("#0E1213");
  scene.fog = new T.FogExp2("#0E1213", .002);
  scene.add(new T.HemisphereLight("#c6d7e3", "#26323d", 1.1));
  keyLight = new T.DirectionalLight("#fff0de", 2.6);
  keyLight.castShadow = true;
  keyLight.shadow.mapSize.set(2048, 2048);
  keyLight.shadow.radius = 3;
  scene.add(keyLight);
  const fill = new T.DirectionalLight("#bad7ea", 1.25);
  fill.position.set(20, 15, -25);
  scene.add(fill);
  const rim = new T.DirectionalLight("#e4edf2", 1.1);
  rim.position.set(-10, 10, -12);
  scene.add(rim);
  rig = new CameraRig(renderer.domElement, wake, emit);
  rig.controls.addEventListener('start',()=>{clearTimeout(refineTimer);autoScale(true)});
  rig.controls.addEventListener('end',()=>{clearTimeout(refineTimer);refineTimer=setTimeout(()=>{autoScale(false);wake()},20)});
  rig.resize(innerWidth, innerHeight);
  timings.renderer=performance.now()-start;
  const loader = new T.TextureLoader(), textures = {};
  const loadTex = async (k, file, color = false) => {
    const t = await loader.loadAsync("./" + file);
    t.wrapS = t.wrapT = T.RepeatWrapping;
    t.anisotropy = Math.min(8, renderer.capabilities.getMaxAnisotropy());
    if (color) t.colorSpace = T.SRGBColorSpace;
    textures[k] = t;
    renderer.initTexture(t);
  };
  const [gltf, environment] = await Promise.all([
    new GLTFLoader().loadAsync("./models.glb"),
    fetch('./environment.bin').then(r=>{if(!r.ok)throw Error('HDR environment unavailable');return r.arrayBuffer()}),
    loadTex("diff", "concrete_floor_worn_001_diff_1k.jpg", true),
    loadTex("normal", "concrete_floor_worn_001_nor_gl_1k.jpg"),
    loadTex("rough", "concrete_floor_worn_001_rough_1k.jpg"),
    loadTex("ao", "concrete_floor_worn_001_ao_1k.jpg"),
    document.fonts.load("600 12px Archivo")
  ]);
  const header=new DataView(environment);if(header.getUint32(0,false)!==0x5033454e)throw Error('Invalid HDR environment');
  const size=header.getUint32(4,true),levels=header.getUint32(8,true),faces=Array.from({length:6},()=>({width:size,height:size,mipmaps:[]}));let offset=16;
  for(let level=0;level<levels;level++)for(let face=0;face<6;face++){const dim=size>>level,count=dim*dim*4;faces[face].mipmaps.push({width:dim,height:dim,data:new Uint16Array(environment,offset,count)});offset+=count*2}
  // CompressedCubeTexture also supports RGBA half-float mip chains. Unlike
  // CubeTexture its mip array includes level zero, as the PMREM shader expects.
  const env=new T.CompressedCubeTexture(faces,T.RGBAFormat,T.HalfFloatType);
  env.mapping=T.CubeReflectionMapping;env.colorSpace=T.LinearSRGBColorSpace;env.isPMREMTexture=true;env.magFilter=T.LinearFilter;env.minFilter=T.LinearMipmapLinearFilter;env.generateMipmaps=false;env.needsUpdate=true;
  renderer.initTexture(env);
  timings.assetsAndEnvironment=performance.now()-start;
  scene.environment = env;
  scene.environmentIntensity = .68;
  const tuned = /* @__PURE__ */ new Set();
  gltf.scene.traverse((o) => {
    o.name = o.name.replace(/\.?\d{3}$/, "");
    if (o.isMesh) {
      o.userData.library = true;
      o.castShadow = true;
      o.receiveShadow = true;
      if (o.material && !tuned.has(o.material)) {
        const m = o.material;
        tuned.add(m);
        m.envMapIntensity = 0.82;
        if (m.name === "cast") m.roughness = 0.37;
        if (m.name === "machined") m.roughness = 0.30;
        m.onBeforeCompile = (shader) => {
          shader.vertexShader = "varying vec3 vGrain; varying vec3 vTint; varying vec3 vFaultVec;varying float vFaultIntensity;\n#ifdef USE_INSTANCING\nattribute vec4 faultLight;\n#endif\n" + shader.vertexShader;
          shader.vertexShader = shader.vertexShader.replace("#include <begin_vertex>", "#include <begin_vertex>\nvGrain=position;\n#ifdef USE_INSTANCING_COLOR\nvTint=instanceColor;\n#else\nvTint=vec3(1.);\n#endif");
          shader.vertexShader=shader.vertexShader.replace('#include <project_vertex>','#include <project_vertex>\nvFaultVec=vec3(0.);vFaultIntensity=0.;\n#ifdef USE_INSTANCING\nvFaultVec=(viewMatrix*vec4(faultLight.xyz,1.)).xyz-mvPosition.xyz;vFaultIntensity=faultLight.w;\n#endif');
          shader.fragmentShader = "varying vec3 vGrain; varying vec3 vTint;varying vec3 vFaultVec;varying float vFaultIntensity;\n" + shader.fragmentShader;
          shader.fragmentShader=shader.fragmentShader.replace('#include <opaque_fragment>','if(vFaultIntensity>.01){float falloff=max(0.,dot(normal,normalize(vFaultVec)))/(1.+dot(vFaultVec,vFaultVec)*2.);outgoingLight+=vec3(.65,.025,.016)*falloff*vFaultIntensity;}\n#include <opaque_fragment>');
          shader.fragmentShader = shader.fragmentShader.replace("#include <roughnessmap_fragment>", `#include <roughnessmap_fragment>\nfloat grainFrequency=${m.name==='machined'?'vGrain.x*420.':'vGrain.y*380.'}; float grain=sin(grainFrequency)*max(0.,1.-fwidth(grainFrequency));roughnessFactor=clamp(roughnessFactor + ${m.name==='machined'?'.055':'.018'}*grain,.18,.8);`);
          // Vertex colours carry baked AO, not pigment. Apply it to indirect
          // light so a weld cannot turn machined stainless into black paint.
          shader.fragmentShader=shader.fragmentShader.replace('#include <color_fragment>','diffuseColor.rgb*=vTint;');
          shader.fragmentShader=shader.fragmentShader.replace('#include <aomap_fragment>',`#include <aomap_fragment>
#if defined(USE_COLOR) || defined(USE_COLOR_ALPHA)
float bakedAO=mix(.28,1.,clamp(vColor.r/max(.001,vTint.r),0.,1.));
reflectedLight.indirectDiffuse*=bakedAO;
reflectedLight.indirectSpecular*=bakedAO;
#endif`);
        };
      }
    }
  });
  world = new PlantWorld(scene, gltf.scene, textures, new Labels());
  booted = true;
  qualitySet("high");
  world.build({ nodes: [], edges: [] });
  rig.setBounds(world.bounds);
  rig.fit(false);
  setupShadow();
  renderer.domElement.addEventListener("webglcontextlost", (e) => {
    e.preventDefault();
    contextLost = true;
    ready = false;
    if (raf) cancelAnimationFrame(raf);
    raf = 0;
    if(timer){clearTimeout(timer);timer=0}
    emit({ type: "lost" });
  });
  renderer.domElement.addEventListener("webglcontextrestored", () => {
    contextLost = false;
    const design=world.design;world.build(design);applyQuality();world.applyLive(devices,performance.now());world.select([...selectedIds]);
    rig.setBounds(world.bounds,[...world.records.values()],world.design.boundary||[]);setupShadow();
    renderer.shadowMap.needsUpdate = true;
    wake();
  });
  let down = null;
  renderer.domElement.addEventListener("pointerdown", (e) => {
    down = { x: e.clientX, y: e.clientY, time: performance.now(), button: e.button };
  });
  renderer.domElement.addEventListener("pointerup", (e) => {
    if (down && down.button === 0 && Math.hypot(e.clientX - down.x, e.clientY - down.y) < 5 && performance.now() - down.time < 500) select(pick(e));
    down = null;
  });
  renderer.domElement.addEventListener('click',e=>{if(performance.now()-(rig.lastPointerDown||-Infinity)>100&&!rig.legacyDragged&&e.button===0)select(pick(e))});
  renderer.domElement.addEventListener("dblclick", (e) => {
    const id = pick(e);
    if (id) emit({ type: "open", id });
  });
  renderer.domElement.addEventListener("pointermove", (e) => {
    if (e.buttons) return;
    const id = pick(e);
    if (id !== hover) {
      hover = id;
      renderer.domElement.style.cursor = id ? "pointer" : "grab";
      world.highlight(id);
      emit({ type: "hover", id });
      wake();
    }
  });
  window.addEventListener("resize", () => {
    renderer.setSize(innerWidth, innerHeight);
    rig.resize(innerWidth, innerHeight);
    if (!rig.custom) rig.fit(false);
    wake();
  });
  for (const m of pending.splice(0)) send(m);
  world.update(performance.now(),0,flows,reduced);
  timings.sceneBuilt=performance.now()-start;
  // Directional shadow programs are separate from surface programs. Warm
  // both in parallel so the first visible render does not compile them.
  const depthScene=new T.Scene(),depthGeo=new T.BoxGeometry(),depthMat=new T.MeshDepthMaterial({depthPacking:T.BasicDepthPacking,side:T.BackSide});
  const depthMesh=new T.Mesh(depthGeo,depthMat),depthInstances=new T.InstancedMesh(depthGeo,depthMat,1);depthInstances.setMatrixAt(0,new T.Matrix4());depthInstances.setColorAt(0,new T.Color(1,1,1));depthScene.add(depthMesh,depthInstances);
  const visibleScene=new T.Group();scene.traverseVisible(o=>{if(o.isMesh){const copy=o.isInstancedMesh?new T.InstancedMesh(o.geometry,o.material,o.count):new T.Mesh(o.geometry,o.material);if(o.isInstancedMesh){copy.instanceMatrix=o.instanceMatrix;copy.instanceColor=o.instanceColor}copy.receiveShadow=o.receiveShadow;visibleScene.add(copy)}});
  const surfaceCompile=renderer.compileAsync(visibleScene,rig.camera,scene);
  const depthTarget=new T.WebGLRenderTarget(1,1);renderer.setRenderTarget(depthTarget);
  const shadowWarmScene=new T.Scene();scene.traverseVisible(o=>{if(o.isLight)shadowWarmScene.add(o.clone())});
  const shadowCompile=renderer.shadowMap.enabled?renderer.compileAsync(depthScene,rig.camera,shadowWarmScene):Promise.resolve();renderer.setRenderTarget(null);
  compilePromise=Promise.all([surfaceCompile,shadowCompile]);
  await compilePromise;
  warmPrograms=new Set(renderer.info.programs.map(p=>p.id));
  depthGeo.dispose();depthMat.dispose();depthTarget.dispose();
  timings.compiled=performance.now()-start;
  loading = false;
  firstFrameAt = performance.now() - start;
  if(new URLSearchParams(location.search).has('stills')){
    const {installCapture}=await import('./capture.js');
    installCapture(()=>({scene,world,renderer,rig,keyLight,devices,flows,send}));
  }
  wake();
  if (new URLSearchParams(location.search).has("demo")) {
    const [design, live] = await Promise.all([fetch("../fixtures/demo.json").then((r) => r.json()), fetch("../fixtures/live_running.json").then((r) => r.json())]);
    send({ type: "design", ...design });
    send({ type: "live", ...live });
  }
}
function frame(now) {
  raf = 0;
  if (paused || contextLost || !world || loading) return;
  const start = performance.now(), interval = lastRendered ? now - lastRendered : 0, dt = Math.min(0.1, last?(now-last)/1e3:0);
  last = now;
  dirty = false;
  if(mode==='auto'&&rig.interacting&&interval>0&&interval<250&&orbitDpr>.75){
    slowFrames=Math.max(0,slowFrames+(interval>26?1:-.5));
    if(slowFrames>8){orbitDpr=.75;autoScale(true)}
  }
  const cameraMoved = rig.update(now), motion = world.update(now, dt, flows, reduced);
  // Fluid/rotor animation remains sharp at native DPR, with a 30 Hz ceiling.
  // Camera input keeps the display cadence and has one temporary DPR step.
  if(mode==='auto'&&!cameraMoved&&!rig.interacting&&!rig.flight&&motion.animated&&lastRendered&&interval<32.8){schedule(32.8-interval);return}
  if(!frames)timings.firstUpdateMs=performance.now()-start;
  if (motion.shadowMoved) renderer.shadowMap.needsUpdate = true;
  world.labels.update(rig.camera, innerWidth, innerHeight, selectedIds, textScale, rig.insets);
  if(!frames)timings.firstLabelsMs=performance.now()-start;
  renderer.render(scene, rig.camera);
  if(!frames)timings.unwarmedProgramCount=renderer.info.programs.filter(p=>!warmPrograms.has(p.id)).length;
  if(!frames)timings.firstRenderMs=performance.now()-start;
  frames++;
  lastRendered=now;
  const renderMs = performance.now() - start;
  frameTimes.push({ time: now, completedAt:performance.now(),renderMs, intervalMs: interval,renderDpr:renderer.getPixelRatio() });
  if (frameTimes.length > 1200) frameTimes.shift();
  if (!ready && !loading) {
    ready = true;
    emit({ type: "ready", version: VERSION, gpu });
  }
  if (now - statsStart >= 1e3) {
    const recent = frameTimes.filter((x) => x.time >= now - 1e3);
    const fps = recent.length;
    emit({ type: "stats", fps, quality,renderDpr:renderer.getPixelRatio() });
    statsStart = now;
  }
  if(cameraMoved||dirty)schedule();
  else if(motion.animated)schedule();
}
boot().catch((e) => {
  console.error(e);
  emit({ type: "error", message: String(e.stack || e) });
});
