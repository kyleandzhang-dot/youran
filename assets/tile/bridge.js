// Installed after the bundled Tile document finishes loading.
(() => {
  const send = data => window.Yoran.postMessage(JSON.stringify(data));
  // WKWebView gives local file images opaque origins. Drawing them directly
  // taints the canvas and prevents WebGL uploads. Request only what is used.
  const bundled=new Map();
  function textureUrl(name){
    if(window.location?.protocol!=='file:')return Promise.resolve(name);
    if(!bundled.has(name)){
      let resolve,reject;
      const promise=new Promise((ok,no)=>{resolve=ok;reject=no});
      const timer=setTimeout(()=>{
        bundled.delete(name);
        reject(Error('Texture timeout: '+name));
      },20000);
      bundled.set(name,{promise,resolve,timer,parts:[]});
      send({texture:name});
    }
    return bundled.get(name).promise;
  }
  function texture(name,type,part,done){
    const entry=bundled.get(name);
    if(!entry||!entry.parts)return;
    entry.parts.push(part);
    if(done){
      clearTimeout(entry.timer);
      entry.resolve('data:image/'+type+';base64,'+entry.parts.join(''));
      entry.parts=null;
    }
  }
  async function decodeBundled(name){return decode(await textureUrl(name))}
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
    slowFrames=elapsed>27?slowFrames+1:Math.max(0,slowFrames-1);
    fastFrames=elapsed<24?fastFrames+1:0;
    const next=slowFrames>=12?Math.min(2,level+1):fastFrames>=180?Math.max(0,level-1):level;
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
      values.push(Math.round(terrainY((i/64-.5)*playWidth(),(j/32-.5)*Z*1.6)*100));
    }
    return values;
  }
  addEventListener("resize",()=>{if(highDefinition===true)quality();if(current&&!window.tileEditor)camera()});
  const npcLayer=document.createElement('div');
  npcLayer.setAttribute('data-yoran-npcs','');
  npcLayer.style.cssText='position:fixed;inset:0;pointer-events:none;overflow:hidden;z-index:1';
  document.body.appendChild(npcLayer);
  const shopOutlines=new Map();
  let lastDoor="",lastPlace="",lastDoorX=0,lastDoorY=0;
  const doorPoint=new T.Vector3();
  function publishEntrance(door,index,name=""){
    if(!door && !lastDoor && !name && !lastPlace)return;
    let x=0,y=0;
    const o=placed[index],group=o&&models.children[index],art=o&&assets[o.id];
    if((door||name) && globalThis.paintedStreet && o){
      doorPoint.set(o.x,2.1,o.z).project(cam);
      x=Math.round((1+doorPoint.x)*innerWidth/2);
      y=Math.round((1-doorPoint.y)*innerHeight/2);
    }else if((door||name) && group && art){
      // Project the visible facade in both camera modes, including rotated shops.
      group.updateWorldMatrix(true,false);
      const z=o.rot===2?-(o.depth??54)*.01:0;
      x=-Infinity;
      for(const side of [-.5,.5]){
        doorPoint.set(side,.36*art.H/art.W,z).applyMatrix4(group.matrixWorld);
        doorPoint.y-=drop(doorPoint.x,doorPoint.z);
        doorPoint.project(cam);
        if(doorPoint.x>x){x=doorPoint.x;y=doorPoint.y}
      }
      x=Math.round((1+x)*innerWidth/2);
      y=Math.round((1-y)*innerHeight/2);
    }
    if(door===lastDoor && name===lastPlace && x===lastDoorX && y===lastDoorY)return;
    lastDoor=door;lastPlace=name;lastDoorX=x;lastDoorY=y;
    send({layout:{doorContact:door,nearbyPlace:name,doorAnchor:(door||name)&&((group&&art)||(continuousStreet&&o))?[x/innerWidth,y/innerHeight]:null}});
  }
  function shopHighlight(){
    let selected=-1,best=Infinity,door="",doorIndex=-1,doorDistance=Infinity;
    let labelIndex=-1,labelDistance=Infinity;
    for(let i=0;i<placed.length;i++){
      const o=placed[i];
      if(!o.sceneBuilding)continue;
      const angle=(o.rot||0)*Math.PI/2;
      const u=(px-o.x)*Math.cos(angle)-(pz-o.z)*Math.sin(angle);
      const v=(pz-o.z)*Math.cos(angle)+(px-o.x)*Math.sin(angle);
      const box=buildingCollider(o);
      const dx=Math.max(0,Math.abs(u)-box.half);
      const dz=Math.max(0,v-box.front,box.back-v);
      // Use the same contact tolerance as the outline, on the front facade only.
      const approach=v-box.front;
      // Preview a name near the facade without widening its entrance trigger.
      const nearFacade=continuousStreet ? Math.abs(u)<=26 && approach>=-1 && approach<=20
        : dx<=2 && approach>=-.1 && approach<=5;
      const distance=Math.hypot(u,approach);
      if(nearFacade && o.name && distance<labelDistance){labelIndex=i;labelDistance=distance}
      if(o.closed)continue;
      const nearDoor=o.plateOnly && window.beachMask?.full ? Math.hypot(u,approach-1)<=17
        : continuousStreet ? approach>=-.1 && approach<=17 && Math.abs(u)<=22
        : approach>=-.05 && approach<=.035 && Math.abs(u)<=box.half;
      if(o.buildingSceneId && nearDoor){
        const d=Math.hypot(u,approach);
        if(d<doorDistance){doorDistance=d;door=o.buildingSceneId;doorIndex=i}
      }
      const score=Math.hypot(dx,dz);
      // Same collider as blocked(), with only numerical tolerance.
      if(score>.035)continue;
      if(score<best){best=score;selected=i}
    }
    for(const [body,outline] of shopOutlines){
      if(plate?.visible||body.parent!==models){
        body.remove(outline);
        outline.geometry.dispose();outline.material.dispose();shopOutlines.delete(body);
      }else outline.visible=body.userData.i===selected;
    }
    const o=placed[selected],body=o?models.children[selected]:null;
    // Facade pixels, from the apartment entrance to the foot of the stairs.
    if(!continuousStreet && plate?.visible && !window.tileEditor && pz<=0){
      const u=(px+X)*plate.userData.pixelsPerUnit;
      if(u>=1430 && u<=1925)door='local-room-202';
    }
    if(window.tileEditor)door="";
    const index=window.tileEditor?-1:doorIndex>=0?doorIndex:labelIndex;
    publishEntrance(door,index,placed[index]?.name||"");
    if(!o||!body||window.tileEditor)return;
    if(!plate?.visible&&!shopOutlines.has(body)){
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
  }
  function drawWithPortraits(){
    drawScene(cam);
  }
  const npcSprites=new Map(),staffSprites=new Map(),playerSprites=new Map();
  let lastReady;
  function readyNpcs(){
    const ids=[...npcSprites].filter(([,n])=>n.ready).map(([id])=>id);
    const player=playerSprites.get('player');
    if(player?.ready && player.spec.pose)ids.push('@player');
    const key=JSON.stringify(ids);
    if(key===lastReady)return;
    lastReady=key;
    send({npcReady:ids});
  }
  let portraitSerial=0;
  function removePortrait(n){
    removeNpcShadow(n);
    n.img.remove();
    n.contact.remove();
    n.filter?.remove();
  }

  // Keep the source image intact, even when its CDN disallows pixel reads.
  // The offset alpha mask lights only the silhouette facing the shop.
  function portraitEffects(img){
    const id='yoran-portrait-'+(++portraitSerial);
    const filter=document.createElementNS('http://www.w3.org/2000/svg','svg');
    filter.setAttribute('width',0);
    filter.setAttribute('height',0);
    filter.style.position='absolute';
    filter.innerHTML=`<defs><filter id="${id}" color-interpolation-filters="sRGB">
      <feColorMatrix in="SourceGraphic" type="matrix" result="base"/>
      <feOffset in="SourceAlpha" result="inset"/>
      <feFlood flood-color="#ffd69a" result="warm"/>
      <feComposite in="warm" in2="inset" operator="out" result="edge"/>
      <feComposite in="edge" in2="base" operator="atop"/>
    </filter></defs>`;
    npcLayer.append(filter);
    img.style.filter='url(#'+id+')';
    return {filter,matrix:filter.querySelector('feColorMatrix'),
      offset:filter.querySelector('feOffset'),flood:filter.querySelector('feFlood')};
  }
  function lightFallback(n,tone,height,flip){
    const {r,g,b,rim}=tone;
    const values=[r,g,b].map(v=>v.toFixed(3));
    const key=values.join(',');
    if(n.grade!==key){
      n.grade=key;
      const [red,green,blue]=values;
      n.matrix.setAttribute('values',`${red} 0 0 0 0  0 ${green} 0 0 0  0 0 ${blue} 0 0  0 0 0 1 0`);
    }
    const opacity=(Math.abs(rim)*.075).toFixed(2);
    const shift=(-Math.sign(rim)*flip*height*.014).toFixed(1);
    if(n.shift!==shift){n.offset.setAttribute('dx',shift);n.shift=shift}
    if(n.rim!==opacity){n.flood.setAttribute('flood-opacity',opacity);n.rim=opacity}
  }
  function positionContact(n,x,y,height){
    const style=n.contact.style;
    style.left=x+'px';style.top=y+'px';
    const width=n.spec.pose==='sleep' ? .85*n.img.naturalWidth/n.img.naturalHeight : .45;
    style.width=height*width+'px';style.height=height*.105+'px';
    style.opacity=n.spec.opacity??1;
    style.zIndex=String(Math.round(y)-1);
  }
  function syncNpcs(list=[],sprites=npcSprites){
    const notifyReady=()=>{if(sprites===npcSprites||sprites===playerSprites)readyNpcs()};
    const ids=new Set(list.map(n=>n.id));
    for(const [id,n] of sprites)if(!ids.has(id)){removePortrait(n);sprites.delete(id)}
    for(const spec of list){
      let n=sprites.get(spec.id);
      // Keep the last visible sprite until its replacement is decoded.
      if(n?.ready && n.url!==spec.url){
        if(n.pending?.spec.url===spec.url){n.pending.spec=spec;continue}
        const pending=n.pending={spec};
        const img=document.createElement('img');
        img.crossOrigin='anonymous';
        img.onload=()=>{
          if(sprites.get(spec.id)!==n||n.pending!==pending)return;
          removeNpcShadow(n);
          n.filter?.remove();n.filter=null;
          img.style.cssText=n.img.style.cssText;
          img.style.visibility='hidden';img.style.filter='';
          n.img.replaceWith(img);
          n.img=img;n.spec=pending.spec;n.url=spec.url;n.pending=null;
          drawNpcs(0);notifyReady();
        };
        img.onerror=()=>{
          if(n.pending!==pending)return;
          if(img.hasAttribute('crossorigin')){
            img.removeAttribute('crossorigin');img.src=spec.url;
          }else console.warn('Portrait change failed, retaining previous pose',spec.id);
        };
        img.src=spec.url;
        continue;
      }
      if(n)n.pending=null;
      if(n&&n.url!==spec.url){removePortrait(n);sprites.delete(spec.id);n=null}
      if(!n){
        const img=document.createElement('img');
        const contact=document.createElement('div');
        contact.style.cssText='position:absolute;pointer-events:none;transform:translate(-50%,-50%);background:radial-gradient(ellipse 29% 20%,rgba(21,16,12,.49),transparent),radial-gradient(ellipse closest-side,rgba(29,22,20,.32),rgba(29,22,20,.14) 55%,transparent)';
        npcLayer.appendChild(contact);
        n={img,contact,url:spec.url,x:(spec.u-.5)*playWidth(),z:(spec.v-.5)*Z*1.6,ready:false};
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
  function actorPerspective(z){
    return plate?.visible ? plate.userData.landscape?.scaleAt(z) ?? 1 : 1;
  }
  let portraitHeight=8.9*1.05*1.38;
  const playLens=36;
  const npcPoint=new T.Vector3();
  function actorStep(actor,dx,dz,scale){
    const distance=Math.hypot(dx,dz),stride=scale*3.35;
    if(distance<.001||distance>stride*1.5)return;
    actor.footTravel=(actor.footTravel||0)+distance;
    if(actor.footTravel<stride)return;
    actor.footTravel%=stride;
    actor.leftFoot=!actor.leftFoot;
    const side=(actor.leftFoot?1:-1)*scale*.58/distance;
    footFX.land(actor.x+dz*side,actor.z-dx*side,Math.atan2(dx,dz),scale,true);
  }
  // A standing portrait has two orientations. Keep its last horizontal
  // direction through vertical steps and small collision corrections.
  function portraitFlip(n,dx,dz){
    if(n.flip==null)n.flip=n.spec.facing==='W'?-1:1;
    if(Math.abs(dx)>.002 && Math.abs(dx)>.24*Math.abs(dz)){
      const sign=Math.sign(dx);
      n.turn=sign===Math.sign(n.turn)?n.turn+dx:dx;
      if(Math.abs(n.turn)>.18)n.flip=sign;
    }else if(Math.abs(dz)<.002 && (n.spec.facing==='E'||n.spec.facing==='W')){
      if(n.spec.speakingPair||n.spec.facing!==n.lastFacing)n.flip=n.spec.facing==='W'?-1:1;
      n.turn=0;
    }
    n.lastFacing=n.spec.facing;
    return n.flip;
  }
  function drawNpcs(dt){
    if(indoors)return;
    npcLayer.style.display=window.tileEditor?'none':'block';
    for(const sprites of [npcSprites,staffSprites,playerSprites])for(const n of sprites.values()){
      if(!n.ready)continue;
      const s=n.spec,tx=(s.u-.5)*playWidth(),rawZ=(s.v-.5)*Z*1.6;
      // Full-frame routes are validated by Flutter. Re-snapping each tween
      // along a column would jump across the raft when skirting its edge.
      const tz=plate?.visible&&!window.beachMask?.full?limitPlateZ(rawZ,-20,43,tx):rawZ;
      const k=1-Math.exp(-dt*18);
      const oldX=n.x,oldZ=n.z;
      if(sprites===playerSprites){
        // Manual walking stays local. Ease the 25Hz scripted approach packets.
        const drive=current?.[9], gap=Math.hypot(px-n.x,pz-n.z);
        n.approaching=!!drive?.[8] || (n.approaching && !drive?.[0] && !drive?.[1] && gap>.025);
        const ease=n.approaching && gap<12 ? k : 1;
        n.x+=(px-n.x)*ease;n.z+=(pz-n.z)*ease;
      }
      else{
        const dx=(tx-n.x)*k,dz=(tz-n.z)*k;
        n.x+=dx;n.z+=dz;
        if(window.plateWalkRange&&!window.beachMask?.full)n.z=limitPlateZ(n.z,-20,43,n.x);
        if((s.opacity??1)>.5)actorStep(n,dx,dz,traveller.scale.y);
      }
      if(!n.shadowChecked){makeNpcShadow(n);n.shadowChecked=true}
      npcPoint.set(n.x,Math.max(terrainY(n.x,n.z),sea)-drop(n.x,n.z),n.z).project(cam);
      const x=(npcPoint.x+1)*innerWidth/2,y=(1-npcPoint.y)*innerHeight/2;
      const height=portraitHeight*actorPerspective(n.z)*(n.spec.heightRatio??1)*Math.cos(pitch)*innerHeight/dist;
      const dxWalk=n.x-oldX,dzWalk=n.z-oldZ;
      const depthWalk=dxWalk*Math.sin(yaw)+dzWalk*Math.cos(yaw);
      let flip=portraitFlip(n,dxWalk*Math.cos(yaw)-dzWalk*Math.sin(yaw),depthWalk);
      let lookDepth=null;
      if(s.speakingPair && s.look && Math.hypot(dxWalk,dzWalk)<.001){
        const peer=s.look==='player'?{x:px,z:pz}:npcSprites.get(s.look);
        if(peer){
          const dx=peer.x-n.x,dz=peer.z-n.z,len=Math.hypot(dx,dz);
          if(len>.001){
            const side=dx*Math.cos(yaw)-dz*Math.sin(yaw);
            if(Math.abs(side)>.001)flip=n.flip=Math.sign(side);
            lookDepth=Math.max(-1,Math.min(1,(dx*Math.sin(yaw)+dz*Math.cos(yaw))/len));
          }
        }
      }
      const stride=n.stride=(n.stride||0)+((s.stride||0)-(n.stride||0))*(1-Math.exp(-dt*19));
      const baseTone=portraitTone(n.x,n.z);
      const tone=s.speaking?{...baseTone,r:baseTone.r*1.07,g:baseTone.g*1.06,b:baseTone.b*1.04}:baseTone;
      positionContact(n,x,y,height);
      const moving=Math.hypot(n.x-oldX,n.z-oldZ)>.001||Math.abs(stride)>.01;
      const stretch=window.YoranCrowd.breathScale(n,s.id,dt,moving,current?.[12],s.pose);
      const map=n.caster?.material.map;
      const travel=Math.hypot(n.x-oldX,n.z-oldZ);
      window.YoranMotion?.setStyle?.(map,current?.[12]?.characterStyle);
      window.YoranMotion?.tick(map,dt,travel,portraitHeight*actorPerspective(n.z)*(s.heightRatio??1),current?.[12]?.paused,travel?depthWalk/travel:0,pitch,flip,lookDepth);
      updateNpcShadow(n,stretch);
      if(n.caster.userData.grade){
        const field=plate?.userData.landscape?.foreground;
        field?.attach(n.caster.material);
        if(roadReflection()&&!n.caster.userData.reflection)
          n.caster.userData.reflection=window.YoranCrowd.reflect(T,n.caster,n.bottom);
        n.caster.userData.reflection?.update(roadReflection());
        n.caster.userData.grade(tone,flip,s.opacity??1);
        continue;
      }
      // Cross-origin images without pixel access cannot be uploaded to WebGL.
      if(!n.filter)Object.assign(n,portraitEffects(n.img));
      const width=height*n.img.naturalWidth/n.img.naturalHeight;
      n.img.style.width=width+'px';n.img.style.height=height+'px';
      n.img.style.visibility='visible';n.img.style.opacity=s.opacity??1;
      lightFallback(n,tone,height,flip);
      n.img.style.zIndex=String(Math.round(y));
      n.img.style.transform='translate('+(x-width/2)+'px,'+(y-height*(1-n.bottom*stretch+.018*Math.abs(stride)))+'px) rotate('+(stride*.023)+'rad) scale('+flip+','+stretch+')';
    }
  }
  let actorReady=false, actorTime=0, lastWarp=-1;
  // The game and shadow maps stay in flat coordinates. Only the colour pass
  // rolls away, with a level area around the walker. Match ThreeProjection.
  const bend={value:new T.Vector3()};
  const bentMaterials=new WeakSet();
  const rolling=()=>!window.tileEditor && current?.[20]==='curve' && current[19];
  function drop(x,z){
    if(!rolling())return 0;
    const u=Math.max(0,Math.abs(x-px)-9),v=Math.max(0,Math.abs(z-pz)-9);
    return .00085*u*u+.0015*v*v;
  }
  function bendMaterial(mat,anchor){
    if(!mat||bentMaterials.has(mat))return;
    bentMaterials.add(mat);
    const compile=mat.onBeforeCompile,key=mat.customProgramCacheKey();
    mat.customProgramCacheKey=()=>key+(anchor?'-rolling-frontage':'-rolling');
    mat.onBeforeCompile=function(shader,renderer){
      compile.call(this,shader,renderer);
      const project='#include <project_vertex>';
      const direct='gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);';
      const standard=shader.vertexShader.includes(project);
      if(!standard&&!shader.vertexShader.includes(direct))return;
      shader.uniforms.streetBend=bend;
      if(anchor){
        shader.uniforms.frontageAnchor={value:anchor};
        shader.vertexShader='uniform vec3 frontageAnchor;\n'+shader.vertexShader;
      }
      shader.vertexShader='uniform vec3 streetBend;\n'+shader.vertexShader.replace(standard?project:direct,
        (standard?project:'vec4 mvPosition=modelViewMatrix*vec4(position,1.);')+`
        vec2 streetXZ=(cameraPosition+mvPosition.xyz*mat3(viewMatrix)).xz;
        ${anchor?`float rise=(modelMatrix*vec4(position,1.)).y-frontageAnchor.y;
        streetXZ=mix(streetXZ,frontageAnchor.xz,smoothstep(0.,9.,rise));`:''}
        vec2 deltaStreet=max(abs(streetXZ-streetBend.xy)-9.,vec2(0.));
        mvPosition.xyz-=viewMatrix[1].xyz*(streetBend.z*dot(deltaStreet*deltaStreet,vec2(.00085,.0015)));
        gl_Position=projectionMatrix*mvPosition;
        `);
    };
    mat.needsUpdate=true;
  }
  function bindCurve(node){
    if(!node.isMesh&&!node.isLine)return;
    if(Array.isArray(node.material))node.material.forEach(bendMaterial);
    else {
      const parent=node.parent;
      const anchor=parent?.parent===models&&placed[parent.userData.i]?.sceneBuilding?parent.position:null;
      bendMaterial(node.material,anchor);
    }
  }
  let district=null;
  function syncDistrict(){
    if(!district)return;
    const visible=district.generated?!window.tileEditor:rolling();
    if(district.group.visible===visible)return;
    district.group.visible=visible;
    window.streetDistrict=visible?district:null;
    R.shadowMap.needsUpdate=true;
    reportLayout();
  }
  const orbitFocus=new T.Vector3();
  // Track actual travel rather than joystick intent, so pushing against a
  // wall settles the camera. Two smoothing stages soften direction changes.
  let streetLead=0,streetDirection=0,streetLag=0,streetHold=0;
  function resetStreetCamera(){
    streetLead=streetDirection=streetLag=streetHold=0;
  }
  function updateStreetLead(dt,dx,dz){
    const responseDt=dt*.85;
    const distance=Math.hypot(dx,dz);
    const direction=distance>.0001?dx/distance:0;
    const span=dist*innerWidth/innerHeight;
    // Filter the centre separately. Limit lag on narrow portrait screens.
    streetLag=clamp((streetLag-dx)*Math.exp(-responseDt*6),-span*.055,span*.055);
    if(Math.abs(direction)>.18)streetHold=.36;
    else streetHold=Math.max(0,streetHold-dt);
    if(!streetHold||Math.abs(direction)>.18)
      streetDirection+=(direction-streetDirection)*(1-Math.exp(-responseDt*3.2));
    const ease=1-Math.exp(-responseDt*(streetHold?2.7:2));
    streetLead+=clamp((streetDirection-streetLead)*ease,-responseDt*1.15,responseDt*1.15);
    if(Math.abs(streetLag)<.002)streetLag=0;
    if(!streetHold&&Math.abs(streetLead)+Math.abs(streetDirection)<.004)streetLead=streetDirection=0;
  }
  function orbitTarget(){
    const ahead=streetLag+streetLead*Math.min(27,dist*innerWidth/innerHeight*.085);
    const mix=current[14]||0;
    if(rolling()){
      target.set(px+ahead,9,pz-10);
    }else if(plate?.visible){
      // Keep the street framed within the painting centred on the plate.
      const limit=Math.max(0,X-1-dist*.5*innerWidth/innerHeight);
      const halfDepth=dist*.5/Math.sin(current[3]);
      const travel=Math.max(0,plate.geometry.parameters.height/2-1-halfDepth);
      const centreZ=clamp(pz-halfDepth*.44,plate.position.z-travel,plate.position.z+travel);
      const layer=plate.userData?.landscape;
      const lead=layer ? 0 : ahead;
      let focusX=clamp(px+lead,-limit,limit);
      if(layer){
        // Ease into the overscan only at the exit. Leave the walker visible
        // even when the playable mask reaches the very last source pixel.
        const edge=T.MathUtils.smoothstep(Math.abs(px),X-32,X);
        focusX+=Math.sign(px)*edge*14;
      }
      target.set(focusX,2.1,centreZ);
    }else if(current[19]===true && Array.isArray(current[8]))target.set(...current[8]);
    else target.set(px*(1-mix),(terrainY(px,pz)+4.6)*(1-mix)+18*mix,pz*(1-mix));
    orbitFocus.set(target.x,terrainY(target.x,target.z)+4.6,target.z);
  }
  // Integrate the actual focus displacement, including coast and edge clamps.
  // Keep the offset in screen units so resizing never jumps the rain field.
  function moveWeather(dx,dy,dz,dt){
    const motion=weatherFX.uniforms.streetMotion.value;
    if(!dt||!weatherFX.particles.visible){motion.set(0,0,0);return}
    const m=cam.matrixWorld.elements;
    const right=(dx*m[0]+dy*m[1]+dz*m[2])/dist;
    const up=(dx*m[4]+dy*m[5]+dz*m[6])/dist;
    motion.x-=right*innerHeight/innerWidth;
    motion.y-=up;
    motion.z+=(clamp(right/dt,-.55,.55)-motion.z)*(1-Math.exp(-dt*12));
  }
  function camera() {
    const [u,v,zoom,depth]=current;
    // Only explicit spawns and scripted moves can reposition the walker.
    // Echoed Flutter coordinates must never rewind the game by a frame.
    const drive=current[9];
    traveller.visible=Array.isArray(drive);
    const spawn=!actorReady || !drive || lastWarp!==current[10];
    if(spawn){
      const step=actorReady && drive && drive[8] && lastWarp!==current[10];
      if(!step)resetStreetCamera();
      if(drive)moveWeather(0,0,0,0);
      if(drive&&!step)resetChase();
      px=(u-.5)*playWidth(); pz=(v-.5)*Z*1.6;
      if(plate?.visible)pz=limitPlateZ(pz,-20,44,px);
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
    const [rays,reduceMotion,radius=8.232]=data;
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
        uniforms:{phase:{value:0},rings:{value:3},voiceRadius:{value:radius}},
        transparent:true,depthTest:true,depthWrite:false,side:T.DoubleSide,
        vertexShader:`
          varying vec2 wave;
          void main(){
            wave=uv;
            gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);
          }`,
        fragmentShader:`
          varying vec2 wave;
          uniform float phase, rings, voiceRadius;
          void main(){
            float r=wave.x, front=wave.y;
            // A body-sized pulse, independent of the outer hearing perimeter.
            float local=r*voiceRadius;
            float taper=smoothstep(.08,.36,local)*(1.-smoothstep(.91,1.,local));
            float rim=exp(-pow(abs(local-.90)*15.,2.));
            float ripple=exp(-pow(abs(local-phase)*13.,2.));
            float glow=max(rim,ripple);
            float a=taper*(.10+.06*front+glow*(.36+.23*front));
            vec3 light=vec3(1.);
            // Let quieter echoes trace the actual clipped listening area.
            float w=max(.008,1.35*fwidth(r));
            float edge=exp(-pow(abs(r-.985)/w,2.));
            float echo=abs(fract(rings*r-phase+.5)-.5)/rings;
            float outer=exp(-pow(echo/(1.45*w),2.))*smoothstep(.28,.50,r)*(1.-smoothstep(.72,.97,r));
            // A neutral shadow keeps the white rim visible on pale paving.
            float backing=.42*exp(-pow(abs(r-.985)/(2.4*w),2.));
            float distant=max((.52+.26*front)*edge,(.21+.15*front)*outer);
            float bright=max(a,distant);
            float shade=smoothstep(.01,.12,backing)*(1.-smoothstep(.1,.75,edge));
            vec3 color=mix(light,vec3(.08),shade);
            gl_FragColor=vec4(color,max(bright,backing));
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
    const cx=(current[0]-.5)*playWidth(),cz=(current[1]-.5)*Z*1.6;
    for(let i=0;i<count;i++){
      const dx=rays[i*2]/100,dz=rays[i*2+1]/100;
      const strength=Math.min(1,Math.hypot(dx,dz)/(8.9*1.05*radius*1.45));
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
  let pedestrianAtlas;
  function pedestrians(dt,elapsed,moving){
    const spec=current?.[17];
    if(spec?.paused){crowdElapsed=0;return}
    if(!buildingsReady||!spec||!window.YoranCrowd||
       (!(spec.count&&spec.types?.length)&&!placed.some(o=>o.streetCall&&!o.closed))){
      if(crowd)resetCrowd();
      return;
    }
    if(spec.key!==crowdKey){
      resetCrowd();crowdKey=spec.key;
      const width=playWidth(),depth=Z*1.6;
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
        width,depth,doors,portraitHeight,painted:!!plate?.visible,actorScale:traveller.scale.y,pedestrianAtlas,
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
        portraitTone,
        roadReflection,actorStep,
        projectedDrop:drop,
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
  let lastRoomCast;
  let room202=null,roomLoading=false,indoors=false,atRoomExit=false;
  function syncRoom(requested){
    if(indoors===requested)return;
    indoors=requested;
    lastRoomCast=null;
    atRoomExit=false;
    npcLayer.style.display=indoors?'none':'block';
    actorTime=0;
    if(!indoors){
      room202?.leave();
      cameraDirty=true;
      pendingReport=true;
    }else if(room202){
      room202.reset();
    }else if(!roomLoading){
      roomLoading=true;
      const layout=current[21]?.layout;
      window.createRoom202(T,layout?fetchArt:decodeBundled,decodeBundled,layout,baseImage).then(room=>{
        room202=room;
        room.reset();
        if(layout){
          send({layout:room.layout});
          send({layout:{sceneReady:true}});
        }
      }).catch(error=>{
        console.error('202 apartment unavailable',error);
        if(indoors)send({layout:{room202Failed:true}});
      }).finally(()=>{roomLoading=false});
    }
  }
  let settleUntil=0;
  function tick(t){
    scheduled=false;
    if(!active||window.tileEditor)return;
    const drive=current?.[9];
    const dt=actorTime ? Math.min(.08,(t-actorTime)*.001) : 0;
    if(indoors){
      actorTime=t;
      if(room202&&!document.hidden){
        advanceEnvironment(dt);
        room202.render(R,dt,drive,current[21],current[12],visualNight,t,lightning(t));
        if(t-last>80){
          last=t;
          const [x,y]=room202.position;
          const roomPeople=room202.people;
          const roomHeads=room202.heads;
          const roomReceipts=room202.receipts;
          const signature=JSON.stringify([roomPeople,roomHeads,roomReceipts]);
          if(lastRoomCast!==signature){
            lastRoomCast=signature;
            send({layout:{roomPeople,roomHeads,roomReceipts,roomExit:room202.exit,sceneId:current[21].sceneId}});
          }
          if(current[21].layout && (current[0]!==x/1024 || current[1]!==y/512))
            send({walk:[x/1024,y/512,current[10],0,0,0,null]});
        }
        if(atRoomExit!==room202.atExit){
          atRoomExit=room202.atExit;
          send({layout:{room202Exit:atRoomExit}});
        }
      }
      schedule();
      return;
    }
    const walking=drive && (drive[0]||drive[1]||drive[8]);
    // Finish the longest release before throttling idle scenery.
    if(walking)settleUntil=t+280;
    if((cameraDirty||walking||t<settleUntil||(drive&&trackT)||t-last>=32)&&!document.hidden){
      if(walking||cameraDirty){
        if(t-lastInteraction>250)slowFrames=fastFrames=0;
        lastInteraction=t;
        adaptQuality(t,actorTime?t-actorTime:0);
      }
      const frameElapsed=actorTime?t-actorTime:0,interacting=!!(walking||cameraDirty);
      actorTime=t;
      const x=px,z=pz;
      if(drive){
        if(plate?.visible){
          traveller.scale.setScalar(3.1); // Keep player size independent of terrain depth.
        }
        // Camera easing must not steer a straight walk into a wall.
        moveActor(dt,drive,plate?.visible && plate.userData.landscape ? current[13] : null);
        const foreground=plate?.visible && plate.userData.landscape?.foreground;
        if(foreground)foreground.walkerRow.value=384+2*pz;
        // Resolve movement, collision and follow before rendering this frame.
        const tx=target.x,ty=target.y,tz=target.z;
        if(Number.isFinite(current[13])){
          if(!plate?.userData.landscape && (plate?.visible||rolling()))updateStreetLead(dt,px-x,pz-z);
          orbitTarget();
          moveWeather(target.x-tx,target.y-ty,target.z-tz,dt);
        }
        else {
          followWalk(dt,px-x,pz-z,true);
          const frame=current[12]?.conversation;
          if(frame && dt>0){
            const [u,v,weight]=frame;
            const limit=Math.max(0,X-dist*.5*innerWidth/innerHeight);
            const ease=(1-Math.exp(-dt*8))*weight;
            target.x+=(clamp((u-.5)*playWidth(),-limit,limit)-target.x)*ease;
            target.z+=((v-.5)*Z*1.6-6-target.z)*ease;
          }
        }
        if(tx!==target.x||ty!==target.y||tz!==target.z){
          view();cam.clearViewOffset();cam.updateProjectionMatrix();
          pendingReport=true;
        }
        pendingReport ||= px!==x||pz!==z;
        if(pendingReport && (t-lastReport>=30 || !walking)){
          send({walk:[px/(playWidth())+.5,pz/(Z*1.6)+.5,lastWarp,target.x,target.y,target.z,traveller.userData.walkYaw??null]});
          lastReport=t;pendingReport=false;
        }
      }
      if(!drive){
        footFX.tick(dt);
      }
      cameraDirty=false;
      const animate=t-last>=32;
      const windStep=last?Math.min(.08,(t-last)*.001):.033;
      if(animate)last=t;
      if(animate){
        if(plate?.visible)plate.userData.landscape?.update(windStep,current[12]);
        const motion=$('motion').classList.contains('on');
        if(motion||weatherFX.particles.visible)wind.value+=windStep;
        if(motion){water.material.uniforms.time.value=wind.value;drift(wind.value)}
      }
      voiceWave(t);
      advanceEnvironment(dt);
      updateShopLights();pedestrians(dt,frameElapsed,interacting);drawNpcs(dt);
      if(lightning(t)){
        const intensity=sky.intensity;sky.intensity=intensity+1.8;drawWithPortraits();sky.intensity=intensity;
      }else drawWithPortraits();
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
    // Side light keeps the tall shop row from shading the whole pavement.
    lighting=[period,window.paintedStreet?253:225,mix([46,24,34]),mix(presets.map(v=>v[2])),mix([15,35,75]),night];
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
  function lightning(t){return storm && Math.sin(t*.0009)>.996}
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
    const painted=plate?.visible;
    lampWeights.clear();
    let lightingChanged=false;
    for(const o of placed){
      if(!o.sceneBuilding)continue;
      const lit=painted ? !!(paintedDoors[o.buildingSceneId] && !o.closed && visualNight)
                        : !!(shopStrength(o)&&shopWindowMap(assets[o.id]));
      if(o.windowLit!==lit){o.windowLit=lit;lightingChanged=true}
      if(!lit)continue;
      const a=(o.rot||0)*Math.PI/2,s=Math.sin(a),c=Math.cos(a);
      const distance=Math.hypot(px-o.x-s*7,pz-o.z-c*7);
      if(painted||distance<34)candidates.push({o,s,c,distance});
    }
    // Report changes in actual window illumination without resetting the crowd.
    if(lightingChanged&&lastLayout&&!window.tileEditor){
      lastLayout.buildings=placed.filter(o=>o.sceneBuilding).map(buildingWorldLayout);
      send({layout:lastLayout});
    }
    if(!painted||continuousStreet)candidates.sort((a,b)=>a.distance-b.distance);
    const count=Math.min(painted?3:highDefinition?2:1,candidates.length);
    while(shopLamps.length<count)shopLamps.push(makeLamp());
    for(let i=0;i<shopLamps.length;i++){
      const lamp=shopLamps[i],next=i<count?candidates[i]:null;
      if(lamp.visible!==!!next||lamp.userData.shop!==next?.o){
        lamp.visible=!!next;lamp.userData.shop=next?.o;R.shadowMap.needsUpdate=true;
      }
      if(!next)continue;
      const {o,s,c,distance}=next;
      // The painted street uses a different world scale. Keep lighting on the
      // moving actors without allocating additional shadow maps for the plate.
      lamp.castShadow=!painted;
      lamp.distance=painted?109:32;
      lamp.angle=painted?1.12:1.01;
      lamp.penumbra=painted ? .93 : .68;
      lamp.color.setHex(painted?paintedDoors[o.buildingSceneId].color:0xffc17b);
      if(painted){
        lamp.position.set(o.x,46,-19);
        lamp.target.position.set(o.x,0,14);
        lamp.intensity=6800*visualNight;
        continue;
      }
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
    n.shadowChecked=false;
    S.remove(n.caster);
    n.caster.geometry.dispose();
    n.caster.userData.reflection?.dispose();
    n.caster.customDepthMaterial?.dispose();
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
    // The small mask measures the foot baseline without resizing the texture.
    n.bottom=0;
    let pixels;
    try{
      ctx.drawImage(n.img,0,0,canvas.width,256);
      pixels=ctx.getImageData(0,0,canvas.width,256).data;
    }catch{
      canvas.width=96;
    }
    if(pixels&&pixels.some((v,i)=>i%4===3&&v<64)){
      for(let y=255;y>=0;y--){
        let count=0;
        for(let x=0;x<canvas.width;x++)if(pixels[(y*canvas.width+x)*4+3]>=96)count++;
        if(count>=Math.max(2,canvas.width*.012)){n.bottom=(255-y)/256;break}
      }
    }else{
      // Opaque portraits or CDN restrictions: fall back to a human silhouette.
      canvas.width=96;
      ctx.fillStyle='#fff';
      for(const [x,y,w,h] of [[48,28,19,27],[48,95,33,55],[33,192,13,64],[63,192,13,64]]){
        ctx.beginPath();ctx.ellipse(x,y,w,h,0,0,Math.PI*2);ctx.fill();
      }
    }
    const mesh=pixels?window.YoranCrowd.portrait(T,n.img):
      new T.Mesh(new T.PlaneGeometry(1,1),new T.MeshBasicMaterial({
        map:new T.CanvasTexture(canvas),alphaTest:.38,colorWrite:false,depthWrite:false,side:T.DoubleSide}));
    mesh.visible=false;mesh.castShadow=true;mesh.frustumCulled=false;
    if(pixels){
      mesh.material.map.userData.painted=!!plate?.visible;
      window.YoranMotion?.bind(mesh.material.map,n.url);
    }
    S.add(mesh);n.caster=mesh;
    R.shadowMap.needsUpdate=true;
  }
  // Both layers sample the same canopy, time and storefront lights.
  function portraitTone(px,pz){
    const night=visualNight??current?.[12]?.night??0;
    const sunlit=(skyMode===0?1:.35)*(1-night);
    // Project a soft canopy footprint only for trees present on this map.
    let shade=0;
    if(!plate?.visible && sunlit>0){
      for(const tree of sources){
        const dx=px-tree.x,dz=pz-tree.z,radius=tree.w*12;
        if(Math.abs(dx)>=radius||Math.abs(dz)>=radius)continue;
        const d=(dx*dx+dz*dz)/(radius*radius);
        shade=Math.max(shade,smooth(clamp((1-d)/.85)));
      }
    }
    let illumination=0,side=0;
    const rightX=Math.cos(yaw),rightZ=-Math.sin(yaw);
    for(const lamp of shopLamps){
      if(!lamp.visible)continue;
      const x=px-lamp.position.x,z=pz-lamp.position.z;
      let light;
      if(plate?.visible){
        light=smooth(clamp(1-Math.hypot(x/64,(z-17)/68)))*night;
      }else{
        const forward=(x*(lamp.target.position.x-lamp.position.x)+z*(lamp.target.position.z-lamp.position.z))/7.75;
        const distance=Math.hypot(x,z,7);
        const cosine=(forward*7.75+7*11.5)/(distance*Math.hypot(7.75,11.5));
        light=smooth(clamp((cosine-Math.cos(lamp.angle))/.4))*lamp.intensity/(distance*distance*4);
      }
      illumination+=light;
      side-=light*(x*rightX+z*rightZ)/Math.hypot(x,z,portraitHeight*.22);
    }
    const warm=clamp(illumination);
    const dusk=4*night*(1-night)*(skyMode===0?1:.45);
    const daylight=sunlit*(1-shade);
    const light=plate?.visible && plate.userData?.groundLight;
    const tint=light ? light(px,pz) : [1,1,1];
    return {
      r:(.48+.24*(1-night)+.15*daylight+.09*dusk+.28*warm)*tint[0],
      g:(.53+.19*(1-night)+.14*daylight+.035*dusk+.17*warm)*tint[1],
      b:(.63+.12*(1-night)+.09*daylight-.055*dusk+.045*warm)*tint[2],
      rim:side/Math.max(1,illumination),
    };
  }
  function updateNpcShadow(n,stretch){
    const enabled=(n.spec.opacity??1)>.1&&!window.tileEditor;
    if(enabled&&!n.caster)makeNpcShadow(n);
    const mesh=n.caster;
    if(mesh){
      if(mesh.visible!==enabled)R.shadowMap.needsUpdate=true;
      mesh.visible=enabled;
      if(enabled){
        const h=portraitHeight*actorPerspective(n.z)*(n.spec.heightRatio??1),image=mesh.material.map.image;
        const paddedHeight=h*(mesh.material.map.userData?.walkPadding??1);
        const w=paddedHeight*image.width/image.height*(mesh.userData.grade?Math.cos(pitch):1);
        const stride=mesh.material.map.userData?.walk?0:n.stride||0;
        const y=Math.max(terrainY(n.x,n.z),sea)+.06+h*(.5-n.bottom+.018*Math.abs(stride));
        mesh.rotation.z=-stride*.023;
        const sx=n.flip*w;
        // Keep drawing at display cadence; shadow updates have their own budget.
        const now=performance.now();
        if(mesh.scale.x!==sx || mesh.rotation.y!==yaw ||
           (now-(n.shadowAt??-Infinity)>=(touch?66:32) &&
            Math.hypot((n.shadowX??Infinity)-n.x,(n.shadowZ??0)-n.z,(n.shadowBaseY??0)-y)>.025)){
          n.shadowAt=now;n.shadowX=n.x;n.shadowZ=n.z;n.shadowBaseY=y;
          R.shadowMap.needsUpdate=true;
        }
        mesh.position.set(n.x,y+h*(stretch-1)*(.5-n.bottom),n.z);
        mesh.rotation.y=yaw;
        mesh.scale.set(sx,paddedHeight*stretch,1);
      }
    }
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
    const box=buildingCollider(o),width=playWidth(),length=Z*1.6,angle=(o.rot||0)*Math.PI/2;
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
        const x=((i+.5)/32-.5)*playWidth(),z=((j+.5)/32-.5)*Z*1.6;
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
  // Door centres and lit storefronts in source pixels from the left edge of the Asagaya painting.
  const streetPixelsPerUnit=4;
  const plateCenterZ=-102;
  // Foot coordinates are measured on the displayed source, before camera zoom.
  function plateWalkBounds(street,height){
    const band=street?.walk_band_px;
    if(!Array.isArray(band)||band.length!==2||!band.every(Number.isFinite)||
       band[0]<0||band[1]>height||band[1]<=band[0])return null;
    return band.map(y=>plateCenterZ+(y-height/2)*2/streetPixelsPerUnit);
  }
  function limitPlateZ(z,lo,hi,x=0){
    if(window.beachMask)return window.beachMask.snap(x,z);
    const range=window.plateWalkRange;
    return range?clamp(z,range[0],range[1]):clamp(z,lo,hi);
  }
  function fullBeach(street){
    const mask=street?.walk_mask;
    return mask?.version===2 && street.painted_ground && (street.width===1536 || street.square && street.width===1280) &&
      !street.segments?.length && mask.width===1536 && mask.height===768 &&
      Array.isArray(mask.spans) && mask.spans.length===768;
  }
  function fullBeachMask(spans,xScale=4){
    const pixels=new Uint8Array(1536*768);
    for(let y=0;y<768;y++){
      const row=spans[y];
      if(!Array.isArray(row)||row.length%2)return null;
      for(let i=0;i<row.length;i+=2){
        const a=row[i],b=row[i+1];
        if(!Number.isInteger(a)||!Number.isInteger(b)||a<0||b>1536||a>=b||a<row[i-1])return null;
        pixels.fill(1,y*1536+a,y*1536+b);
      }
    }
    return {
      full:true,
      allows(x,z){
        const u=Math.floor(x*xScale+768),v=Math.floor(z*2+384);
        return u>=0 && u<1536 && v>=0 && v<768 && pixels[v*1536+u]===1;
      },
      snap(x,z){
        if(this.allows(x,z))return z;
        const u=Math.max(0,Math.min(1535,Math.floor(x*xScale+768)));
        const v=Math.max(0,Math.min(767,Math.floor(z*2+384)));
        for(let d=0;d<768;d++){
          if(pixels[(v-d)*1536+u])return (v-d+.5-384)/2;
          if(pixels[(v+d)*1536+u])return (v+d+.5-384)/2;
        }
        return 0;
      }
    };
  }
  // The beach mask stores 6px cells. (0,0) projects to pixel (768,566).
  function beachMask(street,height){
    if(fullBeach(street) && height===(street.square?1280:768))return fullBeachMask(street.walk_mask.spans,street.square?8:4);
    const mask=street?.walk_mask,rows=mask?.rows;
    if(!street?.painted_ground || street.width!==1536 || street.segments?.length ||
        height!==724 || mask?.version!==1 || !Array.isArray(rows) || rows.length!==112 ||
        !rows.every(row=>typeof row==='string' && /^[01]{248}$/.test(row)) ||
        rows[56][124]!=='1')return null;
    const columns=Array.from({length:248},(_,i)=>rows.flatMap((r,j)=>r[i]==='1'?[j]:[]));
    const col=x=>Math.floor((x*4+744)/6);
    return {
      allows(x,z){return rows[Math.floor((z*2+336)/6)]?.[col(x)]==='1'},
      snap(x,z){
        if(this.allows(x,z))return z;
        const cells=columns[col(x)];
        if(!cells?.length)return 0;
        const row=z/3+55.5;
        return (cells.reduce((a,b)=>Math.abs(b-row)<Math.abs(a-row)?b:a)-55.5)*3;
      }
    };
  }
  let terrainHalfWidth;
  let terrainHalfDepth;
  let paintedDoors=window.asagayaShops;
  let continuousStreet=false;
  // Fixed side clearance keeps the outermost entrances reachable as the street grows.
  function playWidth(){return continuousStreet && plate?.visible ? X*2-(window.beachMask?.full?0:12) : X*1.8}

  async function fetchArt(url){
    const response=await fetch(url,{credentials:'omit',signal:AbortSignal.timeout?.(30000)});
    if(!response.ok)throw Error('Scene art HTTP '+response.status);
    const src=URL.createObjectURL(await response.blob());
    try{return await decode(src)}finally{URL.revokeObjectURL(src)}
  }

  async function joinStreet(street,buildings){
    // Preserve the logical width even when a mobile GPU needs a smaller texture.
    const facade=document.createElement('canvas');
    facade.width=Math.min(street.width,R.capabilities.maxTextureSize,8192);
    // Preserve the existing walk plane (526px backdrop + 198px footing).
    // Landscape plates already include terrain. Do not paint paving over it.
    facade.height=fullBeach(street) ? (street.square?1280:768) : street.painted_ground ? street.baseline+198 : street.baseline;
    const scale=facade.width/street.width;
    const ctx=facade.getContext('2d');
    const draw=(img,src,width,x)=>{
      const a=Math.round(x*scale),b=Math.round((x+width)*scale);
      ctx.drawImage(img,src,0,width,facade.height,a,0,b-a,facade.height);
    };
    draw(baseImage,0,street.cut,0);
    let x=street.cut;
    for(let i=0;i<street.segments.length;i+=4){
      const batch=street.segments.slice(i,i+4);
      const images=await Promise.all(batch.map(s=>fetchArt(s.url)));
      for(const [j,part] of batch.entries()){
        draw(images[j],0,part.width,x);
        x+=part.width;
      }
    }
    if(x+baseImage.width-street.cut!==street.width)throw Error('Street width mismatch');
    if(baseImage.width>street.cut)draw(baseImage,street.cut,baseImage.width-street.cut,x);
    paintedDoors=Object.create(null);
    for(const shop of buildings){
      const id=shop.building_scene_id;
      const u=shop.door_px,w=shop.span_px*.36;
      paintedDoors[id]={door:u,row:fullBeach(street)?shop.v:null,left:(u-w)*scale,right:(u+w)*scale,color:0xffca89};
      // The painting already contains this building. Keep only its interaction data.
      placed.push({plateOnly:true,sceneObjectId:shop.id,buildingSceneId:id,name:shop.name,
        sceneBuilding:true,matrixPlacement:true,rot:0,x:0,z:-21,w:15,depth:190,lit:36});
    }
    for(const patch of street.patches || []){
      const img=new Image();
      img.src='data:image/webp;base64,'+patch.image;
      try{await img.decode()}catch{continue}
      ctx.drawImage(img,patch.x*scale,patch.y,img.width*scale,img.height);
      if(patch.fire){
        const [l,t,r,b]=patch.box;
        const x=(l+r)*facade.width/2000,y=(t+b)*facade.height/2000;
        const glow=ctx.createRadialGradient(x,y,0,x,y,patch.fire.radius*facade.width/32);
        glow.addColorStop(0,'rgba(255,153,54,'+patch.fire.brightness*.55+')');
        glow.addColorStop(1,'rgba(255,137,43,0)');
        ctx.save();ctx.globalCompositeOperation='screen';
        ctx.fillStyle=glow;ctx.fillRect(0,0,facade.width,facade.height);ctx.restore();
      }
    }
    return street.painted_ground ? facade : window.composeAsagayaStreet(facade);
  }
  let plate=null;
  const originalShops=new Map();
  let lightKey=null;
  function lightPlate(){
    const mat=plate.material,night=visualNight||0;
    mat.color.setRGB(1-.61*night,1-.62*night,1-.64*night);
    mat.emissiveIntensity=night;
    if(!night)return;
    const open=placed.filter(o=>!o.closed&&o.buildingSceneId in paintedDoors)
      .map(o=>o.buildingSceneId);
    const key=open.join();
    if(lightKey===key)return;
    window.paintAsagayaLights(mat.emissiveMap.image,mat.map.image,open,paintedDoors);
    mat.emissiveMap.needsUpdate=true;
    lightKey=key;
  }
  // The storefront and paving share a texture. Anchor drops in pavement
  // coordinates so a moving camera cannot drag the rings across the road.
  function roadReflection(){
    return plate?.visible?weatherPower.value:0;
  }
  function wetStreet(material,width){
    material.onBeforeCompile=shader=>{
      shader.uniforms.streetRain=weatherPower;
      shader.uniforms.streetTime=wind;
      shader.uniforms.streetWidth={value:width};
      shader.fragmentShader='uniform float streetRain,streetTime,streetWidth;\n'+
        shader.fragmentShader.replace('#include <opaque_fragment>',`
          float lane=198.-vMapUv.y*724.;
          if(streetRain>0. && lane>0.){
            vec2 pavement=vec2(vMapUv.x*streetWidth,lane*2.);
            vec2 cell=pavement/34.;
            vec2 seed=fract(floor(cell)*vec2(.1031,.1379));
            seed+=dot(seed,seed.yx+19.19);
            vec2 jitter=fract(seed*vec2(7.27,12.71));
            float cycle=streetTime*(1.1+.85*jitter.y)+jitter.x*37.;
            float phase=fract(cycle);
            vec2 center=fract(jitter+floor(cycle)*vec2(.618,.414));
            float d=length(fract(cell)-.5-(center-.5)*.52);
            float ring=1.-smoothstep(.018,.069,abs(d-.24*phase));
            float hit=1.-smoothstep(.01,.095,d);
            float splash=(ring*(1.-phase)+hit*max(0.,1.-phase*6.))*step(fract(center.y*17.),streetRain*.64);
            float wet=streetRain*smoothstep(0.,12.,lane);
            float wave=sin(lane*1.76+streetTime*.93)*sin(lane*.29+pavement.x*.013);
            vec2 reflected=vec2(vMapUv.x+(wave*1.8+(jitter.x-.5)*2.)/streetWidth,
              (198.+lane*1.12+wave*2.4)/724.);
            vec3 shop=texture2D(map,reflected).rgb*.21+
              texture2D(emissiveMap,reflected).rgb*emissive*.32;
            outgoingLight*=1.-wet*vec3(.28,.20,.12);
            outgoingLight+=wet*(shop*(1.-lane/198.)+vec3(.064,.098,.125)*splash);
          }
          #include <opaque_fragment>`);
    };
  }
  async function prepareStreet(street,buildings){
    const image=continuousStreet ? await joinStreet(street,buildings)
      : window.composeAsagayaStreet(...await Promise.all([
      decodeBundled('asagaya-facade.jpg'),decodeBundled('asagaya-202.png')
    ]));
    // Fail before sceneReady if WebKit would reject this canvas as a texture.
    image.getContext('2d').getImageData(0,0,1,1);
    const texture=new T.Texture(image);
    texture.colorSpace=T.SRGBColorSpace;
    texture.needsUpdate=true;
    plate=new T.Mesh(new T.PlaneGeometry(street?.square?192:(street?.width??image.width)/streetPixelsPerUnit,street?.square?384:image.height*2/streetPixelsPerUnit),new T.MeshStandardMaterial({map:texture,roughness:1,fog:false}));
    const lights=document.createElement('canvas');
    lights.width=image.width;lights.height=image.height;
    plate.userData.pixelsPerUnit=street?.square?1280/192:streetPixelsPerUnit;
    plate.material.emissiveMap=new T.CanvasTexture(lights);
    plate.material.emissive.set(0xffffff);
    wetStreet(plate.material,plate.geometry.parameters.width*streetPixelsPerUnit);
    plate.userData.landscape=window.YoranLandscape?.create(T,plate,street,current[3]);
    plate.rotation.x=-Math.PI/2;
    // At 30 degrees the 526px threshold meets the walkable lane at z = -20.
    plate.position.set(0,2.1,fullBeach(street)?0:plateCenterZ);
    // Read the painting once. Bilinear sampling avoids colour jumps during walking.
    const sample=document.createElement('canvas');
    sample.width=Math.min(256,Math.ceil(image.width/32));sample.height=24;
    const ctx=sample.getContext('2d');
    ctx.drawImage(image,0,0,sample.width,sample.height);
    const pixels=ctx.getImageData(0,0,sample.width,sample.height);
    const {width,height}=plate.geometry.parameters;
    plate.userData.groundLight=(x,z)=>window.YoranCrowd.groundTint(
      pixels,x/width+.5,(z-plate.position.z)/height+.5);
    plate.userData.walkRange=plateWalkBounds(street,image.height);
    plate.userData.mask=beachMask(street,image.height);
    plate.visible=false;plate.receiveShadow=true;
    S.add(plate);
    for(const o of placed)originalShops.set(o,{x:o.x,z:o.z,rot:o.rot,w:o.w,depth:o.depth,matrixPlacement:o.matrixPlacement});
  }
  function displayStreet(enabled){
    if(!plate||plate.visible===enabled)return;
    // Keep the player at the same normalized position when toggling the editor.
    if(enabled){terrainHalfWidth=X;terrainHalfDepth=Z}
    window.beachMask=enabled?plate.userData.mask:null;
    const foreground=plate.userData.landscape?.foreground;
    if(foreground){
      foreground.enabled.value=enabled;
      if(enabled)traveller.traverse(node=>{
        if(node.isMesh)foreground.attach(node.material,true);
      });
    }
    // 112 rows at 3 world units each, normalized to the existing 1.6*Z span.
    const halfDepth=window.beachMask?.full?240:window.beachMask?210:terrainHalfDepth;
    pz*=halfDepth/Z;
    Z=halfDepth;
    const halfWidth=enabled?plate.geometry.parameters.width/2:terrainHalfWidth;
    px*=halfWidth/X;
    X=halfWidth;
    plate.visible=window.paintedStreet=enabled;
    window.plateWalkRange=enabled?plate.userData.walkRange:null;
    traveller.scale.setScalar(enabled?3.1:1);
    portraitHeight=8.9*1.05*1.38*traveller.scale.y;
    for(const [shop,original] of originalShops){
      const u=paintedDoors[shop.buildingSceneId]?.door;
      if(u==null)continue;
      const row=paintedDoors[shop.buildingSceneId].row;
      const doorZ=Number.isFinite(row)?(row-.5)*Z*1.6-1.5:-21;
      Object.assign(shop,enabled?{x:u/plate.userData.pixelsPerUnit-X,z:doorZ,rot:0,w:15,depth:190,matrixPlacement:true}:original);
    }
    if(enabled){
      pz=limitPlateZ(pz,-19,42,px);
      pendingReport=true;
    }
    R.shadowMap.needsUpdate=true;
    reportLayout();
  }
  const drawOriginal=drawScene;
  drawScene=function(camera){
    if(rolling()){
      district?.update?.(visualNight??0);
      bend.value.set(px,pz,1);
      S.traverseVisible(bindCurve);
    }else if(bend.value.z)bend.value.z=0;
    const showWalker=traveller.visible;
    const portrait=playerSprites.get('player');
    if(portrait?.ready&&!window.tileEditor){
      traveller.visible=false;
      // The hidden walker is not the lens target. Follow the visible portrait.
      window.tilePortraitFocus=portrait.caster?.position;
    }
    try{return drawStreet(camera)}finally{
      traveller.visible=showWalker;
      window.tilePortraitFocus=null;
    }
  };
  function drawStreet(camera){
    if(!plate?.visible)return drawOriginal(camera);
    lightPlate();
    const hidden=[land,models,imports,contactShadows,wall,water,drifters,...batches,...crowns].filter(m=>m.visible);
    for(const m of hidden)m.visible=false;
    const ambient=sky.intensity,edge=rim.intensity,night=visualNight||0;
    sky.intensity+=.56*night;
    rim.intensity+=1.32*night;
    try{drawOriginal(camera)}finally{
      sky.intensity=ambient;
      rim.intensity=edge;
      for(const m of hidden)m.visible=true;
    }
  };
  let npcKey="";
  function update(args,force=false){
    const followLocal=actorReady && args[9] && args[10]===lastWarp;
    const refresh=!followLocal || args[20]!==current[20] || args[19]!==current[19] || args[2]!==current[2] || args[3]!==current[3] || args[7]!==current[7] || args[13]!==current[13] || args[14]!==current[14];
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
    window.tileStreetBoard=args[19]===true && args[20]!=='curve';
    current=args;
    displayStreet(window.tileStreetBoard&&!window.tileEditor);
    if(!window.tileEditor)environment(args[12]);
    syncRoom(!!(args[21]?.layout || (plate?.visible && args[21])));
    if(indoors && force)send({heights:heights(),width:playWidth(),length:Z*1.6});
    if(indoors)return;
    syncDistrict();
    syncBusiness();
    const drive=args[9],rest=args[12]?.restingPlayer,url=rest?.url||drive?.[6];
    if(url||playerSprites.size)syncNpcs(url?[{...rest,id:'player',url,u:args[0],v:args[1],facing:rest?.facing??drive?.[7]}]:[],playerSprites);
    const nextNpcs=JSON.stringify(args[11]||[]);
    if(nextNpcs!==npcKey){npcKey=nextNpcs;syncNpcs(args[11])}
    setQuality(args[6]!==false);
    if(window.tileEditor)return;
    const key=args.slice(4,6).join(',');
    if(terrainMap&&key!==settings){
      settings=key;
      terrainMap={...terrainMap,style:args[4],amount:args[5]};
      sculptMap();sync();force=true;
    }
    if(refresh||force){camera();shopHighlight();}
    if(force){
      drawWithPortraits();
      if(R.getContext().isContextLost())throw Error('WebGL unavailable');
      send({heights:heights(),width:playWidth(),length:Z*1.6});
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
    if(open){syncRoom(false);resetCrowd()}
    if(!!window.tileEditor===open)return;
    actorReady=false;actorTime=0;
    window.tileEditor=open;
    syncDistrict();
    npcLayer.style.display=open?'none':'block';
    done.style.display=open?'block':'none';
    if(open){displayStreet(false);window.focus()}
    document.body.classList.toggle('play',!open);
    $('panel').hidden=!open;
    if(open){
      for(const sprites of [npcSprites,staffSprites,playerSprites])for(const n of sprites.values())removeNpcShadow(n);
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
  // Reuse the matte already extracted for the 3D facade. Only pass a small
  // preview to Flutter once, never include image data in the world layout.
  function streetMiniatures(){
    const icons={};
    const thumb=document.createElement('canvas');
    thumb.width=thumb.height=192;
    const ctx=thumb.getContext('2d',{willReadFrequently:true});
    for(const shop of placed){
      if(!shop.sceneBuilding||!shop.buildingSceneId)continue;
      const asset=assets[shop.id],src=asset?.texture.image;
      if(!src?.width)continue;
      ctx.clearRect(0,0,192,192);
      ctx.save();
      // Oblique projection of a square, with shallow visible stone edges.
      ctx.setTransform(1,.13,-.32,.51,97,132);
      ctx.fillStyle='#6e7667';
      ctx.shadowColor='rgba(38,53,69,.32)';
      ctx.shadowBlur=10;ctx.shadowOffsetY=6;
      ctx.fillRect(-61,-44,128,128);
      ctx.shadowColor='transparent';
      ctx.fillStyle='#a9a38b';ctx.fillRect(-64,-50,128,128);
      const sx=clamp(shop.x/(2*X)+.5,.16,.84)-.16;
      ctx.drawImage(baseImage,sx*baseImage.width,0,.32*baseImage.width,baseImage.height,-64,-64,128,128);
      ctx.restore();
      const scale=Math.min(113/src.width,122/src.height);
      const w=Math.round(src.width*scale),h=Math.round(src.height*scale);
      const box=[Math.round(98-w/2),136-h,w,h];
      ctx.save();
      ctx.translate(0,-13);ctx.transform(1,.13,0,1,0,0);
      ctx.shadowColor='rgba(25,38,49,.38)';ctx.shadowOffsetX=6;ctx.shadowOffsetY=4;ctx.shadowBlur=5;
      ctx.drawImage(src,...box);
      ctx.restore();
      const day=thumb.toDataURL().split(',')[1];
      // Bake night lighting once, using the same window mask as the full street.
      const frame=ctx.getImageData(0,0,192,192),data=frame.data;
      for(let i=0;i<data.length;i+=4){
        data[i]*=.42;data[i+1]*=.54;data[i+2]*=.77;
      }
      ctx.putImageData(frame,0,0);
      const glass=shopWindowMap(asset)?.image;
      if(glass){
        const mask=glass.getContext('2d').getImageData(0,0,glass.width,glass.height);
        const pixels=mask.data;
        for(let i=0;i<pixels.length;i+=4){
          pixels[i+3]=Math.min(204,(pixels[i]+pixels[i+1])*1.5);
          pixels[i]=255;pixels[i+1]=186;pixels[i+2]=84;
        }
        const glow=document.createElement('canvas');
        glow.width=glass.width;glow.height=glass.height;
        glow.getContext('2d').putImageData(mask,0,0);
        ctx.save();
        ctx.setTransform(1,.13,0,1,0,-13);
        ctx.shadowBlur=8;ctx.shadowColor='#ffad46';
        ctx.drawImage(glow,...box);
        ctx.restore();
      }
      icons[shop.buildingSceneId]={day,night:thumb.toDataURL().split(',')[1]};
    }
    return icons;
  }
  async function importBuildings(list,ground,linear){
    const aprons=[];
    // Use Tile's whole-image cutout and editable photo-building assets.
    for(const entry of list.slice(0,7)){
      let url;
      try{
        if(!entry || ![entry.u,entry.v,entry.width].every(Number.isFinite))continue;
        const response=await fetch(entry.url,{credentials:'omit',signal:AbortSignal.timeout?.(12000)});
        if(!response.ok)throw Error('Building HTTP '+response.status);
        url=URL.createObjectURL(await response.blob());
        if(terrainMap?.img!==ground || window.tileEditor)return;
        let split,asset;
        if(entry.forecourt?.atlas){
          const image=await decode(url);
          if(terrainMap?.img!==ground || window.tileEditor)return;
          split=window.YoranFrontage.readAtlas(image,entry.forecourt.atlas);
          asset=makeAsset(split.face);
          asset.backgroundRemoval=split.metadata;
        }else{
          await openSheet(url,true,entry.forecourt?.version===1);
          if(terrainMap?.img!==ground || window.tileEditor)return;
          changeCut('whole');
          if(buildingMatteResult?.status==='rejected')throw Error(buildingMatteResult.reason);
          if(!parts.length)throw Error('Empty building');
          split=entry.forecourt?.version===1?window.YoranFrontage.split(parts[0].img):null;
          asset=makeAsset(split?.face??parts[0].img);
          asset.backgroundRemoval=buildingMatteResult?.metadata;
          parts=[];sourcePic=null;
        }
        Object.assign(asset,{forecourt:!!split,photo:true,autoRoof:true,keepContour:true});
        const id=assets.push(asset)-1;
        // The playable range is the inner 80% of the texture.
        const m=entry.placement;
        const matrixPlacement=m&&[m.left,m.top,m.width,m.depth].every(Number.isFinite);
        if(matrixPlacement && (m.left<0||m.top<0||m.width<=0||m.depth<=0||m.left+m.width>1||m.top+m.depth>.9))
          throw Error('Building footprint exceeds planned map or bottom approach');
        const north=entry.facing==='N'||entry.rotation===2;
        const front=matrixPlacement?(north?m.top:m.top+m.depth):north?Math.min(.74,Math.max(.60,entry.v)):Math.min(.25,Math.max(.12,entry.v));
        const z=(front-.5)*Z*1.6;
        // Share one depth across model, ground shadow, pathfinding and hit tests.
        const w=matrixPlacement?Math.min(defaultBuildingWidth(asset),m.width*X*1.8*.97):defaultBuildingWidth(asset);
        const reserved=matrixPlacement ? 100*m.depth*Z*1.6/w : 54;
        const depth=linear?window.YoranFrontage.streetDepth(w,reserved):reserved;
        placed.push({id,sceneObjectId:entry.id,buildingSceneId:entry.building_scene_id,
          name:entry.name,forecourt:!!split,sceneBuilding:true,matrixPlacement:!!matrixPlacement,rot:north?2:0,
          x:matrixPlacement?(m.left+m.width/2-.5)*X*1.8:(entry.u-.5)*X*1.8,z,
          w,depth,photo:true,autoRoof:true,keepContour:true,cw:asset.foot,cd:depth,lit:36});
        if(split)aprons.push({shop:placed.at(-1),apron:split.apron,props:split.props,paving:split.paving});
        renderAssets();renderPlaced();R.shadowMap.needsUpdate=true;
      }catch(error){console.warn('Tile building unavailable',entry?.id,error)}
      finally{if(url)URL.revokeObjectURL(url)}
    }
    if(aprons.length && current[20]!==true){
      window.YoranFrontage.blend(T,land.material,aprons.filter(f=>f.apron),X,Z);
      flora();
    }
    return aprons;
  }
  window.tile={
    texture,
    append:chunk=>{chunks.push(chunk)},
    start:async (args,buildings=[],street=null)=>{
      try{
        document.body.classList.add('play');$('panel').hidden=true;
        const src='data:image/png;base64,'+chunks.join('');chunks=[];
        const linear=street?.version===1 || (!street && typeof args[19]==='boolean');
        if(linear && Array.isArray(buildings))buildings=window.YoranFrontage.upperRow(buildings);
        window.tileShopVerge=Array.isArray(buildings)&&(typeof args[19]==='boolean'||(street?.version===1&&buildings.length>0))
          ?buildings.filter(b=>b.v<.5).map(b=>b.u):null;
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
        if(args[21]?.layout)return;
        continuousStreet=street?.version===2;
        const painted=continuousStreet || (args[20]===true && !street);
        const fronts=!continuousStreet&&Array.isArray(buildings)?await importBuildings(buildings,terrainMap.img,linear):[];
        syncBusiness();shopHighlight();updateShopLights();
        if(painted){
          try{await prepareStreet(street,buildings);displayStreet(window.tileStreetBoard);update(args,true);syncBusiness();updateShopLights()}
          catch(e){if(continuousStreet)throw e; console.warn('Asagaya plate unavailable',e)}
        }
        if(street?.version===1){
          try{
            const spawn={x:((street.spawn?.u??args[0])-.5)*X*1.8,z:((street.spawn?.v??args[1])-.5)*Z*1.6};
            district=await window.YoranFrontage.furniture(T,street,{X,Z,shops:placed,spawn});
            if(district)district.generated=true;
          }catch(error){console.warn('Street furniture unavailable',error)}
        }else if(!painted && args[20] && window.AsagayaStreet){
          const sheet=await decodeBundled('asagaya-props.png').catch(()=>null);
          district=window.AsagayaStreet.create(T,terrainY,placed,sheet,buildingWhiteMatte);
        }
        if(!painted && fronts?.some(f=>f.props?.length||f.paving?.steps))district=window.YoranFrontage.addProps(T,district,fronts);
        if(district){
          district.group.visible=false;
          S.add(district.group);
          syncDistrict();
        }
        pedestrianAtlas=await textureUrl('pedestrians.webp');
        buildingsReady=true;
        const deadline=performance.now()+40000;
        while([...npcSprites.values()].some(n=>!n.settled) && performance.now()<deadline)
          await new Promise(resolve=>setTimeout(resolve,50));
        await new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve)));
        drawNpcs(0);drawWithPortraits();
        const layout={sceneReady:true,depthWalk:!!window.beachMask,fullBeach:!!window.beachMask?.full,landscapeMotion:!!plate?.userData.landscape};
        if(typeof args[19]==='boolean' && !args[20]){
          try{layout.shopArt=streetMiniatures()}catch(e){console.warn('Shop preview unavailable',e)}
        }
        send({layout});
      }catch(e){send({error:String(e)})}
    },
    update,edit,
    resume:()=>{if(!active){active=true;room202?.invalidate();schedule()}},
    pause:()=>{if(window.tileEditor)edit(false);active=false;actorReady=false;actorTime=0}
  };
  return true;
})()
