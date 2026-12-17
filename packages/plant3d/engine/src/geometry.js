import * as T from "three";
import { mergeGeometries } from "three/addons/utils/BufferGeometryUtils.js";
const H = 1.35;
function mesh(g, m, p = [0, 0, 0]) {
  const o = new T.Mesh(g, m);
  o.position.set(...p);
  o.castShadow = true;
  o.receiveShadow = true;
  return o;
}
const box = (x, y, z, m, p) => mesh(new T.BoxGeometry(x, y, z), m, p);
function cylinderBetween(a, b, r, m, s = 16) {
  const v = new T.Vector3().subVectors(b, a), o = mesh(new T.CylinderGeometry(r, r, v.length(), s), m);
  o.position.copy(a).add(b).multiplyScalar(0.5);
  o.quaternion.setFromUnitVectors(new T.Vector3(0, 1, 0), v.normalize());
  return o;
}
function roundedPath(points, r = 0.45) {
  const path = new T.CurvePath();
  if (points.length < 2) return path;
  let last = points[0].clone();
  for (let i = 1; i < points.length - 1; i++) {
    const p = points[i], a = points[i - 1], b = points[i + 1];
    const trim = Math.min(r, p.distanceTo(a) * 0.43, p.distanceTo(b) * 0.43);
    const before = p.clone().add(a.clone().sub(p).normalize().multiplyScalar(trim));
    const after = p.clone().add(b.clone().sub(p).normalize().multiplyScalar(trim));
    if (last.distanceTo(before) > 1e-3) path.add(new T.LineCurve3(last, before));
    path.add(new T.QuadraticBezierCurve3(before, p.clone(), after));
    last = after;
  }
  const end = points.at(-1);
  if (last.distanceTo(end) > 1e-3) path.add(new T.LineCurve3(last, end.clone()));
  return path;
}
function mergeStatic(group) {
  const bins = /* @__PURE__ */ new Map();
  group.updateMatrixWorld(true);
  group.traverse((o) => {
    if (!o.isMesh || o.userData.keep || Array.isArray(o.material)) return;
    const k = o.material.uuid;
    if (!bins.has(k)) bins.set(k, { m: o.material, gs: [], os: [] });
    const b = bins.get(k), g = o.geometry.clone();
    g.applyMatrix4(o.matrixWorld);
    if (g.index) g.setIndex(g.index);
    b.gs.push(g);
    b.os.push(o);
  });
  for (const { m, gs, os } of bins.values()) {
    const geo = mergeGeometries(gs, false);
    if (!geo) {
      gs.forEach((g) => g.dispose());
      continue;
    }
    const o = mesh(geo, m);
    o.frustumCulled = true;
    for (const a of os) {
      a.removeFromParent();
      a.geometry.dispose();
    }
    ;
    gs.forEach((g) => g.dispose());
    group.add(o);
  }
}
function floorText(text, w = 4, color = "#9da6a0", height) {
  const c = document.createElement("canvas");
  let ctx=c.getContext('2d');ctx.font='600 64px Archivo';
  c.width=Math.max(128,Math.min(2048,Math.ceil(ctx.measureText(text).width+24)));c.height=96;
  ctx=c.getContext('2d');
  ctx.fillStyle = color;
  ctx.textAlign = "left";
  ctx.textBaseline = "middle";
  ctx.font = "600 64px Archivo";
  ctx.fillText(text, 12, 48, c.width-24);
  ctx.globalCompositeOperation = "destination-out";
  let seed = 137;
  for (let i = 0; i < 550; i++) {
    seed = seed * 16807 % 2147483647;
    const x = seed % c.width;
    seed = seed * 16807 % 2147483647;
    ctx.fillRect(x, seed % c.height, 1 + seed % 5, 1);
  }
  const tex = new T.CanvasTexture(c);
  tex.colorSpace = T.SRGBColorSpace;
  tex.anisotropy = 4;
  const o = mesh(new T.PlaneGeometry(w, height??w*c.height/c.width), new T.MeshBasicMaterial({ map: tex, transparent: true, opacity:.8, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -3 }));
  o.rotation.x = -Math.PI / 2;
  o.castShadow = false;
  o.userData.transientMaterial = true;
  return o;
}
function port(n, name) {
  const w = (n.w || 160) / 40, d = (n.h || 160) / 40;
  let x = 0, z = 0;
  if (n.kind === "tank") {
    if (["l", "lt", "lb"].includes(name)) x = -w / 2;
    if (["r", "rt", "rb"].includes(name)) x = w / 2;
    if (name === "t") z = -d / 2;
    if (name === "b") z = d / 2;
    if (["lt", "rt"].includes(name)) z = -d / 2 + 1;
    if (["lb", "rb"].includes(name)) z = d / 2 - 1;
  } else if (n.kind === "sensor") {
    z = 1;
  } else if (name === "in") x = -1;
  else if (name === "out") x = 1;
  else if (n.kind === "terminal") x = n.props?.role === "sink" ? -0.5 : 0.5;
  const a = (n.turns || 0) * Math.PI / 2;
  return new T.Vector3(n.x / 40 + x * Math.cos(a) - z * Math.sin(a), H, n.y / 40 + x * Math.sin(a) + z * Math.cos(a));
}
export {
  H,
  box,
  cylinderBetween,
  floorText,
  mergeStatic,
  mesh,
  port,
  roundedPath
};
