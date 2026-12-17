import fs from 'node:fs/promises';
import path from 'node:path';
import {server,browser,pageFor,load,send,fixture,root} from './shot.mjs';

const out=path.join(root,'stills'),manifest={frame:[336,318],valves:{columns:7,rows:3,positions:Array.from({length:21},(_,i)=>i/20)},pump:{columns:4,rows:3,angles:Array.from({length:12},(_,i)=>i*Math.PI/6)},icons:[192,192],files:[]};
// node tools/stills.mjs login: only that picture.
const onlyLogin=process.argv[2]==='login';
const srv=await server(),b=await browser();
await fs.mkdir(out,{recursive:true});
try{
  const page=await pageFor(b,srv.url+'?stills',{width:336,height:318});
  await page.waitForFunction(()=>window.plant3d.capture);
  const save=async(name,data)=>{const bytes=Buffer.from(data,'base64');await fs.writeFile(path.join(out,name+'.webp'),bytes);manifest.files.push({name:name+'.webp',bytes:bytes.length});console.log('STILL',name,bytes.length)};
  const design=(kind,style)=>({nodes:[{id:'device',kind,tag:'',title:'',x:0,y:0,w:160,h:160,turns:0,props:{style,drive:'direct',letters:'PT',role:style==='sink'?'sink':'source',sensorId:'level'}},...(kind==='tank'?[{id:'level',kind:'sensor',x:0,y:0,props:{}}]:[])],edges:[]});
  if(!onlyLogin){
  for(const style of ['gate','globe','butterfly','ball']){
    await load(page,design('valve',style),{devices:{device:{online:true,position:0}}},{quality:'high',reducedMotion:true});
    const camera=await page.evaluate(()=>window.plant3d.capture.setup({cols:7,rows:3,pipe:true}));manifest.valves[style]={camera};
    for(let i=0;i<21;i++)await page.evaluate(i=>window.plant3d.capture.frame({position:i/20,index:i,cols:7}),i);
    await save('valve_'+style,await page.evaluate(()=>window.plant3d.capture.data()));
    await save('valve_'+style+'_lamp',await page.evaluate(()=>window.plant3d.capture.lampMask()));
  }
  await load(page,design('pump'),{devices:{device:{online:true,running:false,speed:0}}},{quality:'high',reducedMotion:true});
  manifest.pump.camera=await page.evaluate(()=>window.plant3d.capture.setup({cols:4,rows:3}));
  for(let i=0;i<12;i++)await page.evaluate(i=>window.plant3d.capture.frame({angle:i*Math.PI/6,index:i,cols:4}),i);
  await save('pump',await page.evaluate(()=>window.plant3d.capture.data()));await save('pump_lamp',await page.evaluate(()=>window.plant3d.capture.lampMask()));
  for(const name of ['valve_gate','valve_globe','valve_butterfly','valve_ball','pump','tank','filter','exchanger','sensor','source','sink']){
    const kind=name.startsWith('valve_')?'valve':['source','sink'].includes(name)?'terminal':name,style=name.startsWith('valve_')?name.slice(6):name;
    await load(page,design(kind,style),{devices:{device:{online:true,position:.5,value:.72,valueText:'6.2 bar'},level:{online:true,value:.72}}},{quality:'high',reducedMotion:true});
    await page.evaluate(pipe=>window.plant3d.capture.setup({width:192,height:192,pipe}),kind==='valve');
    await page.evaluate(()=>window.plant3d.capture.frame({width:192,height:192}));await save('icon_'+name,await page.evaluate(()=>window.plant3d.capture.data()));
  }
  }
  await page.setViewportSize({width:2240,height:1320});
  // The sign-in picture shows a calm plant: no zone names cut by the frame, nothing in fault.
  const plant=await fixture('demo'),live=await fixture('live_running');
  for(const n of plant.nodes)if(n.kind==='zone')n.title='';
  for(const d of Object.values(live.devices))Object.assign(d,{fault:false,local:false,interlocked:false,warning:false,motion:'none',...(d.position!=null&&{position:1}),...(d.running!=null&&{running:true})});
  await load(page,plant,live,{quality:'high'});
  await save('login',await page.evaluate(()=>window.plant3d.capture.login()));
  if(page.__errors.length)throw Error(page.__errors.join('\n'));
  if(!onlyLogin)await fs.writeFile(path.join(out,'manifest.json'),JSON.stringify(manifest,null,2));
}finally{await b.close();await srv.close()}
