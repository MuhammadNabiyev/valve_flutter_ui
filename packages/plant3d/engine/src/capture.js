// Offline render studio. Loaded only for the explicit ?stills tooling route.
import * as T from 'three';
import {EffectComposer} from 'three/addons/postprocessing/EffectComposer.js';
import {RenderPass} from 'three/addons/postprocessing/RenderPass.js';
import {BokehPass} from 'three/addons/postprocessing/BokehPass.js';
import {OutputPass} from 'three/addons/postprocessing/OutputPass.js';

export function installCapture(current){
  let atlas,ctx,record,originals=[],shadow,composer,stubs;
  function restoreMaterials(){for(const [o,m]of originals)o.material=m;originals=[]}
  function fit(points,dir,fill=.92){
    const {rig}=current(),camera=rig.camera,center=new T.Box3().setFromPoints(points).getCenter(new T.Vector3()),right=new T.Vector3().crossVectors(new T.Vector3(0,1,0),dir).normalize(),up=new T.Vector3().crossVectors(dir,right),tan=Math.tan(T.MathUtils.degToRad(camera.fov/2));let distance=1;
    for(let iteration=0;iteration<5;iteration++){
      distance=1;for(const point of points){const p=point.clone().sub(center),depth=p.dot(dir);distance=Math.max(distance,depth+Math.abs(p.dot(right))/(tan*camera.aspect*fill),depth+Math.abs(p.dot(up))/(tan*fill))}
      let a=Infinity,b=-Infinity,c=Infinity,d=-Infinity;for(const point of points){const p=point.clone().sub(center),depth=distance-p.dot(dir),x=p.dot(right)/depth,y=p.dot(up)/depth;a=Math.min(a,x);b=Math.max(b,x);c=Math.min(c,y);d=Math.max(d,y)}
      if(iteration<4)center.addScaledVector(right,(a+b)*distance*.5).addScaledVector(up,(c+d)*distance*.5);
    }
    camera.position.copy(center).addScaledVector(dir,distance);camera.lookAt(center);camera.updateMatrixWorld();rig.controls.target.copy(center);
  }
  function corners(b){const out=[];for(const x of [b.min.x,b.max.x])for(const y of [b.min.y,b.max.y])for(const z of [b.min.z,b.max.z])out.push(new T.Vector3(x,y,z));return out}
  async function setup({id='device',width=336,height=318,cols=1,rows=1,pipe=false}){
    const {scene,world,renderer,rig,send}=current();send({type:'pause',on:true});restoreMaterials();
    composer?.dispose();composer=null;
    record=world.records.get(id);if(!record)throw Error('Capture device is missing');
    renderer.setPixelRatio(2);renderer.setSize(width,height,false);renderer.setClearColor(0x000000,0);renderer.toneMappingExposure=.98;
    scene.background=null;scene.fog=null;scene.environmentIntensity=.75;
    document.documentElement.style.background='transparent';document.body.style.background='transparent';document.querySelector('#labels').hidden=true;
    rig.camera.fov=30;rig.camera.aspect=width/height;rig.camera.clearViewOffset();rig.camera.updateProjectionMatrix();
    for(const o of world.group.children){
      if(o.name==='slab'||o.name==='hall'||o===world.selection||o===world.outline)o.visible=false;
      if(o.isMesh&&!o.isInstancedMesh&&!o.userData.keep&&o.name!=='capture-shadow')o.visible=false;
      if(o.isGroup&&o!==record.holder)o.visible=false;
    }
    if(pipe){stubs=new T.Group();for(const side of [-1,1]){const stub=world.library.getObjectByName('pipe_stub').clone(true);stub.position.set(record.node.x/40+side*1.325,0,record.node.y/40);stubs.add(stub)}world.group.add(stubs)}else stubs=null;
    shadow=new T.Mesh(new T.PlaneGeometry(30,30),new T.ShadowMaterial({color:0x000000,opacity:.33,depthWrite:false}));shadow.rotation.x=-Math.PI/2;shadow.position.set(record.node.x/40,.008,record.node.y/40);shadow.receiveShadow=true;shadow.name='capture-shadow';world.group.add(shadow);
    world.group.updateMatrixWorld(true);
    const points=[];
    for(const root of [record.holder,...(stubs?[stubs]:[])])root.traverse(o=>{if(!o.isMesh)return;const p=o.geometry.attributes.position;for(let i=0;i<p.count;i++){const point=new T.Vector3().fromBufferAttribute(p,i).applyMatrix4(o.matrixWorld);points.push(point);if(o.parent.name==='stem')points.push(point.clone().add(new T.Vector3(0,.35,0)))}});
    fit(points,new T.Vector3(-.49,.58,.81).normalize());
    atlas=document.createElement('canvas');atlas.width=width*cols;atlas.height=height*rows;ctx=atlas.getContext('2d');ctx.imageSmoothingEnabled=true;ctx.imageSmoothingQuality='high';
    renderer.shadowMap.needsUpdate=true;await renderer.compileAsync(scene,rig.camera);
    return {width,height,cols,rows,camera:rig.camera.position.toArray(),target:rig.controls.target.toArray()};
  }
  function render(position=.5,angle=0){
    const {world,renderer,scene,rig,flows}=current();
    record.position=position;record.from=position;record.target=position;record.angle=angle;
    if(record.live)record.live.position=position;
    world.update(performance.now()+150,0,flows,true);
    const hidden=new T.Matrix4().makeScale(0,0,0);
    for(const b of world.batches){
      for(const e of b.slots){
        if(e.record!==record)b.mesh.setMatrixAt(e.index,hidden);
        if(b.lamp){b.mesh.setColorAt(e.index,new T.Color('#0d2025'));b.lampState.setXYZ(e.index,0,0,0)}
      }
      b.mesh.instanceMatrix.needsUpdate=true;
      if(b.mesh.instanceColor)b.mesh.instanceColor.needsUpdate=true;
      if(b.lampState)b.lampState.needsUpdate=true;
      if(b.glow)b.glow.visible=false;
    }
    // Draw the current pose's shadow into alpha; it ships baked in the atlas.
    shadow.visible=false;renderer.shadowMap.needsUpdate=true;renderer.render(scene,rig.camera);
  }
  function frame({position=.5,angle=0,index=0,cols=1,width=336,height=318}={}){
    render(position,angle);
    const {scene,world,renderer,rig}=current(),x=(index%cols)*width,y=Math.floor(index/cols)*height,materials=new Map();
    const body=document.createElement('canvas');body.width=width;body.height=height;body.getContext('2d').drawImage(renderer.domElement,0,0,width,height);
    world.contact.visible=false;shadow.visible=true;
    world.group.traverseVisible(o=>{if(!o.isMesh||o===shadow)return;for(const m of Array.isArray(o.material)?o.material:[o.material])if(!materials.has(m)){materials.set(m,m.colorWrite);m.colorWrite=false}});
    renderer.render(scene,rig.camera);
    // Bake a separately softened catcher into alpha, behind the sharp device.
    ctx.save();ctx.beginPath();ctx.rect(x,y,width,height);ctx.clip();ctx.filter='blur(2.5px)';ctx.drawImage(renderer.domElement,x,y,width,height);ctx.restore();
    for(const [m,write]of materials)m.colorWrite=write;
    shadow.visible=false;world.contact.visible=true;ctx.drawImage(body,x,y);
  }
  function data(quality=.94){return atlas.toDataURL('image/webp',quality).split(',')[1]}
  function lampMask({width=336,height=318}={}){
    const {world,renderer,scene,rig}=current();render(.5,0);originals=[];
    world.group.traverse(o=>{
      if(!o.isMesh||!o.visible)return;
      originals.push([o,o.material]);
      const batch=world.batches.find(b=>b.mesh===o),lamp=!!batch?.lamp;
      if(o===shadow||o===world.contact||batch?.glow===o){o.visible=false;return}
      o.material=new T.MeshBasicMaterial({color:0xffffff,colorWrite:lamp,depthWrite:true,toneMapped:false});o.renderOrder=lamp?2:0;
      if(lamp){for(const e of batch.slots)o.setColorAt(e.index,new T.Color(1,1,1));o.instanceColor.needsUpdate=true}
    });
    renderer.shadowMap.enabled=false;renderer.render(scene,rig.camera);
    const c=document.createElement('canvas');c.width=width;c.height=height;c.getContext('2d').drawImage(renderer.domElement,0,0,width,height);
    const result=c.toDataURL('image/webp',1).split(',')[1];
    for(const [o,m]of originals){o.material.dispose();o.material=m;o.renderOrder=0}originals=[];renderer.shadowMap.enabled=true;
    return result;
  }
  async function login(){
    const W=2240,H=1320,{scene,world,renderer,rig,send}=current();send({type:'pause',on:true});restoreMaterials();
    document.querySelector('#labels').hidden=true;renderer.setPixelRatio(2);renderer.setSize(W,H,false);renderer.setClearColor('#0E1213',1);scene.background=new T.Color('#1a2326');scene.fog=new T.FogExp2('#0E1213',.005);renderer.toneMappingExposure=.95;
    for(const o of world.group.children)if(o.name==='hall')o.visible=false;
    rig.camera.fov=17.5;rig.camera.aspect=W/H;rig.camera.position.set(12,15,46);rig.camera.lookAt(28,.4,20);rig.camera.setViewOffset(W,H,-320,0,W,H);rig.camera.updateProjectionMatrix();rig.camera.updateMatrixWorld();
    world.update(performance.now()+150,0,current().flows,false);renderer.shadowMap.needsUpdate=true;
    composer=new EffectComposer(renderer);composer.addPass(new RenderPass(scene,rig.camera));
    const focus=rig.camera.position.distanceTo(new T.Vector3(30,2,25));const bokeh=new BokehPass(scene,rig.camera,{focus,aperture:.000075,maxblur:.007,width:W,height:H});composer.addPass(bokeh);composer.addPass(new OutputPass());
    composer.render();
    const c=document.createElement('canvas');c.width=W;c.height=H;const x=c.getContext('2d');x.imageSmoothingQuality='high';x.drawImage(renderer.domElement,0,0,W,H);
    const gradient=x.createLinearGradient(0,0,W*.56,0);gradient.addColorStop(0,'rgba(14,18,19,1)');gradient.addColorStop(.45,'rgba(14,18,19,.94)');gradient.addColorStop(1,'rgba(14,18,19,0)');x.fillStyle=gradient;x.fillRect(0,0,W*.56,H);
    let lo=.3,hi=1,url=c.toDataURL('image/webp',1);if((url.length-url.indexOf(',')-1)*.75<460000)return url.split(',')[1];for(let i=0;i<7;i++){const q=(lo+hi)/2;url=c.toDataURL('image/webp',q);const bytes=(url.length-url.indexOf(',')-1)*.75;if(bytes>460000)hi=q;else lo=q}
    return url.split(',')[1];
  }
  window.plant3d.capture={setup,frame,data,lampMask,login};
}
