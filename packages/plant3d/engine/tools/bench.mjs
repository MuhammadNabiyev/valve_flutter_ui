import {server,browser,pageFor,fixture,load,send,large,root} from './shot.mjs';
import fs from 'node:fs/promises';
import path from 'node:path';
const percentile=(a,q)=>[...a].sort((a,b)=>a-b)[Math.min(a.length-1,Math.floor(a.length*q))]||0;
export async function benchmark(){
  const srv=await server(),b=await browser(),results={date:new Date().toISOString(),viewport:[1180,800],dpr:1.25};
  try{
    const cold=await b.newPage({viewport:{width:1180,height:800},deviceScaleFactor:1.25});
    await cold.addInitScript(({design,live})=>{window.chrome={webview:{addEventListener:(type,cb)=>{if(type==='message'){cb({data:{type:'init',quality:'auto'}});cb({data:{type:'design',...design}});cb({data:{type:'live',...live}})}},postMessage:m=>{if(m.type==='ready'&&!window.__coldReady)window.__coldReady={at:performance.now(),gpu:m.gpu}}}}},{design:await fixture('demo'),live:await fixture('live_running')});
    cold.on('pageerror',e=>console.error('COLD_PAGE_ERROR',e.message));cold.on('console',m=>{if(m.type()==='error'&&!m.text().includes('404'))console.error('COLD_BROWSER_ERROR',m.text())});
    await cold.goto(srv.url);try{await cold.waitForFunction(()=>window.__coldReady,{timeout:30000})}catch(e){console.error('COLD_STAGES',await cold.evaluate(()=>window.plant3d?.debug.timings));throw e}results.coldDemoReadyMs=await cold.evaluate(()=>window.__coldReady.at);results.coldDemoDeviceCount=await cold.evaluate(()=>window.plant3d.debug.records.length);results.startupStages=await cold.evaluate(()=>window.plant3d.debug.timings);await cold.close();
    if(process.argv.includes('--startup')){console.log(JSON.stringify(results,null,2));return results}
    const page=await pageFor(b,srv.url,{width:1180,height:800},1.25);
    results.gpu=await page.evaluate(()=>window.__messages.find(m=>m.type==='ready')?.gpu);
    results.emptyBootMs=await page.evaluate(()=>window.plant3d.debug.firstFrameMs);
    for(const name of ['demo','large']){
      const data=name==='demo'?{design:await fixture('demo'),live:await fixture('live_running')}:large();
      const start=performance.now();await load(page,data.design,data.live,{quality:'auto'});results[name]={designAndSettleMs:performance.now()-start};
      await page.evaluate(()=>{window.__benchStart=performance.now()});
      const before=await page.evaluate(()=>window.plant3d.debug.frames),t0=performance.now();
      await page.mouse.move(600,650);await page.mouse.down({button:'right'});
      for(let i=0;i<180;i++){await page.mouse.move(600+120*Math.sin(i*.045),650+35*Math.sin(i*.026));await page.waitForTimeout(16)}
      await page.evaluate(()=>{window.__orbitReleaseAt=performance.now()});await page.mouse.up({button:'right'});
      const elapsed=performance.now()-t0;
      const dataOut=await page.evaluate(()=>({frames:window.plant3d.debug.frames,drawCalls:window.plant3d.debug.drawCalls,triangles:window.plant3d.debug.triangles,quality:window.plant3d.debug.quality,renderDpr:window.plant3d.debug.renderDpr,samples:window.plant3d.debug.frameTimes.filter(f=>f.time>=window.__benchStart)}));
      const times=dataOut.samples.map(f=>f.renderMs),intervals=dataOut.samples.map(f=>f.intervalMs).filter(x=>x>0);
      results[name]={...results[name],orbitFps:(dataOut.frames-before)/(elapsed/1000),renderMedianMs:percentile(times,.5),renderP95Ms:percentile(times,.95),intervalMedianMs:percentile(intervals,.5),intervalP95Ms:percentile(intervals,.95),drawCalls:dataOut.drawCalls,triangles:dataOut.triangles,quality:dataOut.quality,renderDpr:dataOut.renderDpr};
      await page.waitForFunction(()=>window.plant3d.debug.frameTimes.some(f=>f.time>=window.__orbitReleaseAt&&f.renderDpr===devicePixelRatio),{timeout:2000});
      results[name].nativeRefineMs=await page.evaluate(()=>window.plant3d.debug.frameTimes.find(f=>f.time>=window.__orbitReleaseAt&&f.renderDpr===devicePixelRatio).completedAt-window.__orbitReleaseAt);
      await send(page,{type:'fit'});await page.waitForTimeout(600);
      await page.screenshot({path:path.join(root,`engine/shots/${name}-auto.png`)});
    }
    await load(page,await fixture('demo'),await fixture('live_running'),{quality:'auto'});await page.waitForTimeout(1400);
    const motionStart=await page.evaluate(()=>({frames:window.plant3d.debug.frames,time:performance.now()}));await page.waitForTimeout(1200);const motionEnd=await page.evaluate(()=>({frames:window.plant3d.debug.frames,time:performance.now(),dpr:window.plant3d.debug.renderDpr}));results.stationaryAnimation={fps:(motionEnd.frames-motionStart.frames)/((motionEnd.time-motionStart.time)/1000),renderDpr:motionEnd.dpr};
    await load(page,await fixture('demo'),await fixture('live_idle'),{quality:'auto',reducedMotion:false});await page.waitForTimeout(700);
    results.idleRenderDpr=await page.evaluate(()=>window.plant3d.debug.renderDpr);
    const before=await page.evaluate(()=>window.plant3d.debug.frames);await page.waitForTimeout(1200);results.idleFramesOver1200ms=(await page.evaluate(()=>window.plant3d.debug.frames))-before;
    await send(page,{type:'pause',on:true});const paused=await page.evaluate(()=>window.plant3d.debug.frames);await page.waitForTimeout(300);results.pausedFrames=(await page.evaluate(()=>window.plant3d.debug.frames))-paused;
    await fs.writeFile(path.join(root,'engine/shots/benchmark.json'),JSON.stringify(results,null,2));console.log(JSON.stringify(results,null,2));return results;
  }finally{await b.close();await srv.close()}
}
await benchmark();
