// Quick look: node tools/look.mjs hero|top|water|sink|<node id> ...
import path from 'node:path';
import {server,browser,fixture,pageFor,load,send,root} from './shot.mjs';
const srv=await server(),b=await browser();
try{
  const page=await pageFor(b,srv.url,{width:1190,height:850}),design=await fixture('demo'),running=await fixture('live_running');
  await load(page,design,running,{textScale:1.17});
  for(const what of process.argv.slice(2)){
    if(what==='hero')await send(page,{type:'fit'});
    else if(what==='top')await send(page,{type:'view',preset:'top'});
    else await send(page,{type:'select',id:what,focus:true});
    await page.waitForTimeout(900);
    await page.screenshot({path:path.join(root,'engine/shots','look-'+what+'.png')});
    if(what!=='hero'&&what!=='top')await send(page,{type:'select',id:null});
    else if(what==='top')await send(page,{type:'view',preset:'home'});
  }
}finally{await b.close();await srv.close()}
