// Precompute the exact Three.js PMREM once, on the real GPU. Runtime only
// uploads the resulting linear half-float HDR reflection atlas.
import {build} from 'esbuild';
import fs from 'node:fs/promises';
import path from 'node:path';
import {server,browser,root} from './shot.mjs';
await fs.mkdir(path.join(root,'engine/shots'),{recursive:true});
await build({stdin:{contents:`import * as T from 'three';import {RGBELoader} from 'three/addons/loaders/RGBELoader.js';
const renderer=new T.WebGLRenderer();renderer.setSize(16,16);document.body.append(renderer.domElement);
const hdr=await new RGBELoader().loadAsync('/engine/vendor/studio_small_08.hdr');
const generator=new T.PMREMGenerator(renderer);const target=generator.fromEquirectangular(hdr);
const size=target.width,levels=target.texture.mipmaps.length,gl=renderer.getContext(),data=[];
for(let level=0;level<levels;level++)for(let face=0;face<6;face++){
 const dim=size>>level,pixels=new Uint16Array(dim*dim*4);renderer.setRenderTarget(target,face,level);
 gl.readPixels(0,0,dim,dim,gl.RGBA,gl.HALF_FLOAT,pixels);const error=gl.getError();if(error)throw Error('HDR readback '+error);
 for(const value of pixels)data.push(value);
}
window.result={size,levels,data};`,resolveDir:path.resolve(root,'engine'),loader:'js'},bundle:true,format:'esm',outfile:path.join(root,'engine/shots/env-worker.js')});
await fs.writeFile(path.join(root,'engine/shots/env.html'),'<!doctype html><script type="module" src="./env-worker.js"></script>');
const srv=await server(),b=await browser();try{
  const page=await b.newPage();page.on('pageerror',e=>console.error('WORKER',e.message));page.on('console',m=>{if(m.type()==='error')console.error(m.text())});await page.goto(srv.url.replace('/assets/index.html','/engine/shots/env.html'));await page.waitForFunction(()=>window.result,{timeout:30000});const result=await page.evaluate(()=>window.result);
  const header=Buffer.alloc(16);header.write('P3EN');header.writeUInt32LE(result.size,4);header.writeUInt32LE(result.levels,8);header.writeUInt32LE(2,12);const pixels=new Uint16Array(result.data);
  if(!pixels.some(n=>n>0))throw Error('PMREM readback is empty');
  await fs.writeFile(path.join(root,'assets/environment.bin'),Buffer.concat([header,Buffer.from(pixels.buffer)]));console.log('PMREM',result.size,result.levels,pixels.byteLength,'bytes');
}finally{await b.close();await srv.close()}
