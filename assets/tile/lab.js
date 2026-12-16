// Developer world uses the standalone HTML's initial scene, camera and walker rig.
(()=>{
  trail.at=1;
  restore(trail.list[1].state);
  changeCamera(2);
  document.body.classList.add('play');
  $('panel').hidden=true;
  traveller.visible=false;
  follow=false;
  const walkers=new Map(), colors=[0x996339,0x275e96,0x893849,0x247462,0xc58853,0x283854,0xe2e7dd,0x655677];
  const layer=document.createElement('div');
  layer.setAttribute('data-yoran-npcs','');
  layer.style.cssText='position:fixed;inset:0;pointer-events:none;overflow:hidden;z-index:3';
  document.body.append(layer);
  let paused=false,lastRevision;
  let focus='',lastWidth=0,lastHeight=0;
  const look=new V();
  // Only the standalone pond rehearsal sends a self walker.
  const held=new Set(), arrows=['w','a','s','d','arrowup','arrowleft','arrowdown','arrowright'];
  let stickX=0,stickZ=0,stickId=null,nearKey='';
  const pad=document.createElement('div'), knob=document.createElement('div');
  pad.style.cssText='display:none;position:fixed;left:18px;bottom:15px;width:88px;height:88px;border:1px solid #ffffff9c;border-radius:50%;touch-action:none;user-select:none;background:#152e3959;z-index:9';
  knob.style.cssText='position:absolute;left:26px;top:26px;width:36px;height:36px;border-radius:50%;background:#ffffffce;box-shadow:0 2px 5px #13242940;pointer-events:none';
  pad.style.pointerEvents='auto';pad.append(knob);layer.append(pad);
  function releasePad(){
    stickX=stickZ=0;stickId=null;knob.style.transform='';
  }
  function tilt(e){
    if(stickId!==e.pointerId)return;
    const r=pad.getBoundingClientRect(),x=e.clientX-r.left-r.width/2,z=e.clientY-r.top-r.height/2;
    const scale=Math.max(29,Math.hypot(x,z));
    stickX=x/scale;stickZ=z/scale;
    knob.style.transform='translate('+stickX*29+'px,'+stickZ*29+'px)';
  }
  pad.onpointerdown=e=>{
    if(stickId!==null)return;
    e.preventDefault();stickId=e.pointerId;pad.setPointerCapture(stickId);tilt(e);
  };
  pad.onpointermove=tilt;
  pad.onlostpointercapture=pad.onpointercancel=pad.onpointerup=e=>{if(e.pointerId===stickId)releasePad()};
  for(const type of ['keydown','keyup'])addEventListener(type,e=>{
    const k=e.key.toLowerCase();
    if(!walkers.has('self')||!arrows.includes(k)||e.ctrlKey||e.metaKey||e.altKey)return;
    e.preventDefault();e.stopImmediatePropagation();
    if(type==='keydown')held.add(k);else held.delete(k);
  },true);
  addEventListener('blur',()=>{held.clear();releasePad()});
  function drive(w,dt){
    if(paused)return;
    const press=(a,b)=>Number(held.has(a)||held.has(b));
    const x=stickX+press('d','arrowright')-press('a','arrowleft')+(w.goal.dx||0);
    const z=stickZ+press('s','arrowdown')-press('w','arrowup')+(w.goal.dz||0);
    const len=Math.hypot(x,z);
    if(len<.08)return;
    const step=dt*11/Math.max(1,len);
    const valid=(a,b)=>{
      if(a< -50||a> -9||b<13||b>43||(a> -16&&b<29))return false;
      if(a< -31&&a> -44&&b<16)return false;
      for(const other of walkers.values()){
        if(other!==w&&Math.hypot(a-other.x,b-other.z)<2.3&&
            Math.hypot(a-other.x,b-other.z)<Math.hypot(w.x-other.x,w.z-other.z))return false;
      }
      return true;
    };
    const nx=w.x+(x*Math.cos(yaw)+z*Math.sin(yaw))*step;
    const nz=w.z+(z*Math.cos(yaw)-x*Math.sin(yaw))*step;
    if(valid(nx,w.z))w.x=nx;
    if(valid(w.x,nz))w.z=nz;
  }
  function proximity(self){
    // Separate entry and exit distances to avoid toggling at the boundary.
    const previous=nearKey ? nearKey.split(',') : [];
    const close=[...walkers.values()].filter(w=>w!==self&&
      Math.hypot(w.x-self.x,w.z-self.z)<=(previous.includes(w.goal.id)?10:9));
    if(close.length===previous.length&&close.every(w=>previous.includes(w.goal.id)))return;
    const ids=close.sort((a,b)=>Math.hypot(a.x-self.x,a.z-self.z)-Math.hypot(b.x-self.x,b.z-self.z)).map(w=>w.goal.id).join(',');
    nearKey=ids;
    if(parent!==window)parent.postMessage('npc-range:'+ids,location.origin);
    else window.NpcRange?.postMessage(ids);
  }
  function inspect(id){
    if(id==='self')return;
    if(parent!==window)parent.postMessage('npc-inspect:'+id,location.origin);
    else window.NpcInspect?.postMessage(id);
  }
  const picker=new T.Raycaster();
  addEventListener('pointerdown',event=>{
    if(event.button!==0||pad.contains(event.target))return;
    const tag=event.target.closest('[data-actor]');
    if(tag){inspect(tag.dataset.actor);return;}
    const point=new T.Vector2(event.clientX/innerWidth*2-1,1-event.clientY/innerHeight*2);
    picker.setFromCamera(point,cam);
    const hits=picker.intersectObjects([...walkers.values()].map(w=>w.group),true);
    if(hits.length){
      let obj=hits[0].object;
      while(obj&&!obj.userData.npcId)obj=obj.parent;
      if(obj){inspect(obj.userData.npcId);return;}
    }
    // Give small walkers a finger-sized target even at overview zoom.
    let closest=23,selected=null;
    for(const w of walkers.values()){
      look.set(w.x,w.group.position.y+4.5,w.z).project(cam);
      const d=Math.hypot((look.x-point.x)*innerWidth/2,(look.y-point.y)*innerHeight/2);
      if(d<closest){closest=d;selected=w.goal.id;}
    }
    if(selected)inspect(selected);
  },true);
  function setup(person){
    const group=new T.Group(),shadow=shade.clone();
    shadow.scale.set(2,1.2,1);shadow.position.y=.15;
    group.add(shadow);S.add(group);
    const tag=document.createElement('div');
    tag.style.cssText='position:absolute;left:0;top:0;white-space:nowrap;background:transparent;color:#fff;padding:5px 9px;font:600 13px system-ui;text-shadow:0 1px 2px #10281f,0 0 3px #10281fc0;text-align:center';
    group.userData.npcId=person.id;
    tag.dataset.actor=person.id;
    tag.style.pointerEvents='auto';tag.style.cursor='pointer';
    layer.append(tag);
    const walk=makeWalker(group,person.id==='self'?0xf1e6cc:colors[Number(person.id)-1]);
    const rig=group.children.at(-1);
    return {group,tag,walk,rig,shadow,x:person.x,z:person.z,phase:0};
  }
  // Match the story renderer: 136 px text, 10 x 7 padding, white tail.
  const style=document.createElement('style');
  style.textContent=`
    .lab-speech {position:absolute;left:0;top:0;z-index:5;pointer-events:auto;cursor:pointer;
      max-width:136px;width:max-content;box-sizing:content-box;padding:7px 10px;
      border-radius:10px;color:#22262b;background:rgba(255,255,255,.97);
      box-shadow:0 2px 7px #0003;font:600 12px/1.3 system-ui;
      white-space:pre-wrap;overflow-wrap:anywhere;opacity:0;}
    .lab-speech:after{content:"";position:absolute;top:calc(100% - .5px);
      left:var(--tail,50%);transform:translateX(-50%);border:5px solid transparent;
      border-top:7px solid rgba(255,255,255,.97);}
  `;
  document.head.append(style);
  const segmenter=typeof Intl.Segmenter==='function'?new Intl.Segmenter('zh',{granularity:'grapheme'}):null;
  function enqueue(w,p,revision,manual){
    if(!p.pages?.length||w.lastSpeech===revision)return;
    w.lastSpeech=revision;
    w.lines??=[];
    for(const page of p.pages){
      const chars=segmenter?Array.from(segmenter.segment(page),v=>v.segment):Array.from(page);
      w.lines.push({chars,target:p.target,ms:p.pageMs||6000,manual});
    }
  }
  function showSpeech(w,x,y,occupied,now){
    if(!w.line && w.lines?.length){
      const bubble=document.createElement('div');
      bubble.className='lab-speech';
      bubble.dataset.actor=w.goal.id;
      layer.append(bubble);
      const line=w.lines.shift();
      // Measure the final page once so typing doesn't shift the bubble.
      bubble.textContent=line.chars.join('');
      const width=bubble.offsetWidth,height=bubble.offsetHeight;
      bubble.style.width=(width-20)+'px';
      bubble.style.height=(height-14)+'px';
      bubble.textContent='';
      w.line={...line,bubble,width,height,age:0,last:now,shown:0};
    }
    const line=w.line;
    if(!line)return;
    if(!paused||line.manual)line.age+=Math.max(0,now-line.last);
    line.last=now;
    const {age,ms,chars,bubble,width,height}=line;
    if(age>=ms){bubble.remove();w.line=null;return;}
    const count=Math.min(chars.length,1+Math.floor(age/Math.min(90,(ms-2400)/chars.length)));
    if(count!==line.shown){
      bubble.textContent=chars.slice(0,count).join('');
      line.shown=count;
    }
    const alpha=Math.min(1,age/180,(ms-age)/200);
    const left=Math.max(5,Math.min(innerWidth-width-5,x-width/2));
    let top=y-height-w.tag.offsetHeight-11;
    for(const box of occupied){
      if(left<box.right+4&&left+width>box.left-4&&top<box.bottom+5&&top+height>box.top-5){
        top=box.top-height-7;
      }
    }
    top=Math.max(4,top);
    occupied.push({top,left,right:left+width,bottom:top+height});
    bubble.style.setProperty('--tail',Math.max(12,Math.min(width-12,x-left))+'px');
    bubble.style.opacity=String(alpha);
    bubble.style.transform='translate('+left+'px,'+(top+(1-alpha)*4)+'px)';
  }
  let rehearsal=false;
  const expired=new Set();
  function removeWalker(id){
    const w=walkers.get(id);
    if(!w)return;
    clearTimeout(w.cleanup);
    w.line?.bubble.remove();w.tag.remove();S.remove(w.group);
    const resources=new Set();
    w.rig.traverse(o=>{if(o.isMesh){resources.add(o.geometry);resources.add(o.material);}});
    resources.forEach(r=>r.dispose());
    walkers.delete(id);
  }
  const bags=new Map();
  const cloth=new T.MeshStandardMaterial({color:0xbb753a,roughness:.9});
  const band=new T.MeshStandardMaterial({color:0xffda87,emissive:0x634625});
  const pouchShape=new T.SphereGeometry(1,12,8),rim=new T.TorusGeometry(.5,.1,6,14);
  function syncLoot(loot){
    for(const [id,b] of bags)if(!loot.some(d=>d.id===id)){
      S.remove(b.group);b.label.remove();bags.delete(id);
    }
    for(const d of loot){
      if(!bags.has(d.id)){
        const group=new T.Group(),pouch=new T.Mesh(pouchShape,cloth),tie=new T.Mesh(rim,band);
        pouch.scale.set(1.08,1.2,.84);pouch.position.y=1.1;pouch.castShadow=true;
        tie.rotation.x=Math.PI/2;tie.position.y=2.14;
        group.add(pouch,tie);S.add(group);
        const label=document.createElement('span');
        label.style.cssText='position:absolute;top:0;left:0;color:#ffe4a0;font:600 12px system-ui;white-space:nowrap;text-shadow:0 1px 3px #301900,0 0 3px #503419';
        layer.append(label);bags.set(d.id,{group,label});
      }
      const b=bags.get(d.id);
      b.group.position.set(d.x,terrainY(d.x,d.z),d.z);
      b.label.textContent=d.owner+'的遗物';
    }
  }
  window.setNpcLab=(people,selected,freeze=false,revision,loot=[])=>{
    if(people.length)rehearsal=Object.hasOwn(people[0],'resting');
    pad.style.display=people.some(p=>p.id==='self')?'block':'none';
    if(freeze){held.clear();releasePad()}
    syncLoot(loot);
    const manual=freeze&&(paused||lastRevision===undefined)&&revision!==lastRevision;
    if(revision<lastRevision){
      for(const w of walkers.values()){
        w.line?.bubble.remove();w.lines=[];w.line=null;w.lastSpeech=null;
      }
    }
    lastRevision=revision;
    paused=freeze;
    focus=selected;
    for(const id of walkers.keys())if(!people.some(p=>p.id===id))removeWalker(id);
    for(const p of people){
      if(!p.dead)expired.delete(p.id);
      if(p.dead&&(expired.has(p.id)||p.corpse_ms<=0)){removeWalker(p.id);continue;}
      if(walkers.get(p.id)?.cleanup&&!p.dead)removeWalker(p.id);
      if(!walkers.has(p.id)) walkers.set(p.id,setup(p));
      const w=walkers.get(p.id);
      if(p.dead){
        w.line?.bubble.remove();w.line=null;w.lines=[];w.route=[];
        w.x=p.x;w.z=p.z;
        w.cleanup??=setTimeout(()=>{expired.add(p.id);removeWalker(p.id);},p.corpse_ms);
      }else if(p.id==='self'){
        if(!w.goal||w.goal.session!==p.session){w.x=p.x;w.z=p.z;nearKey='';held.clear();releasePad()}
        w.route=[];w.lastFrame=performance.now();
      }else if(!w.goal||manual||revision<w.revision){
        w.x=p.x;w.z=p.z;w.route=[];w.lastFrame=performance.now();
      }else if(revision!==w.revision && (p.x!==w.goal.x || p.z!==w.goal.z || p.path?.length)){
        // Preserve the previous leg across network jitter, but never replay a
        // route merely because a name was tapped or the camera changed.
        const points=p.path?.length?p.path:[[p.x,p.z]];
        w.route.push(...points);
        let x=w.x,z=w.z,length=0;
        for(const [nx,nz] of w.route){length+=Math.hypot(nx-x,nz-z);x=nx;z=nz;}
        w.speed=length/Math.max(.1,(p.travel_ms||3000)/1000);
      }
      w.goal=p;w.revision=revision;
      if(rehearsal){
        if(!w.tag.dataset.styled)w.tag.style.cssText+=';text-align:center;white-space:pre;line-height:1.45;font-size:12px;text-shadow:0 1px 3px #121e1b,0 0 5px #132f29';
        w.tag.dataset.styled='true';
        const label=(p.status?p.status+'\n':'')+p.name;
        if(w.tag.textContent!==label)w.tag.textContent=label;
      }else w.tag.textContent=p.name+(p.dead?' · 已故':'');
      w.tag.style.color=p.id===focus?'#9bffd4':'white';
      w.tag.style.zIndex=p.id===focus?'2':'1';
      enqueue(w,p,p.speechId??revision,manual);
    }
  };
  window.updateNpcLab=dt=>{
    const current=walkers.get(focus);
    if(walkers.has('self'))yaw=0;
    if(innerWidth!==lastWidth||innerHeight!==lastHeight){
      lastWidth=innerWidth;lastHeight=innerHeight;
      yaw=0;pitch=.56;target.set(-30,6,27);view();
    }
    const smooth=1-Math.exp(-5*dt);
    const framing=rehearsal?Math.max(38,45*innerHeight/innerWidth):Math.max(48,65*innerHeight/innerWidth);
    dist+=((current?(rehearsal?32:36):framing)-dist)*smooth;
    target.x+=((current?current.x:rehearsal?-25:-30)-target.x)*smooth;target.z+=((current?current.z:27)-target.z)*smooth;view();
    const sx=px,sz=pz,ss=stridePhase,occupied=[],now=performance.now();
    for(const b of bags.values()){
      look.copy(b.group.position);look.y+=2.6;look.project(cam);
      b.label.style.transform='translate('+(look.x+1)*innerWidth/2+'px,'+(1-look.y)*innerHeight/2+'px) translate(-50%,-100%)';
    }
    const facing=new Map();
    for(const w of walkers.values()){
      const partner=walkers.get((w.line||w.lines?.[0])?.target);
      if(partner&&!partner.goal.dead&&!w.goal.dead&&partner!==w){
        facing.set(w,partner);
        if(!facing.has(partner))facing.set(partner,w);
      }
    }
    for(const w of walkers.values()){
      const ox=w.x,oz=w.z;
      if(w.goal.id==='self')drive(w,dt);
      let budget=paused?0:Math.min(.2,(now-w.lastFrame)/1000)*(w.speed||0);
      w.lastFrame=now;
      while(w.route.length){
        const [tx,tz]=w.route[0],dx=tx-w.x,dz=tz-w.z,d=Math.hypot(dx,dz);
        if(d>budget){
          w.x+=dx*budget/d;w.z+=dz*budget/d;
          break;
        }
        w.x=tx;w.z=tz;budget-=d;w.route.shift();
      }
      px=w.x;pz=w.z;stridePhase=w.phase;
      const h=terrainY(px,pz);
      w.group.position.set(px,h,pz);
      const partner=facing.get(w);
      if(w.goal.dead){
        const side=px>-24?-1:1;
        w.rig.rotation.set(0,0,-side*Math.PI/2);
        w.rig.position.y=.84;
        w.shadow.scale.set(5,1.25,1);w.shadow.position.x=side*4;
      }else{
        const walking=Math.hypot(px-ox,pz-oz)>.001;
        w.rest=(w.rest||0)+((w.goal.resting&&!walking?1:0)-(w.rest||0))*(1-Math.exp(-5*dt));
        w.walk(px,pz,walking,px-ox,pz-oz,h,false,w.rest);
        if(partner){
          const desired=Math.atan2(partner.x-px,partner.z-pz);
          const angle=desired-(w.heading??w.rig.rotation.y);
          w.rig.rotation.y=(w.heading??w.rig.rotation.y)+Math.atan2(Math.sin(angle),Math.cos(angle))*(1-Math.exp(-14*dt));
        }
        w.heading=w.rig.rotation.y;
      }
      w.phase=stridePhase;
      look.set(px,h+(w.goal.dead?2:9.8-1.9*(w.rest||0)),pz).project(cam);
      const x=(look.x+1)*innerWidth/2,y=(1-look.y)*innerHeight/2;
      showSpeech(w,x,y,occupied,now);
      w.tag.style.transform='translate('+x+'px,'+y+'px) translate(-50%,-100%)';
    }
    if(walkers.has('self'))proximity(walkers.get('self'));
    px=sx;pz=sz;stridePhase=ss;
  };
  // Render from the actor position, independent of the observer camera or DOM.
  const size=320,visionCanvas=document.createElement('canvas');
  visionCanvas.width=visionCanvas.height=size;
  const eye=new T.OrthographicCamera(-12,12,12,-12,.1,160);
  let buffer;
  window.npcVision=id=>{
    const self=walkers.get(id);
    if(!self||self.goal.dead)return null;
    const old=R.getRenderTarget(),visible=[];
    const {x,z}=self.goal;
    eye.position.set(x,terrainY(x,z)+80,z+13);
    eye.up.set(0,0,-1);eye.lookAt(x,terrainY(x,z),z);eye.updateMatrixWorld();
    const pixels=new Uint8Array(size*size*4);
    try{
      buffer??=new T.WebGLRenderTarget(size,size,{colorSpace:T.SRGBColorSpace});
      for(const w of walkers.values()){
        visible.push([w,w.group.visible]);
        w.group.visible=Math.hypot(x-w.goal.x,z-w.goal.z)<=9;
      }
      for(const b of bags.values()){
        const p=b.group.position;
        visible.push([b,b.group.visible]);
        b.group.visible=Math.hypot(p.x-x,p.z-z)<=9;
      }
      R.setRenderTarget(buffer);R.render(S,eye);
      R.readRenderTargetPixels(buffer,0,0,size,size,pixels);
    }finally{
      R.setRenderTarget(old);
      for(const [w,flag] of visible)w.group.visible=flag;
    }
    const ctx=visionCanvas.getContext('2d'),img=ctx.createImageData(size,size);
    for(let i=0;i<size;i++)img.data.set(pixels.subarray(i*size*4,(i+1)*size*4),(size-1-i)*size*4);
    ctx.putImageData(img,0,0);
    ctx.font='bold 17px sans-serif';ctx.textAlign='center';
    for(const w of walkers.values()){
      if(Math.hypot(x-w.goal.x,z-w.goal.z)>9)continue;
      const p=w.group.position.clone().project(eye);
      const u=(1+p.x)*size/2,v=(1-p.y)*size/2;
      ctx.fillStyle=w===self?'#08745b':'#263247';
      ctx.beginPath();ctx.arc(u,v+10,11,0,2*Math.PI);ctx.fill();
      ctx.fillStyle='white';ctx.fillText(w.goal.id,u,v+16);
    }
    return visionCanvas.toDataURL('image/jpeg',.82);
  };
  const shots=[];
  function renderNext(){
    const {id,serial}=shots.shift();
    let jpeg=null;
    try{jpeg=window.npcVision(id);}catch{}
    parent.postMessage('npc-view:'+serial+':'+(jpeg||''),location.origin);
    if(shots.length)requestAnimationFrame(renderNext);
  }
  if(parent!==window){
    addEventListener('message',e=>{
      if(e.origin!==location.origin||e.source!==parent||typeof e.data!=='string')return;
      const data=JSON.parse(e.data);
      if(data.type==='npc-view'&&shots.push(data)===1)requestAnimationFrame(renderNext);
      if(data.type==='npc-lab')window.setNpcLab(data.people,data.focus,data.paused,data.revision,data.loot);
    });
    parent.postMessage('npc-lab-ready',location.origin);
  }
})();
