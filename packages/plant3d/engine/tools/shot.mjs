import {createServer} from 'node:http';
import fs from 'node:fs/promises';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {chromium} from 'playwright-core';
export const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'../..');
export async function server(port=0){
  const types={'.html':'text/html; charset=utf-8','.js':'text/javascript; charset=utf-8','.css':'text/css; charset=utf-8','.json':'application/json; charset=utf-8','.hdr':'application/octet-stream','.glb':'model/gltf-binary','.ttf':'font/ttf','.jpg':'image/jpeg','.png':'image/png'};
  const server=createServer(async(req,res)=>{try{const url=new URL(req.url,'http://localhost');const p=url.pathname==='/'?'/assets/index.html':url.pathname;const file=path.resolve(root,'.'+decodeURIComponent(p));if(!file.startsWith(root+path.sep)||file.includes('node_modules')){res.writeHead(403).end();return}const data=await fs.readFile(file);res.writeHead(200,{'Content-Type':types[path.extname(file)]||'application/octet-stream','Cache-Control':'no-cache'});res.end(data)}catch{res.writeHead(404).end('Not found')}});
  await new Promise(r=>server.listen(port,'127.0.0.1',r));return {server,url:`http://127.0.0.1:${server.address().port}/assets/index.html`,close:()=>new Promise(r=>server.close(r))};
}
export async function browser(){return chromium.launch({headless:true,executablePath:process.env.PLANT3D_CHROMIUM||'C:/Users/AzComp/AppData/Local/ms-playwright/chromium-1243/chrome-win64/chrome.exe',args:['--use-angle=d3d11','--enable-gpu','--ignore-gpu-blocklist','--disable-background-timer-throttling','--disable-renderer-backgrounding']})}
export async function fixture(name){return JSON.parse(await fs.readFile(path.join(root,'fixtures',name+'.json'),'utf8'))}
export async function pageFor(b,url,size={width:1440,height:900},dpr=1){const page=await b.newPage({viewport:size,deviceScaleFactor:dpr});page.__errors=[];page.on('pageerror',e=>{page.__errors.push(e.message);console.error('PAGE_ERROR',e.message)});page.on('console',m=>{if(m.type()==='error'&& !m.text().includes('404')){page.__errors.push(m.text());console.error('BROWSER_ERROR',m.text())}});await page.addInitScript(()=>{window.__messages=[];window.chrome={webview:{postMessage:m=>window.__messages.push(m),addEventListener:()=>{}}}});await page.goto(url);await page.waitForFunction(()=>window.plant3d?.debug.firstFrameMs!=null,{timeout:30000});return page}
export async function send(page,message){await page.evaluate(m=>window.plant3d.send(m),message)}
export async function load(page,design,live,opts={}){await send(page,{type:'init',quality:'high',reducedMotion:false,...opts});await send(page,{type:'design',...design});await send(page,{type:'live',devices:null});if(live)await send(page,{type:'live',...live});await page.waitForTimeout(750)}
export function large(){const nodes=[],devices={};let id=0;for(let row=0;row<10;row++)for(let col=0;col<16;col++){const i=id++,kind=i<64?'valve':i<96?'pump':'sensor';const n={id:'d'+i,tag:(kind==='valve'?'KV':kind==='pump'?'P':'PT')+'-'+String(i+1).padStart(3,'0'),kind,x:100+col*130,y:100+row*150,turns:i%4,props:{style:['gate','globe','ball','butterfly'][i%4],drive:i%2?'vfd':'direct',letters:'PT'}};nodes.push(n);devices[n.id]={online:true,position:i%3?1:0,running:kind==='pump'&&i%2===0,speed:.7,value:.5,valueText:'5.0 bar'}}return {design:{nodes,edges:[]},live:{devices,flows:{}}}}
export function ugly(){const {design,live}=large();design.nodes=design.nodes.filter((_,i)=>i<12||(i>=64&&i<68)||(i>=96&&i<100));let seed=493;const rand=()=>{seed=(seed*16807)%2147483647;return seed/2147483647};for(const n of design.nodes){n.x=80+rand()*900;n.y=80+rand()*650;n.turns=Math.floor(rand()*4)}for(const [i,kind]of ['tank','filter','exchanger','terminal','mystery'].entries())design.nodes.push({id:'u'+i,kind,tag:'U-'+i,x:120+i*190,y:850,w:120,h:140,turns:i%4,props:{sensorId:'d96'}});design.nodes.push({id:'zone',kind:'zone',title:'Sınaq sahəsi',x:530,y:470,w:1060,h:940,props:{}});design.edges=[{id:'cross1',path:[[30,340],[1040,340]],medium:'water',width:1},{id:'cross2',path:[[550,20],[550,750]],medium:'oil',width:1.3},{id:'bad',path:[[0,null],[1,2]]}];live.flows={cross1:.7,cross2:.5};return {design,live}}
export function gateStudy(style='gate'){return {nodes:[{id:'study',kind:'valve',tag:'KV-101',title:'Giriş klapanı',x:160,y:160,turns:0,props:{style}}],edges:[{id:'left',medium:'water',width:1,path:[[30,160],[120,160]]},{id:'right',medium:'water',width:1,path:[[200,160],[310,160]]}],boundary:[[0,80],[340,80],[340,240],[0,240]]}}
export async function main(){
  const srv=await server(),b=await browser();try{
    const page=await pageFor(b,srv.url);const design=await fixture('demo'),running=await fixture('live_running'),idle=await fixture('live_idle');const out=path.join(root,'engine/shots');await fs.mkdir(out,{recursive:true});
    const arg=process.argv[2]||'all';
    const shot=async name=>{await page.screenshot({path:path.join(out,name+'.png')});console.log('SHOT',name)};
    if(arg.startsWith('round')){
      if(arg==='round1'||arg==='round4'){await load(page,gateStudy(),{devices:{study:{online:true,position:1,motion:'none'}},flows:{left:.8,right:.8}});await send(page,{type:'select',id:'study',focus:true});await page.waitForTimeout(600)}
      else await load(page,design,running);
      await shot(arg);return;
    }
    await load(page,design,running);await shot('hero');
    if(arg==='hero')return;
    await load(page,design,idle);await shot('idle');
    await send(page,{type:'view',preset:'top'});await page.waitForTimeout(600);await shot('top');
    await load(page,design,running);
    for(const kind of ['gate','globe','ball','butterfly','pump','tank','filter','sensor']){const node=design.nodes.find(n=>kind===n.kind||n.kind==='valve'&&n.props.style===kind);await send(page,{type:'select',id:node.id,focus:true});await page.waitForTimeout(650);await shot('focus-'+kind)}
    const fault=design.nodes.find(n=>running.devices[n.id]?.fault);await send(page,{type:'select',id:fault?.id||'kv101',focus:true});await page.waitForTimeout(600);await shot('fault');
    await send(page,{type:'live',live:null});await send(page,{type:'select',id:null});await send(page,{type:'fit'});await page.waitForTimeout(650);await shot('unknown');
    const u=ugly();await load(page,u.design,u.live);await shot('ugly');
    const l=large();await load(page,l.design,l.live);await shot('large');
    await page.setViewportSize({width:760,height:480});await load(page,design,running);await send(page,{type:'fit'});await page.waitForTimeout(600);await shot('small');
    console.log('GPU',await page.evaluate(()=>window.__messages.find(m=>m.type==='ready')?.gpu));
  }finally{await b.close();await srv.close()}
}
if(process.argv[1]&&path.resolve(process.argv[1])===fileURLToPath(import.meta.url))await main();
