// Installed after the bundled Tile document finishes loading.
(() => {
  const send = data => window.Yoran.postMessage(JSON.stringify(data));
  let current, active=false, scheduled=false, last=0, settings='', chunks=[], highDefinition=null;
  let baseImage=null,sourceReady=false, cameraDirty=false;
  const originalSetTerrainMap=setTerrainMap;
  setTerrainMap=function(map){
    originalSetTerrainMap(map);
    syncPaving();
    if(sourceReady && window.tileEditor && map?.img?.src)
      send({source:map.img.src});
  };
  // Keep the same projection correction while editing the original street.
  // Overhead, free orbit and replacement artwork use the unmodified UVs.
  function syncPaving(){
    const compensate=current?.[7] && baseImage && terrainMap?.img===baseImage && cameraMode===1;
    pavingRepeat.value=compensate ? 1/Math.max(.1,Math.sin(pitch)) : 1;
  }
  const originalView=view;
  view=function(){
    syncPaving();
    originalView();
  };
  const originalQuality=quality;
  const touch=!!window.navigator?.maxTouchPoints;
  window.tileTouch=touch;
  let level=0, slowFrames=0, fastFrames=0, lastResize=0, lastInteraction=0;
  // Use rendered intervals, not idle animation callbacks. Separate thresholds
  // and a cooldown avoid reallocating all render targets during a brief stall.
  function adaptQuality(t,elapsed){
    if(!touch||!highDefinition||elapsed<=0||elapsed>200||t-lastResize<1800)return;
    slowFrames=elapsed>39?slowFrames+1:Math.max(0,slowFrames-1);
    fastFrames=elapsed<24?fastFrames+1:0;
    const next=slowFrames>=12?Math.min(2,level+1):fastFrames>=90?Math.max(0,level-1):level;
    if(next===level)return;
    level=next;lastResize=t;slowFrames=fastFrames=0;
    quality();cam.clearViewOffset();cam.updateProjectionMatrix();
  }
  quality=function(){
    if(highDefinition!==true){originalQuality();return}
    canvas.style.imageRendering='auto';
    const ratio=touch
      ? Math.min(devicePixelRatio,[1.65,1.35,1.12][level],Math.sqrt([1150000,850000,620000][level]/(innerWidth*innerHeight)))
      : Math.min(Math.max(1.5,devicePixelRatio),2,Math.sqrt(6200000/(innerWidth*innerHeight)));
    R.setPixelRatio(ratio);onresize();
  };
  function setQuality(hd){
    if(highDefinition===hd)return;
    highDefinition=hd;
    crowdBudget=null;
    level=slowFrames=fastFrames=0;
    const size=touch?(hd?2048:1024):(hd?3072:1536);
    if(sun.shadow.mapSize.x!==size){
      sun.shadow.map?.dispose();sun.shadow.map=null;
      sun.shadow.mapSize.set(size,size);
    }
    $('quality').value=hd?'0':'2';
    if(hd&&!film)applyFilm(true);else quality();
    R.shadowMap.needsUpdate=true;mirrorKey='';
  }
  canvas.addEventListener('webglcontextlost',()=>send({error:'WebGL context lost'}));
  function heights() {
    const values=[];
    for(let j=0;j<=32;j++)for(let i=0;i<=64;i++){
      values.push(Math.round(terrainY((i/64-.5)*X*1.8,(j/32-.5)*Z*1.6)*100));
    }
    return values;
  }
  addEventListener("resize",()=>{if(highDefinition===true)quality();if(current&&!window.tileEditor)camera()});
  const npcLayer=document.createElement('div');
  npcLayer.setAttribute('data-yoran-npcs','');
  npcLayer.style.cssText='position:fixed;inset:0;pointer-events:none;overflow:hidden;z-index:1';
  document.body.appendChild(npcLayer);
  const shopLabel=document.createElement('div');
  shopLabel.style.cssText='position:absolute;left:0;top:0;display:none;padding:5px 10px;border:1px solid #fffa;border-radius:7px;background:rgba(12,22,27,.94);color:#fff;font:600 clamp(11px,2.1vh,13px) system-ui,sans-serif;letter-spacing:.5px;white-space:nowrap;box-shadow:0 3px 14px #0008;text-shadow:0 1px 2px #000;pointer-events:none;transform:translate(-50%,-100%)';
  npcLayer.appendChild(shopLabel);
  const shopOutlines=new Map();
  let lastDoor="",lastDoorX=0,lastDoorY=0;
  const doorPoint=new T.Vector3();
  function publishEntrance(door,index){
    if(!door && !lastDoor)return;
    let x=0,y=0;
    const o=placed[index],group=o&&models.children[index],art=o&&assets[o.id];
    if(door && group && art){
      // Project the visible facade in both camera modes, including rotated shops.
      group.updateWorldMatrix(true,false);
      const z=o.rot===2?-(o.depth??54)*.01:0;
      x=-Infinity;
      for(const side of [-.5,.5]){
        doorPoint.set(side,.36*art.H/art.W,z).applyMatrix4(group.matrixWorld).project(cam);
        if(doorPoint.x>x){x=doorPoint.x;y=doorPoint.y}
      }
      x=Math.round((1+x)*innerWidth/2);
      y=Math.round((1-y)*innerHeight/2);
    }
    if(door===lastDoor && x===lastDoorX && y===lastDoorY)return;
    lastDoor=door;lastDoorX=x;lastDoorY=y;
    send({layout:{doorContact:door,doorAnchor:door&&group&&art?[x/innerWidth,y/innerHeight]:null}});
  }
  function shopHighlight(){
    let selected=-1,best=Infinity,door="",doorIndex=-1,doorDistance=Infinity;
    for(let i=0;i<placed.length;i++){
      const o=placed[i];
      if(!o.sceneBuilding||o.closed)continue;
      const angle=(o.rot||0)*Math.PI/2;
      const u=(px-o.x)*Math.cos(angle)-(pz-o.z)*Math.sin(angle);
      const v=(pz-o.z)*Math.cos(angle)+(px-o.x)*Math.sin(angle);
      const box=buildingCollider(o);
      const dx=Math.max(0,Math.abs(u)-box.half);
      const dz=Math.max(0,v-box.front,box.back-v);
      // Use the same contact tolerance as the outline, on the front facade only.
      const approach=v-box.front;
      if(o.buildingSceneId && approach>=-.05 && approach<=.035 && Math.abs(u)<=box.half){
        const d=Math.hypot(u,approach);
        if(d<doorDistance){doorDistance=d;door=o.buildingSceneId;doorIndex=i}
      }
      const score=Math.hypot(dx,dz);
      // Same collider as blocked(), with only numerical tolerance.
      if(score>.035)continue;
      if(score<best){best=score;selected=i}
    }
    for(const [body,outline] of shopOutlines){
      if(body.parent!==models){
        outline.geometry.dispose();outline.material.dispose();shopOutlines.delete(body);
      }else outline.visible=body.userData.i===selected;
    }
    const o=placed[selected],body=o?models.children[selected]:null;
    if(window.tileEditor)door="";
    publishEntrance(door,doorIndex);
    if(!o||!body||window.tileEditor){shopLabel.style.display='none';return}
    if(!shopOutlines.has(body)){
      const a=assets[o.id],material=new T.ShaderMaterial({
        uniforms:{picture:{value:a.texture},texel:{value:new T.Vector2(1/a.W,1/a.H)}},
        transparent:true,depthWrite:false,depthTest:false,
        vertexShader:'varying vec2 uvp;void main(){uvp=uv;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}',
        fragmentShader:`
          uniform sampler2D picture;uniform vec2 texel;varying vec2 uvp;
          void main(){
            float center=texture2D(picture,uvp).a;
            float edge=0.;
            for(int i=0;i<12;i++){
              float angle=float(i)*.5235988;
              edge=max(edge,texture2D(picture,uvp+vec2(cos(angle),sin(angle))*texel*4.).a);
            }
            float outline=smoothstep(.1,.8,edge)*(1.-smoothstep(.1,.8,center));
            if(outline<.02)discard;
            // Only the lower half glows. Fade upward from the foundation.
            float lowerFade=1.-smoothstep(.08,.50,uvp.y);
            gl_FragColor=vec4(1.,1.,1.,outline*.98*lowerFade);
          }`
      });
      const mesh=new T.Mesh(board.clone(),material);
      const rear=o.rot===2;
      mesh.position.set(0,a.H/a.W/2,rear?-(o.depth??54)*.01-.003:.003);
      mesh.rotation.y=rear?Math.PI:0;mesh.scale.set(1,a.H/a.W,1);
      mesh.renderOrder=5000;mesh.userData.trim=true;
      body.add(mesh);shopOutlines.set(body,mesh);
    }
    const point=new T.Vector3(o.x,terrainY(o.x,o.z)+1.4,o.z+.5).project(cam);
    const x=(point.x+1)*innerWidth/2,y=(1-point.y)*innerHeight/2;
    shopLabel.textContent=o.name||'店铺';
    shopLabel.style.display='block';
    shopLabel.style.left=Math.max(85,Math.min(innerWidth-85,x))+'px';
    shopLabel.style.top=Math.max(65,Math.min(innerHeight-12,y-10))+'px';
  }
  const npcSprites=new Map(),staffSprites=new Map();
  function readyNpcs(){send({npcReady:[...npcSprites].filter(([,n])=>n.ready).map(([id])=>id)})}
  function syncNpcs(list=[],sprites=npcSprites){
    const notifyReady=()=>{if(sprites===npcSprites)readyNpcs()};
    const ids=new Set(list.map(n=>n.id));
    for(const [id,n] of sprites)if(!ids.has(id)){removeNpcShadow(n);n.img.remove();sprites.delete(id)}
    for(const spec of list){
      let n=sprites.get(spec.id);
      if(n&&n.url!==spec.url){removeNpcShadow(n);n.img.remove();sprites.delete(spec.id);n=null}
      if(!n){
        const img=document.createElement('img');
        n={img,url:spec.url,x:(spec.u-.5)*X*1.8,z:(spec.v-.5)*Z*1.6,ready:false};
        sprites.set(spec.id,n);
        img.style.cssText='position:absolute;left:0;top:0;max-width:none;transform-origin:50% 100%;will-change:transform;visibility:hidden';
        img.onload=()=>{if(sprites.get(spec.id)!==n)return;n.ready=true;n.settled=true;drawNpcs(0);notifyReady()};
        img.onerror=()=>{if(sprites.get(spec.id)!==n)return;n.ready=false;n.settled=true;notifyReady()};
        // Retry as a regular image if the CDN disallows anonymous canvas access.
        const failed=img.onerror;
        img.crossOrigin='anonymous';
        img.onerror=()=>{img.onerror=failed;img.removeAttribute('crossorigin');img.src=spec.url};
        npcLayer.appendChild(img);img.src=spec.url;
      }
      n.spec=spec;
    }
    notifyReady();
  }
  // Match Flutter's tile_portrait_height, including pose transitions and hit tests.
  const portraitHeight=8.9*1.05*1.38;
  const playLens=36;
  const npcPoint=new T.Vector3();
  function drawNpcs(dt){
    npcLayer.style.display=window.tileEditor?'none':'block';
    for(const sprites of [npcSprites,staffSprites])for(const n of sprites.values()){
      if(!n.ready)continue;
      const s=n.spec,tx=(s.u-.5)*X*1.8,tz=(s.v-.5)*Z*1.6;
      const k=1-Math.exp(-dt*18);
      n.x+=(tx-n.x)*k;n.z+=(tz-n.z)*k;
      if(!n.shadowChecked){makeNpcShadow(n);n.shadowChecked=true}
      if(n.billboard){
        const mesh=n.caster;
        const h=portraitHeight,w=h*n.img.naturalWidth/n.img.naturalHeight;
        const y=Math.max(terrainY(n.x,n.z),sea)+h*(.5-n.bottom);
        const sx=s.facing==='W'?-w:w;
        const visible=!window.tileEditor&&(s.opacity??1)>.01;
        if(mesh.visible!==visible||mesh.position.x!==n.x||mesh.position.z!==n.z||
           mesh.position.y!==y||mesh.rotation.y!==yaw||mesh.scale.x!==sx){
          mesh.position.set(n.x,y,n.z);mesh.rotation.y=yaw;mesh.scale.set(sx,h,1);
          mesh.visible=visible;R.shadowMap.needsUpdate=true;
        }
        mesh.material.opacity=s.opacity??1;
        n.img.style.visibility='hidden';
        continue;
      }
      npcPoint.set(n.x,Math.max(terrainY(n.x,n.z),sea),n.z).project(cam);
      const x=(npcPoint.x+1)*innerWidth/2,y=(1-npcPoint.y)*innerHeight/2;
      const height=portraitHeight*Math.cos(pitch)*innerHeight/dist;
      const width=height*n.img.naturalWidth/n.img.naturalHeight;
      n.img.style.width=width+'px';n.img.style.height=height+'px';
      n.img.style.visibility='visible';n.img.style.opacity=s.opacity??1;
      const warmth=npcLamp(n);
      const brightness=1-(visualNight??current?.[12]?.night??0)*.48+warmth*.61;
      n.img.style.filter='brightness('+brightness.toFixed(3)+') sepia('+(warmth*.35).toFixed(3)+') contrast(1.07)';
      n.img.style.transform='translate('+(x-width/2)+'px,'+(y-height)+'px) scaleX('+(s.facing==='W'?-1:1)+')';
    }
  }
  let actorReady=false, actorTime=0, lastWarp=-1;
  const orbitFocus=new T.Vector3();
  function orbitTarget(){
    const mix=current[14]||0;
    target.set(px*(1-mix),(terrainY(px,pz)+4.6)*(1-mix)+18*mix,pz*(1-mix));
    orbitFocus.set(target.x,terrainY(target.x,target.z)+4.6,target.z);
  }
  function camera() {
    const [u,v,zoom,depth]=current;
    // Only explicit spawns and scripted moves can reposition the walker.
    // Echoed Flutter coordinates must never rewind the game by a frame.
    const drive=current[9];
    traveller.visible=Array.isArray(drive);
    const spawn=!actorReady || !drive || lastWarp!==current[10];
    if(spawn){
      if(drive)resetChase();
      px=(u-.5)*X*1.8; pz=(v-.5)*Z*1.6;
      actorReady=!!drive;lastWarp=current[10];pendingReport=!!drive;
      if(drive)moveActor(0,drive);
      R.shadowMap.needsUpdate=true;
    }
    const orbit=Number.isFinite(current[13]);
    cameraMode=orbit?2:1;
    lens[1]=orbit?44-10*(current[14]||0):playLens;
    window.tileLensFocus=orbit?orbitFocus:null;
    yaw=orbit?current[13]:0;pitch=depth;dist=48/zoom;
    // Same orthographic bounds as ThreeProjection.centerX.
    const limit=Math.max(0,X-dist*.5*innerWidth/innerHeight);
    const focus=current[8];
    if(orbit)orbitTarget();
    else if(!spawn)target.x=clamp(target.x,-limit,limit);
    else if(Array.isArray(focus))target.set(clamp(focus[0],-limit,limit),focus[1],focus[2]);
    else target.set(clamp(px,-limit,limit),Math.max(terrainY(px,pz),sea)+5.45,pz-6);
    view();cam.clearViewOffset();cam.updateProjectionMatrix();
    ring.visible=false;
  }
  // The same clipped ground rays used for hearing, rendered below actors and walls.
  let voiceMesh=null, voiceKey='';
  function voiceWave(t) {
    const data=current?.[16];
    if(!data || window.tileEditor) {
      if(voiceMesh)voiceMesh.visible=false;
      voiceKey='';
      return;
    }
    const [rays,reduceMotion]=data;
    const count=128, bands=36;
    if(rays.length!==2*count)return;
    if(!voiceMesh){
      const geo=new T.BufferGeometry(), indices=[];
      geo.setAttribute('position',new T.BufferAttribute(new Float32Array(count*(bands+1)*3),3));
      geo.setAttribute('uv',new T.BufferAttribute(new Float32Array(count*(bands+1)*2),2));
      for(let j=0;j<bands;j++)for(let i=0;i<count;i++){
        const a=j*count+i,b=j*count+(i+1)%count;
        indices.push(a,b,a+count,b,b+count,a+count);
      }
      geo.setIndex(indices);
      const mat=new T.ShaderMaterial({
        uniforms:{phase:{value:0},rings:{value:3}},
        transparent:true,depthTest:true,depthWrite:false,side:T.DoubleSide,
        vertexShader:`
          varying vec2 wave;
          void main(){
            wave=uv;
            gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);
          }`,
        fragmentShader:`
          varying vec2 wave;
          uniform float phase, rings;
          void main(){
            float r=wave.x, front=wave.y;
            // A body-sized pulse, independent of the outer hearing perimeter.
            float local=r*3.675;
            float taper=smoothstep(.08,.36,local)*(1.-smoothstep(.91,1.,local));
            float rim=exp(-pow(abs(local-.90)*15.,2.));
            float ripple=exp(-pow(abs(local-phase)*13.,2.));
            float glow=max(rim,ripple);
            float a=taper*(.055+.05*front+glow*(.115+.15*front));
            vec3 light=mix(vec3(.65,.92,.88),vec3(.94,1.,.98),front);
            // Let quieter echoes trace the actual clipped listening area.
            float w=max(.016,1.15*fwidth(r));
            float edge=exp(-pow(abs(r-.975)/w,2.));
            float echo=abs(fract(rings*r-phase+.5)-.5)/rings;
            float outer=exp(-pow(echo/(1.45*w),2.))*smoothstep(.28,.50,r)*(1.-smoothstep(.72,.97,r));
            float distant=(.05+.045*front)*max(edge,outer*.72)*min(1.,rings-0.45);
            gl_FragColor=vec4(light,max(a,distant));
          }`
      });
      mat.forceSinglePass=true;
      voiceMesh=new T.Mesh(geo,mat);
      voiceMesh.frustumCulled=false;
      voiceMesh.renderOrder=2;
      S.add(voiceMesh);
    }
    const mesh=voiceMesh, u=mesh.material.uniforms;
    mesh.visible=true;
    u.rings.value=current[2]<.55 ? 3 : current[2]<.8 ? 2 : 1;
    u.phase.value=reduceMotion ? .71 : (t%2400)/2400;

    const key=current[0]+'|'+current[1]+'|'+rays.join(',');
    if(key===voiceKey)return;
    voiceKey=key;
    const {position,uv}=mesh.geometry.attributes;
    const cx=(current[0]-.5)*X*1.8,cz=(current[1]-.5)*Z*1.6;
    for(let i=0;i<count;i++){
      const dx=rays[i*2]/100,dz=rays[i*2+1]/100;
      const strength=Math.min(1,Math.hypot(dx,dz)/(8.9*1.05*5.32875));
      for(let j=0;j<=bands;j++){
        const r=j/bands,x=cx+r*dx,z=cz+r*dz,k=j*count+i;
        position.setXYZ(k,x,Math.max(terrainY(x,z),sea)+.075,z);
        uv.setXY(k,r,strength*strength);
      }
    }
    position.needsUpdate=uv.needsUpdate=true;
  }
  let lastReport=0, pendingReport=false;
  let crowdBudget=null,crowdElapsed=0,crowdCasting=false;
  let lastCrowdShadow=0,crowd=null,crowdKey='',buildingsReady=false;
  function resetCrowd(){
    if(crowdCasting)R.shadowMap.needsUpdate=true;
    crowdCasting=false;crowdElapsed=0;
    crowd?.dispose();crowd=null;crowdKey='';
  }
  function pedestrians(dt,elapsed,moving){
    const spec=current?.[17];
    if(!buildingsReady||!spec||!window.YoranCrowd||
       (!(spec.count&&spec.types?.length)&&!placed.some(o=>o.streetCall&&!o.closed))){
      if(crowd)resetCrowd();
      return;
    }
    if(spec.key!==crowdKey){
      resetCrowd();crowdKey=spec.key;
      const width=X*1.8,depth=Z*1.6;
      const doors=placed.filter(o=>o.sceneBuilding).map(o=>{
        const entrance=buildingWorldLayout(o).entrance;
        const angle=(o.rot||0)*Math.PI/2;
        return {x:(entrance.x-.5)*width,z:(entrance.y-.5)*depth,
          nx:Math.sin(angle),nz:Math.cos(angle),name:o.name||'',
          get closed(){return o.closed||o.retail===false},
          get call(){return o.streetCall},get lines(){return o.streetLines},get staff(){return o.staff}};
      });
      let lastStaff='[]';
      crowd=window.YoranCrowd.create(T,S,npcLayer,{
        width,depth,doors,portraitHeight,
        // Reuse the scene portrait pipeline (including its light and shadow
        // handling) without adding a second actor to scene presence.
        syncStaff(list){
          if(!list.length&&!staffSprites.size)return;
          const actors=list.map(p=>({...p,u:p.x/width+.5,v:p.z/depth+.5}));
          syncNpcs(actors,staffSprites);
          const posts=actors.filter(p=>p.opacity>.95&&staffSprites.get(p.id)?.ready&&!npcSprites.has(p.id))
            .map(p=>({id:p.id,x:p.u,y:p.v}));
          const key=JSON.stringify(posts);
          if(lastStaff!==key){
            lastStaff=key;
            send({layout:{staffScene:spec.key,storefrontActors:posts}});
          }
        },
        staffReady:id=>staffSprites.get(id)?.ready,
        height:(x,z)=>Math.max(sea,terrainY(x,z)),
        free:(x,z)=>!blocked(x,z)&&(city||!water.visible||terrainY(x,z)>=sea-.06),
      });
    }
    crowdBudget??=window.YoranCrowd.performanceBudget(touch,highDefinition);
    const budget=crowdBudget(elapsed,moving);
    crowdElapsed+=dt;
    if(crowdElapsed+.001<budget.interval)return;
    const before=crowd.count;
    crowd.tick(crowdElapsed,spec,{x:px,z:pz},cam,[...npcSprites.values()].filter(n=>n.ready&&(n.spec.opacity??1)>.01),budget);
    crowdElapsed=0;
    const now=performance.now();
    const casting=budget.cast&&crowd.count>0;
    if(casting!==crowdCasting||casting&&(before!==crowd.count||now-lastCrowdShadow>=budget.shadowMs)){
      crowdCasting=casting;
      R.shadowMap.needsUpdate=true;lastCrowdShadow=now;
    }
  }
  function tick(t){
    scheduled=false;
    if(!active||window.tileEditor)return;
    const drive=current?.[9];
    const dt=actorTime ? Math.min(.08,(t-actorTime)*.001) : 0;
    const walking=drive && (drive[0]||drive[1]);
    if((cameraDirty||walking||(drive&&trackT)||t-last>=32)&&!document.hidden){
      if(walking||cameraDirty){
        if(t-lastInteraction>250)slowFrames=fastFrames=0;
        lastInteraction=t;
        adaptQuality(t,actorTime?t-actorTime:0);
      }
      const frameElapsed=actorTime?t-actorTime:0,interacting=!!(walking||cameraDirty);
      actorTime=t;
      if(drive){
        const x=px,z=pz;
        moveActor(dt,drive);
        // Resolve movement, collision and follow before rendering this frame.
        const tx=target.x,ty=target.y,tz=target.z;
        if(Number.isFinite(current[13]))orbitTarget();
        else followWalk(dt,px-x,pz-z,true);
        if(tx!==target.x||ty!==target.y||tz!==target.z){
          view();cam.clearViewOffset();cam.updateProjectionMatrix();
          pendingReport=true;
        }
        pendingReport ||= px!==x||pz!==z;
        if(pendingReport && (t-lastReport>=30 || !walking)){
          send({walk:[px/(X*1.8)+.5,pz/(Z*1.6)+.5,lastWarp,target.x,target.y,target.z,traveller.userData.walkYaw??null]});
          lastReport=t;pendingReport=false;
        }
      }
      cameraDirty=false;
      const animate=t-last>=32;
      const windStep=last?Math.min(.08,(t-last)*.001):.033;
      if(animate)last=t;
      if(animate&&$('motion').classList.contains('on')){
        wind.value+=windStep;water.material.uniforms.time.value=wind.value;drift(wind.value);
      }
      voiceWave(t);
      advanceEnvironment(dt);
      updateShopLights();pedestrians(dt,frameElapsed,interacting);drawNpcs(dt);
      if(storm && Math.sin(t*.0009)> .996){
        const intensity=sky.intensity;sky.intensity=intensity+1.8;drawScene(cam);sky.intensity=intensity;
      }else drawScene(cam);
      shopHighlight();
    }
    schedule();
  }
  function schedule(){if(!scheduled){scheduled=true;requestAnimationFrame(tick)}}
  // Retarget from the currently visible value when server time jumps again.
  // This animates presentation only; it never advances the story clock.
  let environmentKey="", storm=false, visualNight=null, nightFrom=0, nightGoal=0, nightElapsed=0;
  const nightDuration=2.8;
  function applyEnvironmentNight(night){
    const period=night>.75?2:night>.25?1:0;
    const p=night*2,a=Math.min(1,Math.floor(p)),f=p-a;
    const mix=values=>values[a]+(values[a+1]-values[a])*f;
    lighting=[period,225,mix([46,24,34]),mix(presets.map(v=>v[2])),mix([15,35,75]),night];
    lights();
    R.shadowMap.needsUpdate=true;mirrorKey='';
  }
  function advanceEnvironment(dt){
    if(visualNight===null||visualNight===nightGoal)return;
    nightElapsed=Math.min(nightDuration,nightElapsed+Math.max(0,dt));
    const t=nightElapsed/nightDuration,e=t*t*(3-2*t);
    visualNight=t===1?nightGoal:nightFrom+(nightGoal-nightFrom)*e;
    applyEnvironmentNight(visualNight);
  }
  function environment(spec){
    if(!spec)return;
    const key=JSON.stringify(spec);
    if(environmentKey===key)return;
    environmentKey=key;
    const weather=spec.weather||'none', night=Math.max(0,Math.min(1,spec.night||0));
    const rain=['rain','heavyRain','thunderstorm'].includes(weather), snow=['snow','blizzard'].includes(weather);
    window.tileDayPhase=({morning:-1,afternoon:.7,evening:1})[spec.period]||0;
    skyMode=rain?1:snow?2:weather==='fog'?3:['cloudy','sandstorm'].includes(weather)?4:0;
    skyAmount=['thunderstorm','blizzard','sandstorm'].includes(weather)?94:weather==='heavyRain'?85:weather==='fog'?70:65;
    storm=weather==='thunderstorm';
    air.value=['wind','blizzard','thunderstorm','sandstorm'].includes(weather)?1.3:.38;
    if(visualNight===null){visualNight=night;nightGoal=night;nightFrom=night}
    else if(night!==nightGoal){nightFrom=visualNight;nightGoal=night;nightElapsed=0}
    applyEnvironmentNight(visualNight);
  }
 // Extract shop glazing once per cutout. Leave ambiguous facades unlit.
 const shopWindows=new WeakMap();
 function shopWindowMap(asset){
   if(shopWindows.has(asset))return shopWindows.get(asset);
   shopWindows.set(asset,null);
   const W=256,H=256,canvas=document.createElement('canvas');
   canvas.width=W;canvas.height=H;
   const ctx=canvas.getContext('2d');
   ctx.drawImage(asset.texture.image,0,0,W,H);
   const pixels=ctx.getImageData(0,0,W,H),rgba=pixels.data;
   const light=new Uint8Array(W*H),chroma=light.slice();
   for(let i=0;i<light.length;i++){
     const j=i*4,r=rgba[j],g=rgba[j+1],b=rgba[j+2];
     light[i]=rgba[j+3]<180?255:(r+2*g+b)/4;
     chroma[i]=Math.max(r,g,b)-Math.min(r,g,b);
   }
   // Find the continuous colored awning, then the recessed band underneath.
   let edge=0,run=0;
   for(let y=89;y<193;y++){
     let hits=0;
     for(let x=20;x<236;x++){
       const i=y*W+x;
       if(light[i]<200&&chroma[i]>26)hits++;
     }
     run=hits>144?run+1:0;
     if(run>=6)edge=y;
   }
   if(!edge)return null;
   let top=0,bottom=0;
   for(let y=edge+1;y<246;y++){
     let hits=0;
     for(let x=40;x<216;x++)if(light[y*W+x]<137)hits++;
     if(hits>112){if(!top)top=y;bottom=y}
   }
   if(bottom-top<26)return null;
   const mask=new Uint8Array(W*H);
   // Limit the illuminated band to the storefront, excluding pillars and plinth.
   const columns=new Uint16Array(W);
   for(let y=top+3;y<bottom-4;y++)for(let x=0;x<W;x++)
     if(light[y*W+x]<125)columns[x]++;
   for(let x=34;x<222;x++){
     if(columns[x]<(bottom-top)*.57)continue;
     for(let y=top+4;y<bottom-6;y++){
       const i=y*W+x,l=light[i];
       if(l<18||l>209)continue;
       const tint=clamp((l-18)/17)*clamp((211-l)/23);
       mask[i]=Math.round(255*tint*(.78+.22*clamp((bottom-y)/45)));
     }
   }
   // Enclosed rectangular panes on upper floors. Reject rooflines and shadows.
   const seen=new Uint8Array(W*H);
   for(let start=25*W;start<(edge-12)*W;start++){
     if(seen[start]||light[start]>100)continue;
     const q=[start];seen[start]=1;
     let l=W,r=0,t=H,b=0;
     for(let k=0;k<q.length;k++){
       const i=q[k],x=i%W,y=Math.floor(i/W);
       l=Math.min(l,x);r=Math.max(r,x);t=Math.min(t,y);b=Math.max(b,y);
       for(const j of [i-1,i+1,i-W,i+W]){
         if(!seen[j]&&light[j]<=100){seen[j]=1;q.push(j)}
       }
     }
     if(l<10||r>246||t<25||b>edge-10||r-l<18||b-t<19||r-l>96||q.length<.67*(r-l)*(b-t))continue;
     for(const i of q){
       const x=i%W,y=Math.floor(i/W);
       if(x>l+3&&x<r-3&&y>t+3&&y<b-3&&Math.abs(x-(r+l)/2)>1)
         mask[i]=Math.round(125*clamp((light[i]-16)/38)*(1-.48*(y-t)/(b-t)));
     }
   }
   for(let i=0;i<mask.length;i++){
     const a=mask[i];
     const upper=i<edge*W;
     rgba[4*i]=upper?0:a;rgba[4*i+1]=upper?a:0;
     rgba[4*i+2]=0;rgba[4*i+3]=255;
   }
   ctx.putImageData(pixels,0,0);
   const tex=new T.CanvasTexture(canvas);
   tex.userData.windowRow=1-(top*.65+bottom*.35)/H;
   asset.texture.addEventListener('dispose',()=>{tex.dispose();shopWindows.delete(asset)});
   shopWindows.set(asset,tex);
   return tex;
 }
 function syncBusiness(){
   const status=current?.[18]||{};
   for(let i=0;i<placed.length;i++){
     const o=placed[i];
     if(!o.sceneBuilding)continue;
     const shop=status[o.buildingSceneId];
     o.streetCall=shop?.call||'';
     o.streetLines=shop?.lines;
     o.staff=shop?.staff;
     o.retail=shop?.retail;
     const closed=shop?.closed===true;
     if(!!o.closed===closed)continue;
     o.closed=closed;
     updateBlock(i);
     mirrorKey='';
   }
 }
 function shopStrength(o){
   if(o.closed)return 0;
   return Math.min(1.6,o.lit/36)*lightValue([0,.38,1]);
 }

  const finishFacade=photoFinish;
  photoFinish=function(mesh,asset,placement){
    finishFacade(mesh);
    if(!placement?.sceneBuilding)return;
    const map=shopWindowMap(asset);
    if(!map)return;
    const mat=mesh.material;
    mat.emissiveMap=map;
    mat.emissive.set(0xffffff);
    mat.userData.shopLight=true;
    // Use the full-resolution albedo to relight products. The mask only gates light.
    const compile=mat.onBeforeCompile;
    mat.onBeforeCompile=shader=>{
      compile(shader);
      shader.fragmentShader=shader.fragmentShader.replace('#include <emissivemap_fragment>',`
        vec2 windows=texture2D(emissiveMap,vEmissiveMapUv).rg;
        vec3 original=texture2D(map,vMapUv).rgb;
        float y=dot(original,vec3(.2126,.7152,.0722));
        float frame=smoothstep(.005,.023,y);
        // A shared shoulder keeps the ratios between RGB channels intact.
        float peak=max(original.r,max(original.g,original.b));
        vec3 retail=original*vec3(4.4,3.65,2.9)/(1.+peak*5.4);
        vec3 lamp=vec3(.122,.061,.019)*(1.-smoothstep(.025,.16,peak));
        vec3 upper=vec3(.88,.44,.14)*windows.g;
        totalEmissiveRadiance*=upper+windows.r*frame*(retail+lamp);
      `);
    };
  };
  window.shopStrength=shopStrength;
  // Pool two shadow cameras. Fading at the range boundary also crossfades
  // the cheap projected spill, so it cannot fill in the actor's shadow.
  const shopLamps=[];
  const lampWeights=new Map();
  function makeLamp(){
    const lamp=new T.SpotLight(0xffc17b,0,32,1.01,.68,2);
    lamp.castShadow=true;
    lamp.shadow.mapSize.set(512,512);
    lamp.shadow.camera.near=.6;
    lamp.shadow.bias=-.00035;
    lamp.shadow.normalBias=.045;
    S.add(lamp,lamp.target);
    return lamp;
  }
  function updateShopLights(){
    const candidates=[];
    lampWeights.clear();
    let lightingChanged=false;
    for(const o of placed){
      if(!o.sceneBuilding)continue;
      const lit=!!(shopStrength(o)&&shopWindowMap(assets[o.id]));
      if(o.windowLit!==lit){o.windowLit=lit;lightingChanged=true}
      if(!lit)continue;
      const a=(o.rot||0)*Math.PI/2,s=Math.sin(a),c=Math.cos(a);
      const distance=Math.hypot(px-o.x-s*7,pz-o.z-c*7);
      if(distance<34)candidates.push({o,s,c,distance});
    }
    // Report changes in actual window illumination without resetting the crowd.
    if(lightingChanged&&lastLayout&&!window.tileEditor){
      lastLayout.buildings=placed.filter(o=>o.sceneBuilding).map(buildingWorldLayout);
      send({layout:lastLayout});
    }
    candidates.sort((a,b)=>a.distance-b.distance);
    const count=Math.min(highDefinition?2:1,candidates.length);
    while(shopLamps.length<count)shopLamps.push(makeLamp());
    for(let i=0;i<shopLamps.length;i++){
      const lamp=shopLamps[i],next=i<count?candidates[i]:null;
      if(lamp.visible!==!!next||lamp.userData.shop!==next?.o){
        lamp.visible=!!next;lamp.userData.shop=next?.o;R.shadowMap.needsUpdate=true;
      }
      if(!next)continue;
      const {o,s,c,distance}=next;
      const blend=smooth(clamp((34-distance)/13));
      lampWeights.set(o,blend);
      const y=terrainY(o.x,o.z);
      lamp.position.set(o.x+s*1.25,y+11.5,o.z+c*1.25);
      lamp.target.position.set(o.x+s*9,y,o.z+c*9);
      lamp.intensity=530*shopStrength(o)*blend;
    }
  }
  function removeNpcShadow(n){
    if(!n.caster)return;
    n.shadowChecked=false;n.billboard=false;
    S.remove(n.caster);
    n.caster.geometry.dispose();
    n.caster.material.map?.dispose();
    n.caster.material.dispose();
    R.shadowMap.needsUpdate=true;
    n.caster=null;
  }
  function makeNpcShadow(n){
    // Never send a cross-origin portrait to WebGL without readable pixels.
    const canvas=document.createElement('canvas');
    canvas.height=256;canvas.width=Math.max(1,Math.min(256,Math.round(256*n.img.naturalWidth/n.img.naturalHeight)));
    const ctx=canvas.getContext('2d');
    let alpha=false;
    try{
      ctx.drawImage(n.img,0,0,canvas.width,256);
      const data=ctx.getImageData(0,0,canvas.width,256).data;
      for(let i=3;i<data.length;i+=4)if(data[i]<64){alpha=true;break}
    }catch{}
    if(alpha){
      // Ignore isolated alpha specks below the soles. Keep full source resolution.
      const pixels=ctx.getImageData(0,0,canvas.width,256).data;
      let bottom=255;
      for(;bottom>=0;bottom--){
        let count=0;
        for(let x=0;x<canvas.width;x++)
          if(pixels[(bottom*canvas.width+x)*4+3]>=96)count++;
        if(count>=Math.max(2,canvas.width*.012))break;
      }
      if(bottom>=0){
        n.bottom=(255-bottom)/256;
        const map=new T.Texture(n.img);
        map.colorSpace=T.SRGBColorSpace;map.needsUpdate=true;
        const material=new T.MeshStandardMaterial({map,roughness:1,alphaTest:.35,
          transparent:true,side:T.DoubleSide});
        // Sample a slightly finer mip for small faces. Keep lighting, depth and shadows.
        material.onBeforeCompile=shader=>{
          const detail=T.ShaderChunk.map_fragment.replace(
            'texture2D( map, vMapUv )','texture2D( map, vMapUv, -0.45 )');
          shader.fragmentShader=shader.fragmentShader.replace('#include <map_fragment>',
            detail+'\ndiffuseColor.rgb=max(vec3(0.),(diffuseColor.rgb-0.18)*1.06+0.18);');
        };
        const mesh=new T.Mesh(new T.PlaneGeometry(1,1),material);
        mesh.castShadow=mesh.receiveShadow=true;
        S.add(mesh);n.caster=mesh;n.billboard=true;
        R.shadowMap.needsUpdate=true;
        return;
      }
    }
    {
      // Opaque portraits or CDN restrictions: fall back to a human silhouette.
      canvas.width=96;
      ctx.fillStyle='#fff';
      for(const [x,y,w,h] of [[48,28,19,27],[48,95,33,55],[33,192,13,64],[63,192,13,64]]){
        ctx.beginPath();ctx.ellipse(x,y,w,h,0,0,Math.PI*2);ctx.fill();
      }
    }
    const mat=new T.MeshBasicMaterial({map:new T.CanvasTexture(canvas),alphaTest:.38,
      colorWrite:false,depthWrite:false,side:T.DoubleSide});
    const mesh=new T.Mesh(new T.PlaneGeometry(1,1),mat);
    mesh.visible=false;mesh.castShadow=true;mesh.frustumCulled=false;
    S.add(mesh);n.caster=mesh;
    R.shadowMap.needsUpdate=true;
  }
  function npcLamp(n){
    let illumination=0;
    for(const lamp of shopLamps){
      if(!lamp.visible)continue;
      const x=n.x-lamp.position.x,z=n.z-lamp.position.z;
      const forward=(x*(lamp.target.position.x-lamp.position.x)+z*(lamp.target.position.z-lamp.position.z))/7.75;
      const distance=Math.hypot(x,z,7);
      const cosine=(forward*7.75+7*11.5)/(distance*Math.hypot(7.75,11.5));
      illumination+=smooth(clamp((cosine-Math.cos(lamp.angle))/.4))*lamp.intensity/(distance*distance*4);
    }
    const enabled=illumination>.01&&(n.spec.opacity??1)>.1&&!window.tileEditor;
    if(enabled&&!n.caster)makeNpcShadow(n);
    const mesh=n.caster;
    if(mesh){
      if(mesh.visible!==enabled)R.shadowMap.needsUpdate=true;
      mesh.visible=enabled;
      if(enabled){
        const h=portraitHeight,w=h*mesh.material.map.image.width/256;
        const y=Math.max(terrainY(n.x,n.z),sea)+h/2;
        const sx=n.spec.facing==='W'?-w:w;
        if(Math.hypot(mesh.position.x-n.x,mesh.position.z-n.z,mesh.position.y-y)>.025||mesh.scale.x!==sx){
          mesh.position.set(n.x,y,n.z);mesh.scale.set(sx,h,1);
          R.shadowMap.needsUpdate=true;
        }
      }
    }
    return Math.min(1,illumination);
  }
  function spillLight(o,angle){
    if(!o.sceneBuilding)return;
    const apertures=shopWindowMap(assets[o.id]);
    if(!apertures)return;
    const width=o.w*1.12,length=Math.min(16,o.w*.51);
    const geo=new T.PlaneGeometry(width,length,24,12);
    geo.rotateX(-Math.PI/2);
    const pos=geo.attributes.position;
    for(let i=0;i<pos.count;i++){
      const u=pos.getX(i),v=pos.getZ(i)+length/2;
      const x=o.x+u*Math.cos(angle)+v*Math.sin(angle),z=o.z-u*Math.sin(angle)+v*Math.cos(angle);
      pos.setXYZ(i,x,terrainY(x,z)+.04,z);
    }
    const mat=new T.ShaderMaterial({transparent:true,depthWrite:false,blending:T.AdditiveBlending,
      polygonOffset:true,polygonOffsetFactor:-2,uniforms:{power:{value:0},apertures:{value:apertures},row:{value:apertures.userData.windowRow}},
      vertexShader:'varying vec2 uv0;void main(){uv0=uv;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}',
      fragmentShader:`varying vec2 uv0; uniform float power,row;
        uniform sampler2D apertures;
        void main(){
          float d=1.-uv0.y;
          float u=.5+(uv0.x-.5)*1.12/(1.+.32*d);
          // Project transoms and door frames onto the terrain. Soften with distance.
          float softness=.002+.016*d;
          float through=0.;
          for(int k=-2;k<=2;k++){
            vec2 uv=vec2(u+float(k)*softness,row);
            through+=texture2D(apertures,uv).r*.10;
            through+=texture2D(apertures,uv-vec2(0.,.052)).r*.10;
          }
          float pool=(1.-smoothstep(.28,.47,abs(u-.5)))*pow(1.-d,1.75);
          gl_FragColor=vec4(1.,.48,.136,pool*through*power*.65);
        }`});
    const mesh=new T.Mesh(geo,mat);mesh.renderOrder=2;
    mesh.onBeforeRender=()=>{
      mat.uniforms.power.value=shopStrength(o)*(1-(lampWeights.get(o)||0));
      mat.uniformsNeedUpdate=true;
    };
    contactShadows.add(mesh);
  }
  const contactShadows=new T.Group();S.add(contactShadows);
  function rebuildContactShadows(){
    for(const old of [...contactShadows.children]){
      old.geometry.dispose();old.material.dispose();contactShadows.remove(old);
    }
    for(const o of placed){
      const depth=o.w*(o.depth??30)/100,soft=Math.max(.65,Math.min(1.5,o.w*.045));
      const geo=new T.PlaneGeometry(o.w+soft*4,depth+soft*4,24,12);
      geo.rotateX(-Math.PI/2);
      const p=geo.attributes.position,angle=(o.rot||0)*Math.PI/2;
      for(let i=0;i<p.count;i++){
        const lx=p.getX(i),lz=p.getZ(i)-depth/2;
        const x=o.x+lx*Math.cos(angle)+lz*Math.sin(angle),z=o.z-lx*Math.sin(angle)+lz*Math.cos(angle);
        p.setXYZ(i,x,terrainY(x,z)+.025,z);
      }
      geo.computeVertexNormals();
      const mat=new T.ShaderMaterial({transparent:true,depthWrite:false,polygonOffset:true,polygonOffsetFactor:-2,
        uniforms:{halfSize:{value:new T.Vector2(o.w/2,depth/2)},extent:{value:new T.Vector2(o.w+soft*4,depth+soft*4)},softness:{value:soft}},
        vertexShader:'varying vec2 shadowUV;void main(){shadowUV=uv;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}',
        fragmentShader:`varying vec2 shadowUV;uniform vec2 halfSize,extent;uniform float softness;
          void main(){
            vec2 p=(shadowUV-.5)*extent;
            float outside=length(max(abs(p)-halfSize,vec2(0.)));
            float broad=exp(-outside*outside/(softness*softness))*.18;
            float seam=exp(-outside*outside/(softness*softness*.065))*.24;
            float alpha=(broad+seam)*(1.-smoothstep(softness*1.4,softness*1.9,outside));
            if(alpha<.003)discard;
            gl_FragColor=vec4(.055,.045,.035,alpha);
          }`});
      const mesh=new T.Mesh(geo,mat);mesh.renderOrder=1;contactShadows.add(mesh);spillLight(o,angle);
    }
  }
  function buildingWorldLayout(o){
    const box=buildingCollider(o),width=X*1.8,length=Z*1.6,angle=(o.rot||0)*Math.PI/2;
    const c=Math.cos(angle),s=Math.sin(angle),depth=o.w*o.depth/100;
    const world=(x,z)=>({x:o.x+x*c+z*s,z:o.z-x*s+z*c});
    const corners=[world(-o.w/2,0),world(o.w/2,0),world(-o.w/2,-depth),world(o.w/2,-depth)];
    const xs=corners.map(p=>p.x),zs=corners.map(p=>p.z),door=world(0,box.front+1);
    return {id:o.sceneObjectId,scene_id:o.buildingSceneId,name:o.name,window_lit:o.windowLit,facing:o.rot===2?'N':'S',
      footprint:{x:Math.min(...xs)/width+.5,y:Math.min(...zs)/length+.5,
        w:(Math.max(...xs)-Math.min(...xs))/width,h:(Math.max(...zs)-Math.min(...zs))/length},
      entrance:{x:door.x/width+.5,y:door.z/length+.5}};
  }
  let layoutKey="",lastLayout=null;
  function reportLayout(){
    if(!terrainMap)return;
    const rows=[];
    for(let j=0;j<32;j++){
      let row='';
      for(let i=0;i<32;i++){
        const x=((i+.5)/32-.5)*X*1.8,z=((j+.5)/32-.5)*Z*1.6;
        row+=blocked(x,z)||(!city&&water.visible&&terrainY(x,z)<sea-.06)?'1':'0';
      }
      rows.push(row);
    }
    const buildings=placed.filter(o=>o.sceneBuilding).map(buildingWorldLayout);
    const layout={size:[32,32],blocked_rows:rows,buildings,
      coordinates:'0..1 playable map, top-left origin; row0 is top; 1=blocked/water; 0=traversable'};
    const key=JSON.stringify(layout,(k,v)=>k==='window_lit'?undefined:v);
    lastLayout=layout;
    if(key!==layoutKey){resetCrowd();layoutKey=key;send({layout})}
  }
  const originalRenderPlaced=renderPlaced;
  renderPlaced=function(){originalRenderPlaced();rebuildContactShadows();shopHighlight();reportLayout()};
  const originalSculpt=sculptMap;
  sculptMap=function(){voiceKey="";originalSculpt();rebuildContactShadows();reportLayout()};
  let npcKey="";
  function update(args,force=false){
    const followLocal=actorReady && args[9] && args[10]===lastWarp;
    const refresh=!followLocal || args[2]!==current[2] || args[3]!==current[3] || args[7]!==current[7] || args[13]!==current[13] || args[14]!==current[14];
    cameraDirty ||= refresh;
    if(!current || args[15]!==current[15]){
      const name=args[15]||'';
      let seed=2166136261;
      for(const c of name)seed=Math.imul(seed^c.codePointAt(0),16777619);
      window.tileHorizonSeed=(seed>>>0)/4294967296;
      window.tileSkyline=/校园|大学|学院|教学楼|操场|校门|campus|university/i.test(name)?'campus':
        /古镇|古城|寺庙|江湖|仙山|宗门|古寺|pagoda/i.test(name)?'pagoda':
        /都市|市区|商业街|市中心|高楼|购物中心|写字楼|downtown|city/i.test(name)?'city':'nature';
    }
    current=args;
    syncBusiness();
    const nextNpcs=JSON.stringify(args[11]||[]);
    if(nextNpcs!==npcKey){npcKey=nextNpcs;syncNpcs(args[11])}
    setQuality(args[6]!==false);
    if(!window.tileEditor)environment(args[12]);
    if(window.tileEditor)return;
    const key=args.slice(4,6).join(',');
    if(terrainMap&&key!==settings){
      settings=key;
      terrainMap={...terrainMap,style:args[4],amount:args[5]};
      sculptMap();sync();force=true;
    }
    if(refresh||force){camera();shopHighlight();}
    if(force){
      drawScene(cam);
      if(R.getContext().isContextLost())throw Error('WebGL unavailable');
      send({heights:heights(),width:X*1.8,length:Z*1.6});
    }
  }
  const done=document.createElement('button');
  done.textContent='完成编辑';
  done.style.cssText='position:fixed;right:max(16px,env(safe-area-inset-right));bottom:max(18px,env(safe-area-inset-bottom));z-index:2147483647;pointer-events:auto;touch-action:manipulation;background:#90edc3;color:#112728;padding:12px 20px;font-weight:700;border-radius:12px;display:none';
  document.body.appendChild(done);
  function finishEditing(){
    if(!window.tileEditor)return;
    keys.clear();
    send({editorExit:true});
  }
  done.onpointerdown=e=>e.stopPropagation();
  done.onclick=e=>{e.stopPropagation();finishEditing()};
  addEventListener('keydown',e=>{
    if(window.tileEditor && e.key==='Escape' && !document.querySelector('dialog[open]')){
      e.preventDefault();e.stopImmediatePropagation();finishEditing();
    }
  },true);
  function edit(open){
    if(open)resetCrowd();
    if(!!window.tileEditor===open)return;
    actorReady=false;actorTime=0;
    window.tileEditor=open;
    npcLayer.style.display=open?'none':'block';
    done.style.display=open?'block':'none';
    if(open)window.focus();
    document.body.classList.toggle('play',!open);
    $('panel').hidden=!open;
    if(open){
      for(const sprites of [npcSprites,staffSprites])for(const n of sprites.values())removeNpcShadow(n);
      lampWeights.clear();
      for(const lamp of shopLamps)lamp.visible=false;
      R.shadowMap.needsUpdate=true;
      view();tab(3);frame.prev=performance.now();requestAnimationFrame(frame);
    }else{
      environmentKey="";
      keys.clear();stopTour();choose(0);changeCamera(Number.isFinite(current[13])?2:1);
      update(current,true);reportLayout();schedule();
    }
  }
  async function importBuildings(list,ground){
    // Use Tile's whole-image cutout and editable photo-building assets.
    for(const entry of list.slice(0,7)){
      let url;
      try{
        if(!entry || ![entry.u,entry.v,entry.width].every(Number.isFinite))continue;
        const response=await fetch(entry.url,{credentials:'omit',signal:AbortSignal.timeout?.(12000)});
        if(!response.ok)throw Error('Building HTTP '+response.status);
        url=URL.createObjectURL(await response.blob());
        if(terrainMap?.img!==ground || window.tileEditor)return;
        await openSheet(url,true);
        if(terrainMap?.img!==ground || window.tileEditor)return;
        changeCut('whole');
        if(buildingMatteResult?.status==='rejected')throw Error(buildingMatteResult.reason);
        if(!parts.length)throw Error('Empty building');
        const asset={...makeAsset(parts[0].img),photo:true,autoRoof:true,keepContour:true,backgroundRemoval:buildingMatteResult?.metadata};
        parts=[];sourcePic=null;
        const id=assets.push(asset)-1;
        // The playable range is the inner 80% of the texture.
        const m=entry.placement;
        const matrixPlacement=m&&[m.left,m.top,m.width,m.depth].every(Number.isFinite);
        if(matrixPlacement && (m.left<0||m.top<0||m.width<=0||m.depth<=0||m.left+m.width>1||m.top+m.depth>.9))
          throw Error('Building footprint exceeds planned map or bottom approach');
        const north=entry.facing==='N'||entry.rotation===2;
        const front=matrixPlacement?(north?m.top:m.top+m.depth):north?Math.min(.74,Math.max(.60,entry.v)):Math.min(.25,Math.max(.12,entry.v));
        const z=(front-.5)*Z*1.6;
        // Match manual photo placement. Keep the reserved depth on planned maps.
        const w=defaultBuildingWidth(asset);
        const depth=matrixPlacement ? 100*m.depth*Z*1.6/w : 54;
        placed.push({id,sceneObjectId:entry.id,buildingSceneId:entry.building_scene_id,
          name:entry.name,sceneBuilding:true,matrixPlacement:!!matrixPlacement,rot:north?2:0,
          x:matrixPlacement?(m.left+m.width/2-.5)*X*1.8:(entry.u-.5)*X*1.8,z,
          w,depth,photo:true,autoRoof:true,keepContour:true,cw:asset.foot,cd:depth,lit:36});
        renderAssets();renderPlaced();R.shadowMap.needsUpdate=true;
      }catch(error){console.warn('Tile building unavailable',entry?.id,error)}
      finally{if(url)URL.revokeObjectURL(url)}
    }
  }
  window.tile={
    append:chunk=>{chunks.push(chunk)},
    start:async (args,buildings=[])=>{
      try{
        document.body.classList.add('play');$('panel').hidden=true;
        const src='data:image/png;base64,'+chunks.join('');chunks=[];
        await loadGround(src);
        if(!terrainMap||terrainMap.img.src!==src)throw Error('Ground load failed');
        baseImage=terrainMap.img;
        // Keep off-centre actors readable during gameplay.
        lens[1]=playLens;
        lens[0]=56;
        if(!film)applyFilm(true);
        displayGrades();
        changeCamera(Number.isFinite(args[13])?2:1);setQuality(args[6]!==false);onresize();
        update(args,true);sourceReady=true;active=true;schedule();
        if(Array.isArray(buildings))await importBuildings(buildings,terrainMap.img);
        syncBusiness();shopHighlight();updateShopLights();
        buildingsReady=true;
        const deadline=performance.now()+40000;
        while([...npcSprites.values()].some(n=>!n.settled) && performance.now()<deadline)
          await new Promise(resolve=>setTimeout(resolve,50));
        await new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve)));
        drawNpcs(0);drawScene(cam);
        send({layout:{sceneReady:true}});
      }catch(e){send({error:String(e)})}
    },
    update,edit,
    resume:()=>{if(!active){active=true;schedule()}},
    pause:()=>{if(window.tileEditor)edit(false);active=false;actorReady=false;actorTime=0}
  };
  return true;
})()
