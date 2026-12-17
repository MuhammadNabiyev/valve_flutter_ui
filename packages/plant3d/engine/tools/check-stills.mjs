import fs from 'node:fs/promises';
import path from 'node:path';
import assert from 'node:assert/strict';
import {browser,root} from './shot.mjs';
const dir=path.join(root,'stills'),manifest=JSON.parse(await fs.readFile(path.join(dir,'manifest.json'),'utf8')),b=await browser(),results=[];
try{
  const page=await b.newPage({viewport:{width:1440,height:690}});
  await page.setContent('<body style="margin:0;background:#1e2526"><canvas width="1440" height="690"></canvas></body>');
  let preview=0;
  for(const entry of manifest.files){
    const name=entry.name,base64=(await fs.readFile(path.join(dir,name))).toString('base64');
    const result=await page.evaluate(async({name,base64,preview})=>{
      const image=new Image();image.src='data:image/webp;base64,'+base64;await image.decode();
      const c=document.createElement('canvas');c.width=image.width;c.height=image.height;const x=c.getContext('2d',{willReadFrequently:true});x.drawImage(image,0,0);
      const sheet=name.startsWith('valve_')&&!name.includes('_lamp')||name==='pump.webp',lamp=name.includes('_lamp'),cols=sheet?(name==='pump.webp'?4:7):1,rows=sheet?3:1,w=c.width/cols,h=c.height/rows,frames=[];
      for(let row=0;row<rows;row++)for(let col=0;col<cols;col++){
        const pixels=x.getImageData(col*w,row*h,w,h).data;let transparent=0,soft=0,opaque=0,nonWhite=0,minX=w,minY=h,maxX=-1,maxY=-1,hash=2166136261;
        for(let i=0;i<pixels.length;i+=4){const a=pixels[i+3],xx=(i/4)%w,yy=Math.floor(i/4/w);if(a===0)transparent++;if(a>0&&a<160)soft++;if(a>235){opaque++;if(pixels[i]<240||pixels[i+1]<240||pixels[i+2]<240)nonWhite++;minX=Math.min(minX,xx);maxX=Math.max(maxX,xx);minY=Math.min(minY,yy);maxY=Math.max(maxY,yy)}for(let k=0;k<4;k++)hash=Math.imul(hash^pixels[i+k],16777619)>>>0}
        frames.push({hash,transparent,soft,opaque,nonWhite,bounds:[minX,minY,maxX,maxY],fill:Math.max((maxX-minX+1)/w,(maxY-minY+1)/h)});
      }
      if(['valve_gate.webp','pump.webp','icon_tank.webp','icon_filter.webp','icon_exchanger.webp','icon_sensor.webp','icon_source.webp','icon_sink.webp'].includes(name)){
        const pc=document.querySelector('canvas'),p=pc.getContext('2d'),xx=(preview%4)*360,yy=Math.floor(preview/4)*345;p.fillStyle='#1e2526';p.fillRect(xx,yy,360,345);p.drawImage(image,sheet?(name==='pump.webp'?w:3*w):0,sheet?(name==='pump.webp'?h:h):0,w,h,xx+(360-w)/2,yy+12,w,h);p.fillStyle='#b7c2c1';p.font='13px sans-serif';p.fillText(name,xx+16,yy+333);
      }
      return {name,width:c.width,height:c.height,frames,uniqueFrames:new Set(frames.map(f=>f.hash)).size,lamp};
    },{name,base64,preview});
    if(['valve_gate.webp','pump.webp','icon_tank.webp','icon_filter.webp','icon_exchanger.webp','icon_sensor.webp','icon_source.webp','icon_sink.webp'].includes(name))preview++;
    if(name==='login.webp'){assert.equal(result.width,1920);assert.equal(result.height,1600);assert(entry.bytes<450000)}
    else{
      assert(result.frames.every(f=>f.transparent>100),'Transparent background: '+name);
      if(result.lamp)assert(result.frames.every(f=>f.nonWhite<Math.max(4,f.opaque*.01)),'White-only lamp mask: '+name);
      if(name.startsWith('valve_')&&!result.lamp){assert.equal(result.width,2352);assert.equal(result.height,954);assert.equal(result.uniqueFrames,21)}
      if(name==='pump.webp'){assert.equal(result.width,1344);assert.equal(result.height,954);assert(result.uniqueFrames>=8)}
      if(name.startsWith('icon_')){assert.equal(result.width,192);assert.equal(result.height,192)}
    }
    results.push(result);
  }
  await page.screenshot({path:path.join(root,'engine/shots/stills-review.png')});
  await fs.writeFile(path.join(root,'engine/shots/stills-verification.json'),JSON.stringify({files:results},null,2));
  console.log(JSON.stringify(results.map(r=>({name:r.name,size:[r.width,r.height],uniqueFrames:r.uniqueFrames,maxFill:Math.max(...r.frames.map(f=>f.fill))})),null,2));
}finally{await b.close()}
