import * as T from 'three';
import {state,value,icon,COLORS} from './state.js';

const intersects=(a,b,pad=0)=>a.x<b.x+b.w+pad&&a.x+a.w+pad>b.x&&a.y<b.y+b.h+pad&&a.y+a.h+pad>b.y;
function projectedBox(box,camera,width,height){
  let x=Infinity,y=Infinity,right=-Infinity,bottom=-Infinity,behind=false;
  for(const xx of [box.min.x,box.max.x])for(const yy of [box.min.y,box.max.y])for(const zz of [box.min.z,box.max.z]){
    const v=new T.Vector3(xx,yy,zz).applyMatrix4(camera.matrixWorldInverse);if(v.z>-.1)behind=true;
    const p=v.applyMatrix4(camera.projectionMatrix),px=(p.x*.5+.5)*width,py=(.5-p.y*.5)*height;
    x=Math.min(x,px);y=Math.min(y,py);right=Math.max(right,px);bottom=Math.max(bottom,py);
  }
  return {x,y,w:right-x,h:bottom-y,behind};
}
export class Labels{
  constructor(){this.layer=document.querySelector('#labels');this.items=[];this.coverage=0}
  clear(){this.layer.replaceChildren();this.items=[]}
  add(record){
    if(!record.node.tag)return;
    const el=document.createElement('div'),lead=document.createElement('div'),tag=document.createElement('span'),mark=document.createElement('span'),text=document.createElement('span'),val=document.createElement('span');
    el.className='nameplate';lead.className='leader';tag.className='tag';text.className='tagtext';val.className='value';text.textContent=record.node.tag;
    tag.append(mark,text);el.append(tag,val);this.layer.append(lead,el);
    this.items.push({record,el,lead,mark,val,state:null,shown:false,hold:0,offset:0});
  }
  update(camera,width,height,selection,scale=1,insets={}){
    const selected=selection instanceof Set?selection:new Set(selection?[selection]:[]),now=performance.now(),boxes=[];
    const priority=i=>selected.has(i.record.node.id)?1000:state(i.record.node,i.record.live)==='fault'?900:state(i.record.node,i.record.live)==='moving'?800:i.record.node.kind==='tank'?400:100;
    // A box that reaches behind the camera or covers the view says nothing about where a label may stand.
    const own=new Map(),obstacles=this.items.map(i=>{
      const r=i.record,b=r.bounds.clone();
      if(['valve','pump','sensor'].includes(r.node.kind)){
        const c=b.getCenter(new T.Vector3()),half=r.node.kind==='pump'?.52:r.node.kind==='sensor'?.25:.52;
        b.min.set(c.x-half,b.max.y-.65,c.z-half);b.max.x=c.x+half;b.max.z=c.z+half;
      }
      const head=projectedBox(b,camera,width,height);own.set(i,head);return head;
    }).filter(o=>!o.behind&&o.w*o.h<width*height*.18);
    const budget=Math.max(1,width-(insets.left||0)-(insets.right||0))*Math.max(1,height-(insets.top||0)-(insets.bottom||0))*.07;
    let area=0;
    this.items.sort((a,b)=>priority(b)-priority(a)||a.record.node.id.localeCompare(b.record.node.id));
    for(const i of this.items){
      const r=i.record,n=r.node,s=state(n,r.live),isSelected=selected.has(n.id),passive=['tank','filter','exchanger','terminal'].includes(n.kind);
      const marker=!passive&&(n.kind!=='sensor'||['warning','fault','offline'].includes(s));
      const markState=marker?s==='moving'&&r.live.motion==='closing'?'closing':s:'';
      if(i.state!==markState){i.mark.innerHTML=marker?icon(s,r.live):'';i.mark.hidden=!marker;i.el.style.setProperty('--state',COLORS[s]);i.state=markState}
      const world=new T.Vector3(n.x/40,r.bounds.max.y+.07,n.y/40),p=world.clone().project(camera),isClose=projectedBox(r.bounds,camera,width,height).h>125;
      const showValue=n.kind==='tank'||n.kind==='sensor'||isSelected||isClose;
      let v=showValue?value(n,r.live):'';
      if(n.kind==='tank')v=r.live?.online!==false&&Number.isFinite(r.live?.value)?Math.round(r.live.value*100)+'%':'—';
      if(passive&&n.kind!=='tank')v='';
      if(i.val.textContent!==v)i.val.textContent=v;
      i.val.hidden=!v;i.el.className=`nameplate${isSelected?' selected':''}`;
      const font=(isSelected?12.5:11)*scale,h=20*scale;
      // The browser measures the text, once per change: an estimate let values touch the border.
      const key=`${v}|${font}|${marker}|${document.fonts.status}`;
      if(i.key!==key){i.el.hidden=false;i.el.style.height=h+'px';i.el.style.width='max-content';i.w=Math.ceil(i.el.offsetWidth)+1;i.el.style.width=i.w+'px';i.key=key}
      const w=i.w;
      const bb=projectedBox(r.bounds,camera,width,height),x=(p.x*.5+.5)*width,y=Math.min(bb.y,own.get(i).y);
      const candidates=[i.offset,0,1,2,3,4,5,6,7].filter((v,k,a)=>a.indexOf(v)===k);
      let chosen=null;
      // A fault or the operator's own pick is always named, over other equipment if there is no free place.
      const must=isSelected||s==='fault';
      for(const strict of must?[true,false]:[true]){if(chosen)break;for(const c of candidates){
        const dx=[-w/2,-w-12,12,-w/2,-w-26,26,-w/2,-w/2][c],dy=[-h-5,-h-5,-h-5,-h-28,-h-25,-h-25,-h-49,-h-70][c];
        const b={x:x+dx,y:y+dy,w,h};
        // What the operator picked keeps its name on screen even when the device fills the view.
        if(must&&p.z<1&&x>0&&x<width){b.x=Math.max((insets.left||0)+6,Math.min(b.x,width-(insets.right||0)-w-6));b.y=Math.max((insets.top||0)+6,b.y)}
        if(p.z>1||p.z< -1||b.x<(insets.left||0)+4||b.y<(insets.top||0)+4||b.x+w>width-(insets.right||0)-4||b.y+h>height-(insets.bottom||0)-4)continue;
        if(boxes.some(o=>intersects(b,o,3))||strict&&obstacles.some(o=>(o!==own.get(i)||!isSelected)&&intersects(b,o,2)))continue;
        if(area+w*h>budget&&!must)continue;
        chosen={...b,c};break;
      }}
      if(!chosen){i.el.hidden=i.lead.hidden=true;i.shown=false;i.hold=now+180;continue}
      if(!i.shown&&now<i.hold&&priority(i)<800){i.el.hidden=i.lead.hidden=true;continue}
      boxes.push(chosen);area+=w*h;i.shown=true;i.offset=chosen.c;i.el.hidden=i.lead.hidden=false;
      i.el.style.transform=`translate(${chosen.x.toFixed(1)}px,${chosen.y.toFixed(1)}px)`;
      const tx=Math.max(chosen.x,Math.min(chosen.x+w,x)),ty=chosen.y+h,dx=tx-x,dy=ty-y;
      i.lead.style.width=Math.hypot(dx,dy)+'px';i.lead.style.transform=`translate(${x}px,${y}px) rotate(${Math.atan2(dy,dx)}rad)`;
    }
    this.coverage=area/(width*height);
  }
}
