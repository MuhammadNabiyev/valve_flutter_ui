import * as T from "three";
import { H, roundedPath, cylinderBetween, box, mesh, port } from "./geometry.js";
import { MEDIA, clamp } from "./state.js";
function crossing(a, b, c, d) {
  const rx = b.x - a.x, rz = b.z - a.z, sx = d.x - c.x, sz = d.z - c.z, den = rx * sz - rz * sx;
  if (Math.abs(den) < 1e-6) return null;
  const t = ((c.x - a.x) * sz - (c.z - a.z) * sx) / den, u = ((c.x - a.x) * rz - (c.z - a.z) * rx) / den;
  return t > 0.04 && t < 0.96 && u > 0.04 && u < 0.96 ? a.clone().lerp(b, t) : null;
}
function buildPipes(design, group, mats, library) {
  const nodes = new Map(design.nodes.map((n) => [n.id, n])), previous = [], flows = [];
  for (const e of design.edges) {
    const from = nodes.get(e.from?.[0]), to = nodes.get(e.to?.[0]);
    let pts = (Array.isArray(e.path) && e.path.length > 1 ? e.path : null)?.filter((p) => Array.isArray(p) && Number.isFinite(p[0]) && Number.isFinite(p[1])).map((p) => new T.Vector3(p[0] / 40, H, p[1] / 40));
    if (!pts || pts.length < 2) {
      if (!from || !to) continue;
      pts = [port(from, e.from[1]), ...(Array.isArray(e.points) ? e.points : []).filter((p) => Array.isArray(p) && p.length >= 2 && p.every(Number.isFinite)).map((p) => new T.Vector3(p[0] / 40, H, p[1] / 40)), port(to, e.to[1])];
    }
    pts = pts.filter((p, i, a) => !i || p.distanceTo(a[i - 1]) > 0.015);
    if (pts.length < 2) continue;
    const instrument = from?.kind === "sensor" && e.from?.[1] === "p" || to?.kind === "sensor" && e.to?.[1] === "p";
    if(instrument&&(from?.kind==='tank'||to?.kind==='tank')){
      const tank=from?.kind==='tank'?from:to,ref=from?.kind==='tank'?e.from:e.to;
      const normal=new T.Vector3(['l','lt','lb'].includes(ref[1])?-1:['r','rt','rb'].includes(ref[1])?1:0,0,ref[1]==='t'?-1:ref[1]==='b'?1:0).applyAxisAngle(new T.Vector3(0,1,0),-(tank.turns||0)*Math.PI/2);
      const tap=port(tank,ref[1]).addScaledVector(normal,.12),sensor=from?.kind==='sensor'?from:to;
      pts=from?.kind==='sensor'?[port(sensor,'p'),tap]:[tap,port(sensor,'p')];
    }
    const radius = instrument ? 5e-3 : clamp(0.15 * (Number.isFinite(e.width) ? e.width : 1), 0.075, 0.25);
    if(!instrument){
      if(from?.kind==='junction')pts[0].addScaledVector(pts[1].clone().sub(pts[0]).normalize(),Math.min(.34*radius/.15,pts[0].distanceTo(pts[1])*.3));
      if(to?.kind==='junction')pts.at(-1).addScaledVector(pts.at(-2).clone().sub(pts.at(-1)).normalize(),Math.min(.34*radius/.15,pts.at(-1).distanceTo(pts.at(-2))*.3));
    }
    const segments = [];
    for (let k = 0; k < pts.length - 1; k++) {
      const a = pts[k], b = pts[k + 1], hits = [];
      if (!instrument) for (const [c, d] of previous) {
        const p = crossing(a, b, c, d);
        if (p && p.distanceTo(a) > 1 && p.distanceTo(b) > 1 && !hits.some((q) => q.distanceTo(p) < 1.8)) hits.push(p);
      }
      hits.sort((p, q) => p.distanceTo(a) - q.distanceTo(a));
      const dir = b.clone().sub(a).normalize();
      if (!k) segments.push(a);
      for (const p of hits) {
        segments.push(p.clone().addScaledVector(dir, -0.9), p.clone().addScaledVector(dir, -0.42).add(new T.Vector3(0, 0.75, 0)), p.clone().addScaledVector(dir, 0.42).add(new T.Vector3(0, 0.75, 0)), p.clone().addScaledVector(dir, 0.9));
      }
      segments.push(b);
      if (!instrument) previous.push([a, b]);
    }
    const path = roundedPath(segments, instrument ? 0.13 : 0.55), length = path.getLength();
    if (length < 0.02) continue;
    const pipe = mesh(new T.TubeGeometry(path, Math.max(4, Math.ceil(length * 7)), radius, instrument ? 8 : 16, false), instrument ? mats.instrument : mats.pipe);
    group.add(pipe);
    const distances = instrument ? [] : [0.15, Math.max(0.16, length - 0.15)];
    for (let dist = 3; dist < length - 1; dist += 4.5) distances.push(dist);
    for (const dist of distances) {
      const t = clamp(dist / length), p = path.getPoint(t), v = path.getTangent(t).normalize();
      const o = mesh(new T.TorusGeometry(radius + 6e-3, 9e-3, 6, 20), mats.weld);
      o.position.copy(p);
      o.quaternion.setFromUnitVectors(new T.Vector3(0, 0, 1), v);
      group.add(o);
    }
    const bandMat = mats.media[e.medium] || mats.media.water;
    if (!instrument) {
      for (let d = Math.min(0.75, length * 0.45); d < length - 0.15; d += 5) {
        const p = path.getPoint(d / length), v = path.getTangent(d / length).normalize();
        const o = mesh(new T.CylinderGeometry(radius + 9e-3, radius + 9e-3, 0.105, 20), bandMat);
        o.position.copy(p);
        o.quaternion.setFromUnitVectors(new T.Vector3(0, 1, 0), v);
        group.add(o);
        const arrow = mesh(new T.ConeGeometry(0.045, 0.14, 3), mats.arrow);
        arrow.position.copy(p).add(new T.Vector3(0, radius + 0.018, 0)).addScaledVector(v, 0.28);
        arrow.quaternion.setFromUnitVectors(new T.Vector3(0, 1, 0), v);
        group.add(arrow);
      }
      for (let d = 1.5; d < length - 0.8; d += 4) {
        const p = path.getPoint(d / length);
        if (design.nodes.some((n) => !["zone", "junction", "label", "sensor"].includes(n.kind) && Math.abs(n.x / 40 - p.x) < (n.kind === "tank" ? (n.w || 160) / 80 + 0.3 : 1) && Math.abs(n.y / 40 - p.z) < (n.kind === "tank" ? (n.h || 160) / 80 + 0.3 : 0.65))) continue;
        group.add(cylinderBetween(new T.Vector3(p.x, 0.12, p.z), new T.Vector3(p.x, p.y - radius - 0.025, p.z), 0.04, mats.support));
        group.add(box(0.35, 0.09, 0.28, mats.support, [p.x, 0.1, p.z]));
        const clampRing = mesh(new T.TorusGeometry(radius + 0.027, 0.018, 6, 20), mats.support);
        clampRing.position.copy(p);
        clampRing.quaternion.setFromUnitVectors(new T.Vector3(0, 0, 1), path.getTangent(d / length));
        group.add(clampRing);
      }
      const stripPoints = path.getSpacedPoints(Math.max(6, Math.ceil(length * 5))).map((p) => p.add(new T.Vector3(0, radius + 0.012, 0)));
      const curve = new T.CatmullRomCurve3(stripPoints), geo = new T.TubeGeometry(curve, Math.max(6, Math.ceil(length * 5)), 0.043, 6, false);
      const uniforms={time:{value:0},amount:{value:0},color:{value:new T.Color((MEDIA[e.medium]||MEDIA.water)[1])},length:{value:length},glow:{value:0}};
      const flowMat=new T.ShaderMaterial({transparent:true,depthWrite:false,uniforms,vertexShader:'varying vec2 vUv;void main(){vUv=uv;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}',fragmentShader:`uniform float time,amount,length,glow;uniform vec3 color;varying vec2 vUv;
void main(){float phase=fract(vUv.x*length*.6-time*.8*amount);float pulse=smoothstep(.42,.64,phase)*(1.-smoothstep(.73,.94,phase));
if(glow>.5){if(amount<=0.)discard;gl_FragColor=vec4(color*1.4,pulse*.22);}else{gl_FragColor=amount>0.?vec4(color*(.20+2.0*pulse),.95):vec4(.012,.023,.027,.85);}
#include <colorspace_fragment>
}`,toneMapped:false});
      const slot = mesh(geo, flowMat);
      slot.userData.keep = true;
      slot.castShadow = false;
      group.add(slot);
      const glowMat=flowMat.clone();glowMat.uniforms={...uniforms,glow:{value:1}};glowMat.blending=T.AdditiveBlending;
      const halo=mesh(new T.TubeGeometry(curve,Math.max(6,Math.ceil(length*5)),.085,6,false),glowMat);halo.castShadow=false;halo.userData.keep=true;group.add(halo);
      flows.push({ id: e.id, material: flowMat, mesh: slot, halo });
    } else {
      for (let d = 0.3; d < length; d += 1.2) {
        const p = path.getPoint(d / length);
        group.add(box(0.06, 0.1, 0.06, mats.support, [p.x, p.y - 0.04, p.z]));
      }
    }
  }
  for (const n of design.nodes.filter((n2) => n2.kind === "junction")) {
    const edges = design.edges.filter((e) => (e.from?.[0] === n.id || e.to?.[0] === n.id)&&!(nodes.get(e.from?.[0])?.kind==='sensor'&&e.from?.[1]==='p')&&!(nodes.get(e.to?.[0])?.kind==='sensor'&&e.to?.[1]==='p'));
    if (!edges.length) continue;
    const widths = edges.map((e) => clamp(0.15 * (e.width || 1), 0.075, 0.25));
    const p = new T.Vector3(n.x / 40, H, n.y / 40);
    const directions=edges.map(e=>{
      const points=e.path;if(!Array.isArray(points)||points.length<2)return null;
      const atStart=e.from?.[0]===n.id,point=atStart?points[1]:points.at(-2);
      if(!Array.isArray(point)||!point.every(Number.isFinite))return null;
      return new T.Vector3(point[0]/40-p.x,0,point[1]/40-p.z).normalize();
    }).filter(Boolean);
    let run=directions[0]||new T.Vector3(1,0,0),branch=directions[1]||new T.Vector3(0,0,1);
    outer:for(let a=0;a<directions.length;a++)for(let b=a+1;b<directions.length;b++)if(directions[a].dot(directions[b])<-.95){run=directions[a];branch=directions.find(d=>Math.abs(d.dot(run))<.9)||branch;break outer}
    if(directions.length>=3&&library?.getObjectByName(directions.length>=4?'cross':'tee')){
      const fitting=library.getObjectByName(directions.length>=4?'cross':'tee').clone(true);let angle=Math.atan2(-run.z,run.x);
      const side=new T.Vector3(Math.sin(angle),0,Math.cos(angle));if(side.dot(branch)<0)angle+=Math.PI;
      fitting.rotation.y=angle;fitting.position.copy(p);fitting.scale.setScalar(Math.max(...widths)/.15);
      fitting.traverse(o=>{if(o.isMesh){o.geometry=o.geometry.clone();o.geometry.deleteAttribute('color');if(!o.geometry.attributes.uv)o.geometry.setAttribute('uv',new T.BufferAttribute(new Float32Array(o.geometry.attributes.position.count*2),2));o.material=mats.pipe;o.userData.library=false}});group.add(fitting);
    }else{
      if(directions.length===2&&run.dot(branch)>-.95){
        const curve=roundedPath([p.clone().addScaledVector(run,.43),p.clone(),p.clone().addScaledVector(branch,.43)],.4);group.add(mesh(new T.TubeGeometry(curve,12,Math.max(...widths),16,false),mats.pipe));
      }else{
        group.add(cylinderBetween(p.clone().addScaledVector(run,directions.length===1?0:-.43),p.clone().addScaledVector(run,.43),Math.max(...widths),mats.pipe));
      }
      const ring=mesh(new T.TorusGeometry(Math.max(...widths)+.008,.012,8,24),mats.weld);ring.position.copy(p);ring.quaternion.setFromUnitVectors(new T.Vector3(0,0,1),run);group.add(ring);
    }
    for (let i = 0; i < edges.length; i++) if (widths[i] < Math.max(...widths) - 0.01) {
      const path = edges[i].path;
      if (!path?.length) continue;
      const endpoint = path[0][0] / 40 === p.x && path[0][1] / 40 === p.z ? path[1] : path.at(-2);
      if (!endpoint) continue;
      const v = new T.Vector3(endpoint[0] / 40, H, endpoint[1] / 40).sub(p).normalize(), o = mesh(new T.CylinderGeometry(widths[i], Math.max(...widths), 0.4, 20), mats.pipe);
      o.position.copy(p).addScaledVector(v, 0.2);
      o.quaternion.setFromUnitVectors(new T.Vector3(0, 1, 0), v);
      group.add(o);
    }
  }
  return flows;
}
export {
  buildPipes
};
