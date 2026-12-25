// Decorative pedestrians live only in the renderer. No character IDs or hearing events.
window.YoranCrowd = (() => {
  const pick = list => list[Math.floor(Math.random()*list.length)];
  const distance = (a,b) => Math.hypot(a.x-b.x,a.z-b.z);
  // Measure only rendered frames. Idle views are intentionally paced near
  // 30 fps, so they must not trigger the same thresholds as camera movement.
  function performanceBudget(touch,hd){
    const floor=hd?0:2;
    let tier=Math.max(floor,touch?1:0),slow=0,fast=0,cooldown=0;
    const modes=[20,15,8,4].map((limit,i)=>({
      limit,cast:i<2,shadowMs:touch?125:66,
      interval:touch||i>=2?1/30:0,detailRadius:[Infinity,48,30,18][i]
    }));
    return (elapsed,active)=>{
      if(!(elapsed>0)||elapsed>250){slow=fast=0;return modes[tier]}
      cooldown=Math.max(0,cooldown-elapsed);
      if(cooldown)return modes[tier];
      slow=elapsed>(active?38:53)?slow+1:Math.max(0,slow-1);
      fast=(active||tier>1)&&elapsed<(active?25:37)?fast+elapsed:0;
      // Require a sustained moving-camera sample before enabling all 20.
      if(slow>=10&&tier<3){
        tier++;cooldown=1600;
      }else if(fast>=5000&&tier>floor&&(tier>1||active&&elapsed<25)){
        tier--;cooldown=5000;
      }else return modes[tier];
      fast=slow=0;
      return modes[tier];
    };
  }
  function population(spec, minute, weather, period, capacity=20) {
    const hour = Number.isFinite(minute) ? minute/60 :
      ({night:2,midnight:2,dawn:5,morning:9,evening:19,dusk:18}[period] ?? 13);
    const day = hour<5 ? .05 : hour<7 ? .25 : hour<9 ? .65 : hour<18 ? 1 : hour<21 ? .64 : .22;
    const night = hour<2 ? .55 : hour<6 ? .08 : hour<16 ? .15 : hour<18 ? .55 : 1;
    const density = spec.hours==='night' ? night : spec.hours==='all' ? Math.max(day,.38) : day;
    const weatherScale = spec.indoor ? 1 : /heavy|thunder|blizzard|sandstorm/i.test(weather) ? .27 : /rain|snow/i.test(weather) ? .63 : 1;
    return Math.min(20,Math.max(0,Math.round(Math.min(spec.count,capacity)*density*weatherScale)));
  }

  // Compact navigation graph, built once after the buildings arrive. Check the
  // path between nodes too, so a narrow wall cannot be crossed diagonally.
  function fits(world,x,z){
    const r=1.23,free=world.free;
    return Math.abs(x)+r<=world.width/2&&Math.abs(z)+r<=world.depth/2&&
      free(x,z)&&free(x+r,z)&&free(x-r,z)&&free(x,z+r)&&free(x,z-r);
  }
  function clear(world,a,b){
    const steps=Math.ceil(distance(a,b)/.85);
    let y=world.height(a.x,a.z);
    for(let k=1;k<=steps;k++){
      const x=a.x+(b.x-a.x)*k/steps,z=a.z+(b.z-a.z)*k/steps;
      if(!fits(world,x,z))return false;
      const next=world.height(x,z);
      if(Math.abs(next-y)>2.1)return false;
      y=next;
    }
    return true;
  }
  function streets(world) {
    const {width,depth,free,height,doors} = world;
    const nx=Math.max(2,Math.floor(width/3.6)), nz=Math.max(2,Math.floor(depth/3.6));
    const cells=[], nodes=[];
    for(let j=0;j<nz;j++)for(let i=0;i<nx;i++){
      const x=((i+.5)/nx-.5)*width,z=((j+.5)/nz-.5)*depth;
      if(!fits(world,x,z))continue;
      const p={x,z,y:height(x,z),next:[],edge:i===0||j===0||i===nx-1||j===nz-1};
      nodes.push(p);cells[j*nx+i]=p;
      for(const [di,dj] of [[-1,0],[0,-1],[-1,-1],[1,-1]]){
        if(i+di<0||i+di>=nx)continue;
        const q=cells[(j+dj)*nx+i+di];
        if(!q||Math.abs(p.y-q.y)>2.1)continue;
        if(clear(world,p,q)){p.next.push(q);q.next.push(p)}
      }
    }
    const usable=nodes.filter(p=>p.next.length);
    // Each connected street has its own two ends. Never route across a canal.
    for(const start of usable){
      if(start.street)continue;
      const street={cells:[start]};
      start.street=street;
      for(const cell of street.cells)for(const n of cell.next){
        if(!n.street){n.street=street;street.cells.push(n)}
      }
      const span=axis=>{
        const values=street.cells.map(q=>q[axis]);
        return Math.max(...values)-Math.min(...values);
      };
      street.axis=span('x')>=span('z')?'x':'z';
      street.cross=street.axis==='x'?'z':'x';
      street.cells.sort((a,b)=>a[street.axis]-b[street.axis]);
      street.lo=street.cells[0][street.axis];street.hi=street.cells.at(-1)[street.axis];
      const sides=street.cells.map(q=>q[street.cross]).sort((a,b)=>a-b);
      street.middle=sides[Math.floor(sides.length/2)];
      street.spread=Math.min(10,(sides.at(-1)-sides[0])*.36);
    }
    const shops=[];
    for(const door of doors){
      // Approach from the street side of the threshold, never through a side wall.
      const nx=door.nx??0,nz=door.nz??1;
      const entry={x:door.x+nx*2.8,z:door.z+nz*2.8,door,next:[]};
      if(!fits(world,entry.x,entry.z)||!free(door.x,door.z)||
        !free(door.x+nx*1.4,door.z+nz*1.4)||Math.abs(height(door.x,door.z)-height(entry.x,entry.z))>2.1)continue;
      const q=usable.filter(n=>distance(n,entry)<5&&clear(world,n,entry))
        .sort((a,b)=>distance(a,entry)-distance(b,entry))[0];
      if(!q||shops.some(n=>distance(n,entry)<4))continue;
      entry.street=q.street;entry.next.push(q);q.next.push(entry);shops.push(entry);
    }
    const edges=usable.filter(p=>{
      const a=p.street.axis,half=(a==='x'?width:depth)/2;
      return half-Math.abs(p[a])<4&&p.street.hi-p.street.lo>12;
    });
    for(const p of edges)p.portal=true;
    return {nodes:usable,shops,edges};
  }
  function route(start,goal,allowed=()=>true) {
    const from=new Map([[start,null]]), queue=[start];
    for(let i=0;i<queue.length;i++){
      const p=queue[i];
      if(p===goal){
        const path=[];
        for(let q=p;q!==start;q=from.get(q))path.push(q);
        return path.reverse();
      }
      for(const q of p.next)if(!from.has(q)&&allowed(q)){from.set(q,p);queue.push(q)}
    }
    return [];
  }

  const portraitPass={value:false};
  function fading(material,atlas=true){
    // The shadow pass samples exactly the same mirrored pose as the colour pass.
    material.onBeforeCompile=shader=>{
      if(material.isMeshBasicMaterial&&material.map){
        const image=material.map.image;
        shader.uniforms.texel={value:atlas?[1/1792,1/1248]:[1/image.width,1/image.height]};
        shader.uniforms.portraitPass=portraitPass;
        shader.vertexShader='attribute vec4 portraitTone; varying vec4 tone;\n'+
          shader.vertexShader.replace('#include <begin_vertex>','#include <begin_vertex>\ntone=portraitTone;');
        // White matte is concentrated in partly covered texels. Clamp their
        // colour to a more opaque neighbour, preserving white fabric inside.
        shader.fragmentShader='varying vec4 tone; uniform bool portraitPass; uniform vec2 texel;\n'+shader.fragmentShader.replace(
          '#include <opaque_fragment>',`
          vec3 colour=outgoingLight;
          float coverage=diffuseColor.a;
          vec2 stepUV=max(1.5*texel,fwidth(vMapUv));
          if(coverage<.99){
            vec4 inner=vec4(colour,coverage);
            vec4 q=texture2D(map,vMapUv+vec2(stepUV.x,0.));
            if(q.a>inner.a)inner=q;
            q=texture2D(map,vMapUv-vec2(stepUV.x,0.));
            if(q.a>inner.a)inner=q;
            q=texture2D(map,vMapUv+vec2(0.,stepUV.y));
            if(q.a>inner.a)inner=q;
            q=texture2D(map,vMapUv-vec2(0.,stepUV.y));
            if(q.a>inner.a)inner=q;
            colour=mix(colour,min(colour,inner.rgb),smoothstep(.025,.19,inner.a-coverage));
          }
          vec3 pixel=sRGBTransferOETF(vec4(colour,1.)).rgb*tone.rgb;
          ${atlas?'':'pixel=floor(clamp((pixel-.5)*.97+.5,0.,1.)*63.+.5)/63.;'}
          if(abs(tone.a)>.01){
            float inset=texture2D(map,vMapUv+vec2(sign(tone.a)*${atlas?'3.*texel.x':'.014*texel.x/texel.y'},0.)).a;
            pixel=mix(pixel,vec3(1.,.839,.604),abs(tone.a)*.075*(1.-inset));
          }
          outgoingLight=mix(pow((pixel+.055)/1.055,vec3(2.4)),pixel/12.92,lessThanEqual(pixel,vec3(.04045)));
          #include <opaque_fragment>
          if(portraitPass)gl_FragColor.a=0.;`);
      }
      shader.vertexShader='attribute float crowdFade; varying float visibility;\n'+
        shader.vertexShader.replace('#include <begin_vertex>','#include <begin_vertex>\nvisibility=crowdFade;');
      if(atlas&&material.map){
        shader.vertexShader='attribute vec3 pose;\n'+shader.vertexShader.replace('#include <uv_vertex>',`#include <uv_vertex>
          vMapUv=(vec2(pose.x,5.-pose.y)+vec2(pose.z<0.?1.-uv.x:uv.x,uv.y))/vec2(16.,6.);`);
      }
      shader.fragmentShader='varying float visibility;\n'+shader.fragmentShader.replace('void main() {',`void main() {
        if(visibility<1. && visibility<=fract(52.982*fract(dot(gl_FragCoord.xy,vec2(.06711,.00584))))) discard;`);
    };
    material.customProgramCacheKey=()=>atlas?'crowd-atlas':'scene-portrait';
    return material;
  }
  function maskPass(renderer){
    portraitPass.value=!!renderer.getRenderTarget()?.depthTexture;
  }
  // Keep the feet planted. Only the artwork changes, never the walk position.
  function breathScale(actor,id,dt,moving,environment,pose='stand'){
    if(environment?.reduceMotion)return 1;
    if(environment?.paused)return actor.breathScale??1;
    if(actor.breathPhase==null){
      let seed=0;
      for(const c of String(id))seed=(seed*31+c.charCodeAt(0))>>>0;
      actor.breathPhase=(seed*2.39996)%(2*Math.PI);
      actor.breathRate=2.35+(seed%11)*.05;
      actor.breathMix=moving?0:1;
    }
    actor.breathPhase=(actor.breathPhase+dt*actor.breathRate*(pose==='sleep' ? .65 : 1))%(2*Math.PI);
    actor.breathMix+=((moving?0:1)-actor.breathMix)*(1-Math.exp(-dt*12));
    const amplitude=pose==='sleep' ? .011 : pose==='stand' ? .014 : .016;
    return actor.breathScale=1+amplitude*(1-Math.cos(actor.breathPhase))*actor.breathMix;
  }

  // Single portraits use a fine pixel grid but share the same cutout,
  // exposure, depth buffer and fade as the instanced pedestrian atlas.
  // Keep clothing colours recognisable while picking up local light and shade.
  function groundTint({width,height,data},u,v){
    const x=Math.max(0,Math.min(width-1,u*width-.5));
    const y=Math.max(0,Math.min(height-1,v*height-.5));
    const i=Math.floor(x),j=Math.floor(y),fx=x-i,fy=y-j;
    const a=(i+j*width)*4,b=i+1<width?a+4:a,step=j+1<height?width*4:0;
    const rgb=[0,1,2].map(k=>(
      (data[a+k]*(1-fx)+data[b+k]*fx)*(1-fy)+
      (data[a+step+k]*(1-fx)+data[b+step+k]*fx)*fy)/255);
    const luma=rgb[0]*.2126+rgb[1]*.7152+rgb[2]*.0722;
    const scale=Math.min(1.08,.79+.43*luma);
    return rgb.map(c=>scale+Math.max(-.065,Math.min(.065,(c-luma)*.22)));
  }

  function portrait(T,image){
    const map=new T.Texture(image);
    map.colorSpace=T.SRGBColorSpace;map.needsUpdate=true;
    const cutout={map,alphaTest:.56,side:T.DoubleSide};
    const geo=new T.PlaneGeometry(1,1);
    const tone=new T.BufferAttribute(new Float32Array(16),4);
    const fade=new T.BufferAttribute(new Float32Array(4),1);
    geo.setAttribute('portraitTone',tone);
    geo.setAttribute('crowdFade',fade);
    const mesh=new T.Mesh(geo,fading(new T.MeshBasicMaterial({...cutout,fog:false,toneMapped:false}),false));
    mesh.customDepthMaterial=fading(new T.MeshDepthMaterial({...cutout,depthPacking:T.RGBADepthPacking}),false);
    mesh.onBeforeRender=maskPass;
    mesh.userData.grade=({r,g,b,rim},flip,opacity)=>{
      for(let i=0;i<4;i++)tone.setXYZW(i,r,g,b,rim*flip);
      tone.needsUpdate=true;
      if(fade.getX(0)!==opacity){fade.array.fill(opacity);fade.needsUpdate=true}
    };
    return mesh;
  }

  // Flatten a mirrored copy onto the wet lane, sharing the live pose and
  // texture. All pedestrians still require only one extra draw on rainy days.
  function reflect(T,body,bottom){
    const atlas=body.isInstancedMesh;
    const mat=new T.ShaderMaterial({
      uniforms:{art:{value:body.material.map},foot:{value:bottom},rain:{value:0}},
      transparent:true,depthWrite:false,side:T.DoubleSide,forceSinglePass:true,
      vertexShader:`
        attribute float crowdFade;
        attribute vec4 portraitTone;
        #ifdef USE_INSTANCING
          attribute vec3 pose;
        #endif
        uniform float foot;
        varying vec2 sampleUV;
        varying vec4 tint;
        varying float rise;
        void main(){
          mat4 actor=modelMatrix;
          sampleUV=uv;
          #ifdef USE_INSTANCING
            actor=actor*instanceMatrix;
            sampleUV=(vec2(pose.x,5.-pose.y)+vec2(pose.z<0.?1.-uv.x:uv.x,uv.y))/vec2(16.,6.);
          #endif
          rise=uv.y-foot;
          vec4 world=actor*vec4(position,1.);
          world.y=2.13;
          world.z+=rise*length(actor[1].xyz)*1.18;
          tint=vec4(portraitTone.rgb,crowdFade);
          gl_Position=projectionMatrix*viewMatrix*world;
        }`,
      fragmentShader:`
        uniform sampler2D art;
        uniform float rain;
        varying vec2 sampleUV;
        varying vec4 tint;
        varying float rise;
        void main(){
          if(rise<0. || rise>.74)discard;
          vec2 ripple=vec2(sin(rise*132.)*sin(rise*55.),0.)*rise*${atlas?'.004':'.044'};
          vec4 tex=texture2D(art,sampleUV+ripple);
          float fade=1.-smoothstep(.01,.74,rise);
          gl_FragColor=vec4(tex.rgb*tint.rgb*tint.rgb,.43*rain*fade*tint.a*tex.a);
          #include <colorspace_fragment>
        }`
    });
    const mirror=atlas?new T.InstancedMesh(body.geometry,mat,body.instanceMatrix.count):new T.Mesh(body.geometry,mat);
    if(atlas)mirror.instanceMatrix=body.instanceMatrix;
    mirror.frustumCulled=false;
    body.add(mirror);
    return {
      update(rain){
        mirror.visible=rain>0;
        if(atlas)mirror.count=body.count;
        mat.uniforms.rain.value=rain;
      },
      dispose(){body.remove(mirror);mirror.dispose?.();mat.dispose()}
    };
  }

  function create(T,scene,layer,world) {
    const {nodes,shops,edges}=streets(world);
    const people=[], recent=[],inside=[];
    // Use the same screen-door fade in the colour and shadow passes. Opaque
    // instances still depth-test normally, with no sorting of limbs or people.
    const neutral={r:1,g:1,b:1,rim:0};
    // Each 208px cell contains about 188px of character. During stance the
    // planted shoe travels 6px per frame. One full stride spans 15 frames.
    const actorScale=world.actorScale??1;
    const portraitHeight=world.portraitHeight??(8.9*1.05*1.38*actorScale);
    const frames=15, cellHeight=portraitHeight*208/188;
    const stride=portraitHeight*frames*6/188*Math.cos(Math.PI/6);
    function advanceStride(p,travel){
      p.step=(p.step+travel/(stride*p.size))%1;
    }
    const atlas=new T.TextureLoader().load(world.pedestrianAtlas||'pedestrians.webp');
    atlas.colorSpace=T.SRGBColorSpace;
    const cutout={map:atlas,alphaTest:.56,side:T.DoubleSide};
    const depth=fading(new T.MeshDepthMaterial({...cutout,depthPacking:T.RGBADepthPacking}));
    let opacity=1;
    // One instanced cutout batch plus contact shadows.
    const group=new T.Group(); group.name='Ambient pedestrians';scene.add(group);
    function batch(geo,mat,capacity){
      geo.setAttribute('crowdFade',new T.InstancedBufferAttribute(new Float32Array(capacity),1));
      const mesh=new T.InstancedMesh(geo,fading(mat),capacity);
      if(!mat.transparent){
        mesh.castShadow=true;
        mesh.customDepthMaterial=depth;
      }
      mesh.frustumCulled=false;mesh.instanceMatrix.setUsage(T.DynamicDrawUsage);
      mesh.count=0;group.add(mesh);return mesh;
    }
    const body=batch(new T.PlaneGeometry(112/208,1),new T.MeshBasicMaterial({...cutout,fog:false,toneMapped:false}),20);
    // Only the map's offscreen depth pass uses alpha as a grading mask.
    body.onBeforeRender=maskPass;
    let reflection;
    const tones=new T.InstancedBufferAttribute(new Float32Array(20*4),4);
    body.geometry.setAttribute('portraitTone',tones);
    const poses=new T.InstancedBufferAttribute(new Float32Array(20*3),3);
    body.geometry.setAttribute('pose',poses);
    let nextSkin=Math.floor(Math.random()*6);
    const shade=batch(new T.CircleGeometry(1,12),new T.MeshBasicMaterial({color:0x231f25,transparent:true,opacity:.14,depthWrite:false}),20);
    const joint=new T.Object3D(),root=new T.Object3D(),point=new T.Vector3();
    const bubble=document.createElement('div');
    // Mirror _drawNpcBubbles in the Three.js overlay, keeping the full line
    // in layout while revealing characters so the tail stays above the head.
    bubble.style.cssText='position:absolute;display:none;transform:translate(-50%,-100%);margin-top:-16px;padding:8.4px 12px;color:#22262b;background:white;border-radius:12px;box-shadow:0 1.5px 6px #00000038;font:600 14.4px/1.3 system-ui;max-width:min(163px,65vw);width:max-content;overflow-wrap:anywhere;pointer-events:none';
    const tail=document.createElement('div'),line=document.createElement('span'),rest=document.createElement('span');
    tail.style.cssText='position:absolute;left:50%;top:calc(100% - .5px);transform:translateX(-50%);border:6px solid transparent;border-top:9px solid white';
    rest.style.visibility='hidden';
    bubble.append(line,rest,tail);
    layer.appendChild(bubble);
    function part(mesh,x,y,z,w,h,d,angle=0,tilt=0){
      joint.position.set(x,y,z);joint.scale.set(w,h,d);joint.rotation.set(angle,0,tilt);
      joint.updateMatrix();joint.matrix.premultiply(root.matrix);
      mesh.geometry.attributes.crowdFade.setX(mesh.count,opacity);
      mesh.setMatrixAt(mesh.count++,joint.matrix);
    }
    function draw(p,camera){
      const {x,z,size}=p,y=world.height(x,z)+.06;
      opacity=p.fade;
      root.position.set(x,y,z);root.scale.setScalar(size*actorScale);root.rotation.y=p.angle;root.updateMatrix();
      part(shade,0,0,0,1.62,1.03,1,-Math.PI/2);
      // Keep feet anchored in world space. Use the camera's right axis even
      // when the map rotates, with a dead zone for near-vertical travel.
      const m=camera.matrixWorld.elements;
      const right=Math.sin(p.angle)*m[0]+Math.cos(p.angle)*m[2];
      if(Math.abs(right)>.13)p.flip=right>0?-1:1;
      const frame=p.walk<.12?0:1+Math.floor(p.step*frames);
      poses.setXYZ(body.count,frame,p.skin,p.flip);
      const tone=world.portraitTone?.(x,z)??neutral;
      tones.setXYZW(body.count,tone.r,tone.g,tone.b,tone.rim*p.flip);
      // Compensate for camera pitch like the player portrait, keeping the
      // plane upright for world depth and shadow casting.
      const h=cellHeight*size;
      const width=h*Math.abs(m[5]);
      root.scale.setScalar(1);
      root.rotation.y=Math.atan2(-m[2],m[0]);root.updateMatrix();
      part(body,0,(.5-6/208)*h,0,width,h,1);
    }
    let time=0,nextTalk=3,speaker=null,until=0,nextSpawn=0;
    let obstacles=[],initial=true;
    // Keep the same street density as new storefronts extend the painting.
    const capacity=world.painted?Math.max(1,Math.floor(world.width/(portraitHeight*1.1))):20;
    const spacing=world.painted?portraitHeight*.47:5;
    function spawn(spec,player){
      const available=q=>obstacles.every(o=>distance(q,o)>spacing)&&people.every(p=>distance(q,p)>spacing&&p.visit!==q);
      const index=inside.findIndex(item=>!item.entry.door.closed&&item.at<=time&&available(item.entry)&&available(item.entry.door));
      if(index>=0){
        const {person,entry}=inside.splice(index,1)[0];
        const d=entry.door;
        Object.assign(person,{x:d.x,z:d.z,node:entry,visit:null,transition:'out',phase:0,
          angle:Math.atan2(d.nx??0,d.nz??1),dir:Math.random()<.5?-1:1,fade:0,first:false,
          path:[],vx:0,vz:0,blocked:0,walk:0,shopped:true});
        people.push(person);return;
      }
      const type=pick(spec.types.flatMap(t=>Array(t.weight).fill(t)));
      let dir=Math.random()<.5?-1:1;
      const lane=.3+Math.random()*.7;
      let start,best=Infinity;
      // Populate an already busy street on first load. Later arrivals use its rim.
      const arriving=!initial&&edges.length>0;
      for(const q of arriving?edges:nodes){
        if(arriving)dir=q[q.street.axis]<0?1:-1;
        const s=q.street;
        const score=Math.abs(q[s.cross]-s.middle-dir*lane*s.spread)+
          (people.length<3?Math.max(0,distance(q,player)-28):0)+Math.random()*6;
        if(score<best&&available(q)){
          start=q;best=score;
        }
      }
      if(!start)return;
      if(arriving)dir=start[start.street.axis]<0?1:-1;
      addPerson(type,start,arriving,dir,lane);
    }
    function addPerson(type,start,arriving,dir,lane){
      people.push({type,skin:nextSkin++%6,flip:1,origin:arriving?start:null,node:start,x:start.x,z:start.z,path:[],pause:0,dir,lane,vx:0,vz:0,first:true,side:0,
        angle:Math.random()*6.28,step:Math.random(),walk:0,fade:0,blocked:0,lastTalk:-100,
        speed:((type.motion==='pass'?6.0:4.9)+Math.random()*1.4)*actorScale,size:.92+Math.random()*.10,
      });
    }
    // Greeters stay beside the doorway, leaving the threshold clear. They
    // occupy a normal crowd slot and participate in pedestrian avoidance.
    function postGreeter(entry){
      const d=entry.door,nx=d.nx??0,nz=d.nz??1;
      for(const side of [1,-1]){
        const x=entry.x+side*4.6*nz,z=entry.z-side*4.6*nx;
        const spot={x,z};
        if(!fits(world,x,z)||!clear(world,entry,spot)||
          [...people,...obstacles].some(q=>distance(spot,q)<4.5))continue;
        // Only reserve a location. The bound character is drawn by the
        // same portrait renderer as other scene actors, never as a walker.
        people.push({post:entry,staff:d.staff,x,z,angle:Math.atan2(nx,nz),
          walk:0,fade:0,lastTalk:-100});
        return;
      }
    }
    function plan(p){
      const s=p.node.street,a=s.axis,b=s.cross;
      if(p.dir*(p.dir>0?s.hi-p[a]:s.lo-p[a])<5)p.dir*=-1;
      // Reserve shop approaches. A visitor resumes through traffic after a stop.
      const visitor=p.type.motion!=='pass'&&!p.visit&&!p.shopped;
      const stops=visitor?shops.filter(q=>!q.door.closed&&q.street===s&&
        (q[a]-p[a])*p.dir>7&&people.every(o=>o===p||!o.visit||distance(o.visit,q)>5)):[];
      const preferred=stops.filter(q=>{
        const name=q.door.name||'',intent=[p.type.role,...(p.type.lines||[])].join('');
        return /超市|杂货|菜场|果铺/.test(name)&&/买菜|采购|超市|主妇|菜价/.test(intent)||
          /书店|书局/.test(name)&&/学生|读书|买书/.test(intent)||
          /饭店|餐厅|食堂|面包/.test(name)&&/吃饭|午饭|面包|饿/.test(intent);
      });
      p.visit=stops.length&&Math.random()<(p.type.motion==='browse'?.9:.35)?
        pick(preferred.length?preferred:stops):null;
      const end=p.dir>0?s.hi:s.lo, lateral=s.middle+p.dir*p.lane*s.spread;
      let goal=p.visit;
      const exits=edges.filter(q=>q.street===s&&p.dir*q[a]>0&&p.dir*(q[a]-p[a])>4);
      p.exit=false;
      if(!goal){
        let best=Infinity;
        for(const q of exits.length?exits:s.cells){
          if(q===p.node)continue;
          const score=Math.abs(q[a]-end)*2+Math.abs(q[b]-lateral)+
            (people.some(o=>o.path?.at(-1)===q)?4:0);
          if(score<best){goal=q;best=score}
        }
      }
      if(!goal)return;
      p.exit=!!goal.portal&&!p.visit;
      if(clear(world,p,goal))p.path=[goal];
      else{
        const start=s.cells.reduce((q,n)=>distance(p,n)<distance(p,q)&&clear(world,p,n)?n:q,p.node);
        p.path=[start,...route(start,goal)];
      }
    }
    function face(p,x,z,dt){
      const turn=Math.atan2(x,z)-p.angle;
      const delta=Math.atan2(Math.sin(turn),Math.cos(turn));
      p.angle+=Math.max(-dt*3.8,Math.min(dt*3.8,delta*(1-Math.exp(-dt*9))));
    }
    const choices=[0,.32,-.32,.65,-.65,1,-1,1.45,-1.45,2,-2];
    function move(p,dt){
      p.walk*=Math.exp(-dt*9);
      if(p.post){
        const d=p.post.door,viewer=obstacles[0];
        const nx=d.nx??0,nz=d.nz??1;
        if(viewer&&distance(viewer,p)<14&&(viewer.x-p.x)*nx+(viewer.z-p.z)*nz>0)
          face(p,viewer.x-p.x,viewer.z-p.z,dt);
        else face(p,nx,nz,dt);
        return;
      }
      if(p.visit?.door.closed){
        if(p.transition==='in'){p.transition='out';p.phase=1-p.phase}
        p.visit=null;p.path=[];p.pause=0;p.shopped=true;
      }
      if(p.transition){
        const entering=p.transition==='in',entry=p.node,d=entry.door;
        const dx=d.x-entry.x,dz=d.z-entry.z;
        face(p,entering?dx:-dx,entering?dz:-dz,dt);
        if(entering&&(p.pause-=dt)>0)return;
        const step=Math.min(dt*1.15,1-p.phase);
        const phase=p.phase+step,u=entering?phase:1-phase;
        const next={x:entry.x+dx*u,z:entry.z+dz*u};
        if(obstacles.some(o=>distance(o,next)<4.2&&distance(o,next)<distance(o,p))||
           people.some(o=>o!==p&&distance(o,next)<3&&distance(o,next)<distance(o,p))){
          if((p.blocked+=dt)>2){
            if(entering){p.transition='out';p.phase=1-p.phase;p.visit=null;p.shopped=true}
            else if(p.phase<.1)p.done=true;
          }
          return;
        }
        advanceStride(p,distance(p,next));
        p.blocked=0;p.phase=phase;p.x=next.x;p.z=next.z;p.walk=.9;
        if(phase>=1){
          if(entering){
            p.done=true;
            if(inside.length<20)inside.push({person:p,entry,at:time+7+Math.random()*12});
          }else p.transition=null;
        }
        return;
      }
      if((p.pause-=dt)>0){
        const d=p.visit?.door;
        if(d)face(p,d.x-p.x,d.z-p.z,dt);
        return;
      }
      if(!p.path.length)plan(p);
      if(!p.path.length)return;
      // Look past grid corners when the whole body can clear the shortcut.
      if(p.path.length>1&&time>=(p.check||0)){
        for(let i=p.path.length-1;i>0;i--){
          if(clear(world,p,p.path[i])){p.path.splice(0,i);break}
        }
        p.check=time+.24;
      }
      const target=p.path[0],dist=distance(p,target);
      if(dist<.65){
        p.node=p.path.shift();
        if(!p.path.length){
          if(p.visit){
            p.transition='in';p.phase=0;p.pause=.9+Math.random()*1.8;
          }else if(p.exit)p.done=true;
          else p.pause=.35+Math.random()*.65;
          p.vx=p.vz=0;
        }
        return;
      }
      const dx=(target.x-p.x)/dist,dz=(target.z-p.z)/dist;
      if(p.first){p.first=false;p.angle=Math.atan2(dx,dz)}
      const speed=Math.min(p.speed,p.path.length===1?dist*2.3:Infinity);
      const nearby=[];
      for(const q of [...people,...obstacles]){
        if(q===p)continue;
        const x=q.x-p.x,z=q.z-p.z;
        if(x*x+z*z<400)nearby.push({x,z,vx:q.vx||0,vz:q.vz||0,r:q.type?3.1:4.3});
      }
      // Predict closest approach over the next 1.2 seconds. Prefer following
      // slower walkers and hold the chosen passing side until clear.
      let best=Infinity,vx=0,vz=0,turn=0;
      for(const angle of choices){
        const c=Math.cos(angle),s=Math.sin(angle);
        const ux=dx*c-dz*s,uz=dz*c+dx*s;
        const pace=speed*Math.max(.12,Math.min(1,.38+ux*Math.sin(p.angle)+uz*Math.cos(p.angle)));
        for(const factor of [1,.55,0]){
          if(!factor&&angle)continue;
          const x=ux*pace*factor,z=uz*pace*factor;
          let cost=angle*angle+(2.6+3*p.blocked)*(1-factor)**2+.025*((x-p.vx)**2+(z-p.vz)**2)/(actorScale*actorScale);
          if(angle*p.side<0)cost+=.55;
          if(cost>=best)continue;
          for(const q of nearby){
            const rx=x-q.vx,rz=z-q.vz,dot=q.x*rx+q.z*rz;
            if(dot<=0)continue;
            const t=Math.min(1.2,dot/(rx*rx+rz*rz));
            const gap=Math.hypot(q.x-rx*t,q.z-rz*t)-q.r;
            if(gap<1.35)cost+=(1.35-gap)**2*(gap<0?7:1.2)/(t+.35);
          }
          if(cost>=best)continue;
          const look=Math.min(.38,dist/Math.max(1,pace));
          if(factor&&!clear(world,p,{x:p.x+x*look,z:p.z+z*look}))continue;
          best=cost;vx=x;vz=z;turn=angle;
        }
        if(best<.1)break;
      }
      if(turn)p.side=Math.sign(turn);
      else if(!nearby.length)p.side=0;
      const k=1-Math.exp(-dt*7);
      p.vx+=(vx-p.vx)*k;p.vz+=(vz-p.vz)*k;
      const x=p.vx*dt,z=p.vz*dt;
      if(!fits(world,p.x+x,p.z+z)||nearby.some(q=>
        Math.hypot(q.x-x,q.z-z)<Math.min(q.r-.12,Math.hypot(q.x,q.z)))){
        p.vx=p.vz=0;
      }else{
        p.x+=x;p.z+=z;
      }
      const v=Math.hypot(p.vx,p.vz);
      if(v>.45)face(p,p.vx,p.vz,dt);
      else face(p,dx,dz,dt);
      advanceStride(p,v*dt);
      p.walk+=(1-Math.exp(-dt*9))*Math.min(1,v/3);
      if(v>.45)p.blocked=0;
      else if((p.blocked+=dt)>1.6){
        // Rejoin a reachable lane around a queue or an occupied doorway.
        const open=n=>nearby.every(q=>Math.hypot(n.x-p.x-q.x,n.z-p.z-q.z)>q.r+.45);
        const cells=p.node.street.cells.filter(open);
        const start=cells.reduce((q,n)=>(!q||distance(p,n)<distance(p,q))&&clear(world,p,n)?n:q,null);
        const end=p.path.at(-1);
        const goal=cells.reduce((q,n)=>!q||distance(n,end)<distance(q,end)?n:q,null);
        const path=start&&route(start,goal,open);
        if(path?.length){
          p.path=[start,...path];p.check=time+2;
          if(goal!==end){p.visit=null;p.exit=false}
        }else{
          p.path=[];p.visit=null;p.dir*=-1;
        }
        p.blocked=0;
      }
    }
    function project(p,camera){
      point.set(p.x,world.height(p.x,p.z)-(world.projectedDrop?.(p.x,p.z)??0)+portraitHeight*(p.post?1:p.size),p.z).project(camera);
      return Math.abs(point.x)<.73&&Math.abs(point.y)<.77&&Math.abs(point.z)<1;
    }
    let speakerChars=[],nextGreeting=1.2;
    function talk(spec,player,camera){
      bubble.style.display='none';
      if((speaker?.post&&(!world.staffReady(speaker.staff.id)||speaker.retire))||speaker?.fade<.7||spec.quiet||time>=until||!people.includes(speaker))speaker=null;
      if(spec.quiet)return;
      // A player arriving between ambient lines should still hear the nearby
      // greeter. Share one bubble and never interrupt a line in progress.
      if(!speaker&&(time>=nextTalk||time>=nextGreeting)){
        const ready=q=>(!q.post||world.staffReady(q.staff.id))&&!q.retire&&!q.transition&&q.fade>.95&&time-q.lastTalk>65;
        const candidates=people.filter(q=>ready(q)&&
          (q.post?time>=nextGreeting:time>=nextTalk)&&
          distance(q,player)<(q.post?24:35)&&project(q,camera));
        if(time<nextTalk&&!candidates.length){nextGreeting=time+.35;return}
        const p=pick(candidates.filter(q=>q.post))||pick(candidates);
        if(!p){nextTalk=time+3;nextGreeting=time+.35;return}
        const door=p.post?.door;
        const lines=door?(door.lines?.length?door.lines:[door.call]):p.type.lines||[];
        const text=pick(lines.filter(s=>(door?(lines.length===1||s!==p.lastLine):!recent.includes(s))&&
          (!/午休|午饭|中午/.test(s)||(spec.minute>=660&&spec.minute<840))&&
          (!/晚饭|傍晚/.test(s)||(spec.minute>=900&&spec.minute<1170))&&
          (!/天气不错|晴天/.test(s)||!spec.weather||spec.weather==='none'||spec.weather==='clear')));
        if(text){
          speakerChars=Array.from(text);speaker=p;until=time+3.8;p.lastTalk=time;
          p.lastLine=text;nextGreeting=time+6;
          recent.push(text);if(recent.length>5)recent.shift();
          nextTalk=time+12+Math.random()*13;
        }else if(door)nextGreeting=time+3;else nextTalk=time+3;
      }
      if(speaker&&project(speaker,camera)){
        const age=time-speaker.lastTalk;
        const n=Math.floor(speakerChars.length*Math.min(1,age/Math.max(.2,Math.min(2.6,speakerChars.length*.045))));
        line.textContent=speakerChars.slice(0,n).join('');
        rest.textContent=speakerChars.slice(n).join('');
        bubble.style.opacity=.97*Math.min(1,age/.18,(until-time)/.2);
        bubble.style.display='block';bubble.style.left=(1+point.x)*50+'%';bubble.style.top=(1-point.y)*50+'%';
      }
    }
    function inView(p,camera){
      point.set(p.x,world.height(p.x,p.z)-(world.projectedDrop?.(p.x,p.z)??0)+4,p.z).project(camera);
      return Math.abs(point.x)<1.25&&Math.abs(point.y)<1.45&&Math.abs(point.z)<1.05;
    }
    function tick(dt,spec,player,camera,npcs=[],budget){
      dt=Math.min(.1,dt);
      while(inside.length&&inside[0].at+60<time)inside.shift();
      obstacles=player.avoid===false?npcs:[player,...npcs];
      time+=dt;
      body.castShadow=budget?.cast??true;
      const limit=Math.min(budget?.limit??20,Math.floor(nodes.length/4));
      const posts=[];
      if(world.syncStaff&&world.staffReady)for(const q of shops){
        if(posts.length>=Math.min(2,limit))break;
        const d=q.door;
        if(d.closed||!d.call||!d.staff?.id||!d.staff.url||
           posts.some(other=>other.door.staff.id===d.staff.id))continue;
        posts.push(q);
      }
      const walkers=spec.types?.length?population(spec,spec.minute,spec.weather,spec.period,capacity):0;
      const count=Math.min(limit,walkers+posts.length);
      if(people.length>=count||time>3.5)initial=false;
      if(time>=nextSpawn){
        for(const q of posts){
          if(people.length>=limit)break;
          if(!people.some(p=>p.post===q))postGreeter(q);
        }
        if(people.length<count&&walkers&&people.filter(p=>!p.post).length<count-posts.length)
          spawn(spec,player);
        nextSpawn=time+.15;
      }
      for(const mesh of group.children)mesh.count=0;
      const walkersHere=people.filter(p=>!p.post);
      for(const p of people)if(p.post){
        p.retire=!posts.includes(p.post);
        if(!p.retire)p.staff=p.post.door.staff;
      }
      const excess=Math.max(0,walkersHere.length-(count-posts.length));
      if(walkersHere.filter(p=>p.retire).length!==excess){
        for(const p of walkersHere){
          p.retire=false;
          p.priority=distance(p,player)+(inView(p,camera)?0:1000)-
            (p===speaker||p.transition?2000:0);
        }
        for(const p of walkersHere.sort((a,b)=>b.priority-a.priority).slice(0,excess))p.retire=true;
      }
      for(let i=people.length-1;i>=0;i--){
        const p=people[i];
        p.life=Math.max(0,Math.min(1,(p.life||0)+(p.retire?-1:1)*dt*2));
        if(!p.life&&p.retire){people.splice(i,1);continue}
        const oldX=p.x,oldZ=p.z;
        move(p,dt);
        if(!p.post&&p.fade>.5)world.actorStep?.(p,p.x-oldX,p.z-oldZ,actorScale*p.size);
        if(p.done){initial=false;p.done=false;people.splice(i,1);continue}
      }
      // Retire at the portal, not at the centre of the street. A returning
      // shopper takes a free slot and never raises the population cap.
      const portraits=[];
      for(const p of people){
        let alpha=p.life;
        if(p.transition)alpha*=p.transition==='in'?1-p.phase:p.phase;
        if(p.origin){
          alpha*=Math.min(1,distance(p,p.origin)/8);
          if(distance(p,p.origin)>=8)p.origin=null;
        }
        if(p.exit&&p.path.length)alpha*=Math.min(1,distance(p,p.path.at(-1))/8);
        p.fade=alpha;
        if(p.post){
          if(!p.retire)portraits.push({id:p.staff.id,url:p.staff.url,x:p.x,z:p.z,
            facing:p.x>player.x?'W':'E',opacity:alpha});
          continue;
        }
        if(budget&&!inView(p,camera))continue;
        draw(p,camera);
      }
      const rain=world.roadReflection?.()??0;
      if(rain&&!reflection)reflection=reflect(T,body,6/208);
      reflection?.update(rain);
      poses.needsUpdate=tones.needsUpdate=true;
      for(const mesh of group.children){
        mesh.geometry.attributes.crowdFade.needsUpdate=true;
        mesh.instanceMatrix.needsUpdate=true;
      }
      world.syncStaff?.(portraits);
      talk(spec,player,camera);
    }
    function dispose(){
      world.syncStaff?.([]);
      reflection?.dispose();
      scene.remove(group);bubble.remove();depth.dispose();atlas.dispose();inside.length=0;
      for(const mesh of group.children){mesh.dispose();mesh.geometry.dispose();mesh.material.dispose()}
    }
    return {tick,dispose,get count(){return people.length}};
  }
  return {create,portrait,groundTint,breathScale,reflect,population,streets,route,performanceBudget};
})();
