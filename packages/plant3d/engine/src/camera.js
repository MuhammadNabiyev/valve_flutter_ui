import * as T from "three";
import { OrbitControls } from "three/addons/controls/OrbitControls.js";
class CameraRig {
  constructor(canvas, wake, emit) {
    this.camera = new T.PerspectiveCamera(30, 1, 0.08, 800);
    this.controls = new OrbitControls(this.camera, canvas);
    this.wake = wake;
    this.emit = emit;
    this.flight = null;
    this.insets = { left: 0, top: 0, right: 0, bottom: 0 };
    this.width = 1180;
    this.height = 800;
    this.reduced = false;
    this.fitted = true;
    this.custom = false;
    this.fittedPosition = new T.Vector3();
    this.fittedTarget = new T.Vector3();
    const c = this.controls;
    c.enableDamping = true;
    c.dampingFactor = 0.12;
    c.minPolarAngle = 0.035;
    c.maxPolarAngle = Math.PI / 2 - 0.035;
    c.screenSpacePanning = true;
    c.zoomToCursor = true;
    c.mouseButtons = { LEFT: T.MOUSE.ROTATE, MIDDLE: T.MOUSE.PAN, RIGHT: T.MOUSE.ROTATE };
    c.touches = { ONE: T.TOUCH.ROTATE, TWO: T.TOUCH.DOLLY_PAN };
    c.addEventListener("start", () => {
      this.interacting = true;
      this.flight = null;
      this.wake();
    });
    c.addEventListener("end", () => { this.interacting = false; this.wake(); });
    c.addEventListener("change", () => {
      this.wake();
      this.report();
    });
    canvas.addEventListener("contextmenu", (e) => e.preventDefault());
    canvas.addEventListener("pointerdown", (e) => {
      this.lastPointerDown=performance.now();
      if (e.shiftKey || this.space) c.mouseButtons.LEFT = T.MOUSE.PAN;
      else c.mouseButtons.LEFT = T.MOUSE.ROTATE;
    }, true);
    // Some WebView hosts forward MouseEvents without synthesising PointerEvents.
    // Keep that path independent of keyboard delivery and pointer capture.
    let legacy=null;
    canvas.addEventListener('mousedown',e=>{
      if(performance.now()-(this.lastPointerDown||-Infinity)<60)return;
      legacy={x:e.clientX,y:e.clientY,startX:e.clientX,startY:e.clientY,button:e.button};this.legacyDragged=false;this.flight=null;c.dispatchEvent({type:'start'});e.preventDefault();
    });
    window.addEventListener('mousemove',e=>{
      if(!legacy)return;
      const dx=e.clientX-legacy.x,dy=e.clientY-legacy.y;legacy.x=e.clientX;legacy.y=e.clientY;
      this.legacyDragged ||= Math.hypot(e.clientX-legacy.startX,e.clientY-legacy.startY)>4;
      const delta=this.camera.position.clone().sub(c.target),distance=delta.length();
      if(legacy.button===1||e.shiftKey){
        const amount=2*distance*Math.tan(T.MathUtils.degToRad(this.camera.fov/2))/this.height;
        const right=new T.Vector3().setFromMatrixColumn(this.camera.matrix,0),up=new T.Vector3().setFromMatrixColumn(this.camera.matrix,1),pan=right.multiplyScalar(-dx*amount).addScaledVector(up,dy*amount);
        this.camera.position.add(pan);c.target.add(pan);
      }else{
        const spherical=new T.Spherical().setFromVector3(delta);spherical.theta-=dx/this.height*Math.PI*2;spherical.phi=T.MathUtils.clamp(spherical.phi-dy/this.height*Math.PI*2,c.minPolarAngle,c.maxPolarAngle);
        this.camera.position.copy(c.target).add(new T.Vector3().setFromSpherical(spherical));
      }
      c.update();this.wake();
    });
    window.addEventListener('mouseup',()=>{if(legacy){legacy=null;c.dispatchEvent({type:'end'});this.wake()}});
    this.space = false;
    window.addEventListener("keyup", (e) => {
      if (e.code === "Space") this.space = false;
    });
    window.addEventListener("keydown", (e) => {
      if (e.code === "Space") {
        this.space = true;
        e.preventDefault();
      }
      if (e.key === "0") this.fit(true);
      if (e.key === "+" || e.key === "=") this.zoom(1.2);
      if (e.key === "-") this.zoom(1 / 1.2);
      if (e.key.startsWith("Arrow")) {
        e.preventDefault();
        const amount = this.camera.position.distanceTo(c.target) * 0.025;
        const right = new T.Vector3().setFromMatrixColumn(this.camera.matrix, 0), up = new T.Vector3().setFromMatrixColumn(this.camera.matrix, 1);
        const delta = new T.Vector3();
        if (e.key === "ArrowLeft") delta.addScaledVector(right, -amount);
        if (e.key === "ArrowRight") delta.addScaledVector(right, amount);
        if (e.key === "ArrowUp") delta.addScaledVector(up, amount);
        if (e.key === "ArrowDown") delta.addScaledVector(up, -amount);
        this.camera.position.add(delta);
        c.target.add(delta);
        this.flight = null;
        this.wake();
      }
    });
  }
  resize(w, h) {
    this.width = w;
    this.height = h;
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
    this.offset();
    this.wake();
  }
  offset() {
    const { left = 0, right = 0, top = 0, bottom = 0 } = this.insets;
    this.camera.setViewOffset(this.width, this.height, (right - left) / 2, (bottom - top) / 2, this.width, this.height);
  }
  setBounds(bounds, records = [], boundary = []) {
    this.bounds = bounds.clone();
    this.records = records;
    this.points = [];
    for (const r of records) {
      const b = r.bounds;
      if (!b) continue;
      for (const x of [b.min.x,b.max.x]) for (const y of [b.min.y,b.max.y+.12]) for (const z of [b.min.z,b.max.z]) this.points.push(new T.Vector3(x,y,z));
    }
    for (const p of boundary) if(p.every(Number.isFinite)) this.points.push(new T.Vector3(p[0]/40,0,p[1]/40));
    if (!this.points.length) for (const x of [bounds.min.x,bounds.max.x]) for (const z of [bounds.min.z,bounds.max.z]) this.points.push(new T.Vector3(x,0,z));
    const s = bounds.getSize(new T.Vector3()).length();
    this.controls.minDistance = 2.6;
    this.controls.maxDistance = Math.max(20, s * 4);
    this.controls.maxTargetRadius = Math.max(5, s * 0.65);
    this.controls.cursor.copy(bounds.getCenter(new T.Vector3()));
  }
  fit(animate = false, preset = "iso") {
    if (!this.bounds) return;
    this.preset = preset;
    const center = new T.Box3().setFromPoints(this.points).getCenter(new T.Vector3());
    const yaw = T.MathUtils.degToRad(17), pitch = T.MathUtils.degToRad(43);
    let side=1;
    // Prefer the shoulder with fewer equipment centres hidden by a tank.
    const occlusion = sign => {
      const d=new T.Vector3(sign*Math.sin(yaw)*Math.cos(pitch),Math.sin(pitch),Math.cos(yaw)*Math.cos(pitch));
      let hits=0;
      for(const r of this.records||[]) if(r.node.kind!=='tank') {
        const p=r.bounds.getCenter(new T.Vector3());p.y=Math.min(r.height,2);
        const ray=new T.Ray(p.clone().addScaledVector(d,100),d.clone().negate());
        for(const tank of this.records||[]) if(tank.node.kind==='tank') {const q=ray.intersectBox(tank.bounds,new T.Vector3());if(q&&q.distanceTo(p)>1&&q.distanceTo(ray.origin)<100)hits++}
      }
      return hits;
    };
    if(occlusion(-1)<occlusion(1))side=-1;
    const dir = preset === "top" ? new T.Vector3(0, 1, 2e-3).normalize() : preset === "front" ? new T.Vector3(0, 0.23, 1).normalize() : new T.Vector3(side*Math.sin(yaw)*Math.cos(pitch),Math.sin(pitch),Math.cos(yaw)*Math.cos(pitch));
    const vertical = Math.tan(T.MathUtils.degToRad(this.camera.fov / 2));
    const effectiveW = Math.max(160, this.width - (this.insets.left || 0) - (this.insets.right || 0)), effectiveH = Math.max(160, this.height - (this.insets.top || 0) - (this.insets.bottom || 0));
    const right = new T.Vector3().crossVectors(new T.Vector3(0, 1, 0), dir).normalize(), up = new T.Vector3().crossVectors(dir, right).normalize();
    let distance=1;
    const halfW=vertical*this.camera.aspect*effectiveW/this.width*.92,halfH=vertical*effectiveH/this.height*.92;
    // Solve against actual projected equipment corners, then centre their
    // perspective silhouette. A slab's empty bounding-box corners add no padding.
    for(let iteration=0;iteration<5;iteration++) {
      distance=1;
      for(const point of this.points){const p=point.clone().sub(center),depth=p.dot(dir);distance=Math.max(distance,depth+Math.abs(p.dot(up))/halfH,depth+Math.abs(p.dot(right))/halfW)}
      let minX=Infinity,maxX=-Infinity,minY=Infinity,maxY=-Infinity;
      for(const point of this.points){const p=point.clone().sub(center),depth=distance-p.dot(dir),x=p.dot(right)/depth,y=p.dot(up)/depth;minX=Math.min(minX,x);maxX=Math.max(maxX,x);minY=Math.min(minY,y);maxY=Math.max(maxY,y)}
      if(iteration<4)center.addScaledVector(right,(minX+maxX)*distance*.5).addScaledVector(up,(minY+maxY)*distance*.5);
    }
    const position = center.clone().addScaledVector(dir, distance);
    // Fitting may legitimately target below slab height to centre a low view.
    this.fitTargetY=center.y;
    this.fittedPosition.copy(position);
    this.fittedTarget.copy(center);
    this.move(position, center, animate);
    this.custom = false;
    this.emit({ type: "view", custom: false });
  }
  focus(record, records = []) {
    const bb = record.bounds || new T.Box3().setFromCenterAndSize(new T.Vector3(record.node.x / 40, record.height / 2, record.node.y / 40), new T.Vector3(2, record.height, 1));
    const target = bb.getCenter(new T.Vector3()), vertical = Math.tan(T.MathUtils.degToRad(this.camera.fov / 2)), aspect = this.camera.aspect;
    const usableW = Math.max(0.25, 1 - ((this.insets.left || 0) + (this.insets.right || 0)) / this.width), usableH = Math.max(0.25, 1 - ((this.insets.top || 0) + (this.insets.bottom || 0)) / this.height);
    let best = null;
    for (let k = 0; k < 16; k++) {
      const yaw = 0.477 + k * Math.PI / 8, dir = new T.Vector3(Math.sin(yaw), 0.78, Math.cos(yaw)).normalize(), right = new T.Vector3().crossVectors(new T.Vector3(0, 1, 0), dir).normalize(), up = new T.Vector3().crossVectors(dir, right).normalize();
      let distance = 1;
      for (const x of [bb.min.x, bb.max.x]) for (const y of [bb.min.y, bb.max.y]) for (const z of [bb.min.z, bb.max.z]) {
        const p = new T.Vector3(x, y, z).sub(target), depth = p.dot(dir);
        distance = Math.max(distance, depth + Math.abs(p.dot(up)) / (vertical * usableH), depth + Math.abs(p.dot(right)) / (vertical * aspect * usableW));
      }
      distance = distance * 1.28 + 0.25;
      const position = target.clone().addScaledVector(dir, distance), ray = new T.Ray(position, dir.clone().negate());
      let obscured = 0;
      for (const other of records) {
        if (other === record || !other.bounds) continue;
        const hit = ray.intersectBox(other.bounds.clone().expandByScalar(0.12), new T.Vector3());
        if (hit && hit.distanceTo(position) < distance - 0.25) obscured += 100;
      }
      const turn = Math.min(k, 16 - k), score = obscured + turn * 0.8 + (Math.cos(yaw) < -0.1 ? 1.7 : 0);
      if (!best || score < best.score) best = { position, score };
    }
    this.move(best.position, target, true);
  }
  move(position, target, animate) {
    this.flight = null;
    // Consume orbit inertia before a host-directed camera move so an earlier
    // drag cannot keep nudging the fitted view or waking an idle scene.
    const damping = this.controls.enableDamping;
    this.controls.enableDamping = false;
    this.controls.update();
    this.controls.enableDamping = damping;
    if (animate && !this.reduced) this.flight = { start: performance.now(), from: this.camera.position.clone(), to: position, fromTarget: this.controls.target.clone(), target };
    else {
      this.camera.position.copy(position);
      this.controls.target.copy(target);
      this.controls.update();
    }
    ;
    this.wake();
  }
  zoom(by) {
    if (!Number.isFinite(by) || by <= 0) return;
    this.flight = null;
    const c = this.controls, d = this.camera.position.clone().sub(c.target);
    d.multiplyScalar(1 / by).clampLength(c.minDistance, c.maxDistance);
    this.camera.position.copy(c.target).add(d);
    this.wake();
  }
  report() {
    const custom = this.camera.position.distanceTo(this.fittedPosition) > 0.06 || this.controls.target.distanceTo(this.fittedTarget) > 0.06;
    if (custom !== this.custom) {
      this.custom = custom;
      this.emit({ type: "view", custom });
    }
  }
  update(now) {
    let active = false;
    if (this.flight) {
      const f = this.flight, u = Math.min(1, (now - f.start) / 450), e = 1 - (1 - u) ** 3;
      this.camera.position.lerpVectors(f.from, f.to, e);
      this.controls.target.lerpVectors(f.fromTarget, f.target, e);
      active = u < 1;
      if (!active) this.flight = null;
    }
    const changed = this.controls.update();
    if (this.bounds) {
      const y = T.MathUtils.clamp(this.controls.target.y, Math.min(.15,this.fitTargetY??.15), this.bounds.max.y + 3), delta = y - this.controls.target.y;
      this.controls.target.y = y;
      this.camera.position.y = Math.max(0.3, this.camera.position.y + delta);
      if (delta) this.camera.lookAt(this.controls.target);
    }
    return changed || active;
  }
}
export {
  CameraRig
};
