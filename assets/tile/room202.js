// Local apartment trial. Artwork, depth and hand-traced footprints share a 1024 x 512 projection.
window.createRoom202 = async function (T, decode, createRig) {
  const [art,depth] = await Promise.all(['room202-art.png','room202-depth.png'].map(url=>decode(url)));
  function texture(image){
    const t=new T.Texture(image);
    t.minFilter=T.LinearFilter;
    t.generateMipmaps=false;
    t.needsUpdate=true;
    return t;
  }
  // Depth V2 high and low bytes in RG, apartment silhouette in B.
  const uniforms={
    art:{value:texture(art)}, depthField:{value:texture(depth)},
    gradient:{value:0.002210607778047146}, intercept:{value:-0.44116331472898274},
    day:{value:1},gold:{value:0},side:{value:0},bulb:{value:0},
    cloud:{value:0},skyTint:{value:new T.Vector3()},precip:{value:0},seconds:{value:0},flash:{value:0},
    moving:{value:0},point:{value:new T.Vector2()},viewport:{value:new T.Vector3()}
  };
  const material=new T.ShaderMaterial({
    uniforms,extensions:{fragDepth:true},
    vertexShader:`
      varying vec2 v;
      uniform vec3 viewport;
      void main(){
        v=vec2(viewport.z,.5)+position.xy*viewport.xy;
        gl_Position=vec4(position.xy,0.,1.);
      }`,
    fragmentShader:`
varying vec2 v;
uniform sampler2D art,depthField;
uniform float gradient,day,gold,side,bulb,moving,intercept;
uniform vec2 point;
uniform vec3 skyTint;
uniform float cloud,precip,seconds,flash;
float pane(vec2 p,vec2 lo,vec2 hi){
 vec2 d=min(p-lo,hi-p);
 return smoothstep(0.,2.,min(d.x,d.y));
}
// Only the glass of the apartment's four windows receives precipitation.
float glassMask(vec2 p){
 vec2 q=p-vec2(115.,232.);
 vec2 left=vec2(q.x-.14*q.y,q.y+.95*q.x);
 float glass=pane(left,vec2(-25.,-31.),vec2(25.,30.));
 // Exclude the foreground beam and mullions.
 glass+=pane(p,vec2(295.,64.),vec2(379.,135.))
        *smoothstep(6.,9.,abs(p.y-109.)) *smoothstep(1.,3.,abs(p.x-335.));
 glass+=pane(p,vec2(455.,65.),vec2(546.,151.))
        *smoothstep(1.,3.,abs(p.x-506.));
 glass+=pane(p,vec2(645.,99.),vec2(728.,139.));
 return glass;
}
float particles(vec2 p){
 bool snow=precip<0.;
 float speed=snow?38.:245.;
 p.x+=p.y*.15-(snow?7.*sin(seconds*1.7+p.y*.04):0.);
 p.y-=seconds*speed;
 vec2 cell=p/(snow?13.:18.);
 vec2 id=floor(cell);
 vec2 seed=fract(sin(vec2(dot(id,vec2(13.1,78.2)),dot(id,vec2(32.6,17.3))))*4375.1);
 vec2 d=fract(cell)-.5-(seed-.5)*vec2(.8,.35);
 return (1.-smoothstep(.3,1.,length(d*(snow?vec2(8.):vec2(24.,3.4)))))*step(seed.x,abs(precip));
}
float zAt(vec2 p){return dot(texture2D(depthField,vec2(p.x/1024.,1.-p.y/512.)).rg,vec2(256.,1.)/257.)*1.73205/gradient;}
float spot(vec2 p,vec2 center,vec2 span){vec2 q=(p-center)/span;return exp(-dot(q,q));}
float pointPower(vec3 l,vec3 n,float radius){
 float f=max(dot(n,normalize(l)),0.);
 return (0.16+.84*f)*exp(-dot(l,l)/(radius*radius));
}
void main(){
 vec2 p=vec2(v.x,1.-v.y)*vec2(1024.,512.);
 vec3 src=texture2D(art,v).rgb;
 float mask=texture2D(depthField,v).b;
 gl_FragDepthEXT=1.;
 
 vec3 outside=mix(vec3(.081,.11,.16),vec3(.94,.95,.94),day*day);
 outside*=skyTint*(1.-.29*cloud)+flash*.16;
 if(any(lessThan(v,vec2(0.)))||any(greaterThan(v,vec2(1.)))||mask<.01){gl_FragColor=vec4(outside,1.);return;}
 float z=zAt(p);
 vec2 dx=vec2(3.,0.),dy=dx.yx;
 float gx=(zAt(p+dx)-zAt(p-dx))/6.;
 float gy=(zAt(p+dy)-zAt(p-dy))/6.;
 vec3 n=normalize(vec3(-clamp(vec2(gx,gy),-3.,3.),1.));
 // Project relative depth into the orthographic camera. Keep the floor clear of the feet.
 float eq=z/1.73205-intercept/gradient;
 if(eq-p.y>15.)gl_FragDepthEXT=clamp((1599.-1.73205*(eq-262.))/3999.,0.,1.);
 vec3 incoming=normalize(vec3(side,-.97,.14+.55*day));
 float facing=max(dot(n,incoming),0.);
 float lightness=dot(src,vec3(.26,.62,.12));
 vec3 base=mix(vec3(lightness),src,.57+.43*day);
 base*=1.-(1.-day)*.27*smoothstep(.49,.92,lightness);
 vec3 ambient=mix(vec3(.248,.346,.55),vec3(.77,.805,.86),day);
 vec3 sunlight=mix(vec3(.40,.36,.29),vec3(.94,.43,.14),gold);
 float win=spot(p,vec2(492.,124.),vec2(123.,106.))+spot(p,vec2(340.,101.),vec2(86.,64.))+spot(p,vec2(113.,226.),vec2(53.,80.))+spot(p,vec2(691.,128.),vec2(64.,52.));
 vec3 illumination=ambient+sunlight*day*(.18+.76*facing)*(1.-cloud)+vec3(.06,.14,.29)*(1.-day)*(win+.2*facing);
 illumination*=skyTint*(1.-cloud*(.08+.16*day));
 illumination+=vec3(.4,.5,.68)*flash*(.35+win);
 // Reduce highlights already painted into the floor under overcast skies.
 float shade=1.-day*(1.-cloud);
 float floorShade=shade*smoothstep(190.,255.,p.y);
 float highlights=max(0.,lightness-.34);
 base=mix(base,vec3(lightness),.25*floorShade*smoothstep(.34,.84,lightness));
 base*=1.-floorShade*.66*highlights/max(.34,lightness);
 base*=1.-cloud*day*.14*smoothstep(.49,.92,lightness);
 vec3 world=vec3(p,z);
 vec3 warm=vec3(1.42,.99,.55);
 vec3 lamp1=vec3(345.,175.,zAt(vec2(345.,376.))+100.);
 vec3 lamp2=vec3(801.,159.,zAt(vec2(801.,364.))+106.);
 float pool=pointPower(lamp1-world,n,244.)+pointPower(lamp2-world,n,239.);
 vec3 task=vec3(675.,145.,zAt(vec2(675.,292.))+76.);
 // Diffuse bounce near the floor lifts the entry and seating without clipping walls.
 float bounce=spot(p,vec2(498.,336.),vec2(366.,166.));
 float bedroom=spot(p,vec2(327.,210.),vec2(124.,93.));
 illumination+=bulb*warm*(.95*pool+.38*bounce+.29*bedroom+.68*pointPower(task-world,n,148.));
 vec3 lamp3=vec3(point+vec2(0.,-66.),zAt(point)+100.);
 float torch=pointPower(lamp3-world,n,153.)*moving;
 illumination+=torch*vec3(3.65,2.87,1.88);
 vec3 col=base*illumination+vec3(.08,.049,.021)*(pool*bulb+torch);
 col+=win*vec3(.046,.052,.075)*lightness;
 float glass=glassMask(p);
 if(glass>0.){
   col=mix(col,skyTint*(.13+.62*day),glass*cloud*.36);
   if(precip!=0.)col+=glass*particles(p)*vec3(.48,.56,.61);
 }
 vec3 excess=max(col-.81,0.);
 col=min(col,vec3(.81))+.19*(1.-exp(-excess/.19));
 gl_FragColor=vec4(mix(outside,col,mask),1.);
}`
  });
  const scene=new T.Scene(),camera=new T.OrthographicCamera(-512,512,256,-256,1,4000);
  const backdrop=new T.Mesh(new T.PlaneGeometry(2,2),material);
  backdrop.renderOrder=-10;backdrop.frustumCulled=false;
  const body=new T.Group(),rig=createRig(body,0x356977);
  body.scale.setScalar(15.5);
  const sun=new T.DirectionalLight(),ambient=new T.HemisphereLight(0xfff3da,0xbfa088),light=new T.PointLight(0xffbf77,0,450,2);
  scene.add(backdrop,body,sun,ambient,light);
  const shadow=new T.Mesh(new T.PlaneGeometry(51,38),new T.ShaderMaterial({
    transparent:true,depthWrite:false,
    vertexShader:'varying vec2 v;void main(){v=uv;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}',
    fragmentShader:'varying vec2 v;void main(){gl_FragColor=vec4(.08,.042,.015,.62*(1.-smoothstep(0.,.5,distance(v,vec2(.5)))));}'
  }));
  shadow.rotation.x=-Math.PI/2;scene.add(shadow);

  const floor=[
    [[95.2,444.5],[174.3,282.3],[427.7,275.9],[447.9,214.7],[574.3,215.9],[580.1,266.7],[822,266.7],[901.1,447.4],[567.4,447.4],[559.9,387.3],[430.6,387.3],[424.8,445.6]],
    [[229.2,291.5],[260.3,180.1],[402.9,178.9],[408.1,288.6]],
    [[426,281.1],[438.1,215.9],[566.3,216.5],[581.3,290.9]],
    [[747.5,278.8],[751.5,220.5],[793.7,220.5],[819.7,275.9]],
    [[432.3,375.2],[555.9,375.2],[563.4,482.6],[432.9,482.6]]
  ];
  const obstacles=[
    [[233.2,270.1],[251.7,222.2],[275.3,182.4],[357.3,173.7],[402.9,183.6],[395.4,243.6],[255.1,245.3],[243,270.7]],
    [[403.5,177.2],[415,176.6],[428.9,276.5],[406.4,282.3]],
    [[428.9,219.3],[450.8,219.3],[450.8,248.8],[429.5,248.8]],
    [[543.7,217.6],[572.6,215.3],[572,239],[547.2,239]],
    [[574.3,218.8],[633.2,219.9],[639,266.7],[579.5,267.3]],
    [[637.3,222.2],[743.5,221.7],[746.9,271.3],[638.4,266.1]],
    [[790.8,259.8],[826.6,259.8],[830.1,318.6],[787.9,318.1]],
    [[778.1,338.3],[850.8,325.6],[902.2,404.6],[802.3,419.6]],
    [[827.7,391.4],[893.5,379.2],[883.2,438.7],[845.1,444.5]],
    [[620.5,378.7],[636.1,349.8],[674.2,355.6],[679.4,397.1],[633.8,408.1]],
    [[586.5,417.3],[626.9,417.3],[631.5,442.7],[587.6,442.7]],
    [[447.9,462.9],[457.7,431.2],[486,431.8],[477.4,465.2]],
    [[111.4,393.7],[164.5,393.7],[174.9,419.1],[144.3,442.2],[109.1,435.2]],
    [[127,387.3],[173.7,300.7],[207.2,318.6],[209,345.2],[174.3,405.8]],
    [[179.5,273.6],[218.2,274.2],[215.3,305.9],[184.7,310]],
    [[226.3,384.4],[258.6,337.1],[300.7,342.3],[277.1,406.9],[234.9,404.6]],
    [[318.6,399.4],[357.3,309.4],[422,310],[402.3,425.4],[327.9,427.7]]
  ];
  const canvas=document.createElement('canvas');canvas.width=1024;canvas.height=512;
  const ctx=canvas.getContext('2d');
  function paint(polys,color){
    ctx.fillStyle=color;
    for(const points of polys){
      ctx.beginPath();
      for(const [u,v] of points)ctx.lineTo(u,v);
      ctx.fill();
    }
  }
  paint(floor,'white');paint(obstacles,'black');
  const pixels=ctx.getImageData(0,0,1024,512).data;
  function free(x,y){
    for(let i=-10;i<=10;i+=2)for(let j=-6;j<=6;j+=2){
      if(i*i/100+j*j/36<=1 && !(pixels[4*((Math.round(y)+j)*1024+Math.round(x)+i)]>=200))return false;
    }
    return true;
  }
  let navigation;
  const actors=new Map();
  const stops=[[512,314],[612,288],[724,336],[320,282],[488,245]];
  function occupied(cell,self){
    const close=p=>Math.hypot(cell.x-p.x,(cell.y-p.y)*1.6)<58;
    if(close({x,y}))return true;
    for(const actor of actors.values()){
      if(actor!==self&&close(actor.goal||actor.cell))return true;
    }
    return false;
  }
  function release(a){
    scene.remove(a.body,a.shadow);
    const resources=new Set();
    a.body.traverse(part=>{
      if(part.isMesh){
        resources.add(part.geometry);
        resources.add(part.material);
        if(part.material.map)resources.add(part.material.map);
      }
    });
    for(const resource of resources)resource.dispose();
    actors.delete(a.id);
    dirty=true;
  }
  function leave(){
    for(const a of actors.values())release(a);
  }
  function addPerson(spec,slot){
    navigation??=window.createRoom202Navigation(free);
    const entry=spec.following?[slot%2?460:540,421]:stops[slot%stops.length];
    const cell=navigation.nearest(...entry,occupied);
    if(!cell)return;
    const body=new T.Group(),foot=shadow.clone();
    const rig=createRig(body,[0xa56146,0x617452,0x664f80,0xa78851][slot%4]);
    body.scale.setScalar(15);
    const a={id:spec.id,url:spec.url,body,shadow:foot,rig,cell,x:cell.x,y:cell.y,
      phase:0,path:[],nextStop:slot,wait:1+slot*.8,plan:0};
    actors.set(a.id,a);
    scene.add(body,foot);
    dirty=true;
    if(!spec.url)return;
    // Depth-tested cutouts keep the character artwork behind furniture.
    new T.TextureLoader().load(spec.url,map=>{
      if(actors.get(a.id)!==a){map.dispose();return}
      map.colorSpace=T.SRGBColorSpace;
      const h=9.5,w=h*map.image.width/map.image.height;
      const material=new T.MeshLambertMaterial({map,alphaTest:.38,side:T.DoubleSide});
      const plane=new T.Mesh(new T.PlaneGeometry(w,h),material);
      plane.position.y=h/2;
      body.add(plane);
      rig.root.visible=false;
      a.plane=plane;
      dirty=true;
    },undefined,()=>{}); // Keep the rig when a portrait is unavailable or blocked by CORS.
  }
  function movePeople(dt,people){
    for(const a of actors.values()){
      const spec=people.find(p=>p.id===a.id);
      if(!spec||spec.url!==a.url)release(a);
    }
    let follower=0,resident=0;
    for(const spec of people){
      const slot=spec.following?follower++:resident++;
      if(!actors.has(spec.id))addPerson(spec,slot);
      const a=actors.get(spec.id);
      if(!a)continue;
      const oldX=a.x,oldY=a.y;
      if(dt>0&&!spec.resting){
        a.plan-=dt;
        if(spec.following&&a.plan<=0){
          // Replan at cell boundaries so a turn cannot cut through furniture.
          a.plan=.32;
          const side=slot%2?-1:1;
          const goal=navigation.nearest(x+side*68,y+19+Math.floor(slot/2)*38,p=>occupied(p,a));
          if(goal!==a.goal){
            a.goal=goal;
            const next=a.path.at(-1);
            a.path=navigation.route(next||a.cell,goal);
            if(next)a.path.push(next);
          }
        }else if(!spec.following&&!a.path.length&&(a.wait-=dt)<=0){
          a.nextStop=(a.nextStop+1)%stops.length;
          a.goal=navigation.nearest(...stops[a.nextStop],p=>occupied(p,a));
          a.path=navigation.route(a.cell,a.goal);
          a.wait=4+slot%3;
        }
        let budget=dt*(spec.following ? (a.path.length>9 ? 265 : 184) : 62);
        while(budget>0&&a.path.length){
          const next=a.path.at(-1),dx=next.x-a.x,dy=next.y-a.y;
          const distance=Math.hypot(dx,dy);
          if(distance>budget){
            a.x+=dx*budget/distance;a.y+=dy*budget/distance;break;
          }
          a.cell=a.path.pop();a.x=next.x;a.y=next.y;budget-=distance;
        }
      }
      const dx=a.x-oldX,dy=2*(a.y-oldY);
      animateWalker(a,dx,dy);
      if(a.plane&&dx)a.plane.scale.x=dx<0?-1:1;
    }
  }
  const player={body,rig,shadow};
  let x,y,dirty,lastKey;
  function reset(){
    [x,y]=[504,403];
    player.phase=0;dirty=true;player.wasMoving=false;rig.root.rotation.y=Math.PI;
  }
  function move(dt,drive){
    const dx=drive?.[0]||0,dy=drive?.[1]||0;
    const speed=dt*(drive?.[5] ? 220 : 155);
    const steps=Math.ceil(speed/1.5);
    const a=x,b=y;
    for(let i=0;i<steps;i++){
      const u=x+dx*speed/steps;
      if(free(u,y))x=u;
      const v=y+dy*speed/steps;
      if(free(x,v))y=v;
    }
    player.x=x;player.y=y;
    animateWalker(player,x-a,2*(y-b));
  }
  function animateWalker(actor,dx,dy){
    const {rig,body,shadow,x,y}=actor;
    const length=Math.hypot(dx,dy);
    if(length>0)rig.root.rotation.y=Math.atan2(dx,dy);
    actor.phase+=length*.054;
    const phase=actor.phase;
    const moving=length>0;
    body.position.set(x,moving?Math.abs(Math.sin(phase))*2:0,y*2);
    shadow.position.set(x,0,y*2);
    for(let i=0;i<2;i++){
      const swing=moving?Math.sin(phase+i*Math.PI):0,bend=Math.max(0,-swing)*.49;
      rig.legs[i][0].rotation.x=.39*swing-bend*.4;
      rig.legs[i][1].rotation.x=bend;
      rig.legs[i][2].rotation.x=-.39*swing-bend*.6;
      rig.arms[i][0].rotation.x=-.4*swing;
      rig.arms[i][1].rotation.x=-.22;
    }
    dirty ||= moving||actor.wasMoving;
    actor.wasMoving=moving;
  }
  // Cloud cover, sky colour and signed precipitation (negative for snow).
  const skies={
    none:[0,1,1,1,0],cloudy:[.64,.92,.96,1,0],
    rain:[.78,.82,.91,1,.57],heavyRain:[.94,.74,.85,.96,1],
    thunderstorm:[1,.69,.78,.93,1],snow:[.53,.95,1,1.08,-.55],
    blizzard:[.9,.84,.93,1.04,-1],fog:[.8,.96,.99,1,0],
    wind:[.22,.96,1,1,0],sandstorm:[.91,1,.79,.56,0]
  };
  function render(renderer,dt,drive,settings,environment,night,t,flash){
    if(settings.paused)dt=0;
    move(dt,drive);
    movePeople(dt,settings.people||[]);
    const {minute,lamp,torch}=settings;
    const {weather,period}=environment||{};
    const [cloud,r,g,b,precip]=skies[weather]||skies.none;
    // Limit idle weather animation to 20 fps. Dry rooms redraw only on change.
    const frame=precip?Math.floor(t/50):0;
    const key=[innerWidth,innerHeight,renderer.domElement.width,renderer.domElement.height,
      minute,lamp,torch,night,weather,period,frame,flash].join();
    if(!dirty && key===lastKey)return;
    const angle=(minute/60-6)*Math.PI/12;
    const day=1-(night??0),side=period==='evening'?1:-Math.cos(angle);
    const lit=lamp??day<.6;
    uniforms.day.value=day;uniforms.side.value=side;
    uniforms.gold.value=4*day*(1-day);
    uniforms.cloud.value=cloud;uniforms.skyTint.value.set(r,g,b);
    uniforms.precip.value=precip;uniforms.seconds.value=frame/20;
    uniforms.flash.value=+flash;
    uniforms.bulb.value=+lit;uniforms.moving.value=+torch;uniforms.point.value.set(x,y);
    sun.position.set(side*6,7,-2);sun.intensity=(.56+1.75*day)*(1-.85*cloud)+(+flash)*1.5;
    sun.color.setHex(0xabcaff).lerp(new T.Color(0xffc68a),day);
    ambient.color.setHex(0xbdd7ff).lerp(new T.Color(0xfff3da),day);
    ambient.color.r*=r;ambient.color.g*=g;ambient.color.b*=b;
    ambient.intensity=(1.05+1.05*day)*(1-.22*cloud)+(lit?1.2:0);
    if(lit)ambient.color.setHex(0xffe2bd);
    light.position.set(torch?x:x<540?345:800,145,(torch?y:360)*2+60);
    // The rig is in pixel units. Compensate for inverse-square attenuation.
    light.intensity=(lit?52000:0)+(torch?34000:0);
    // On narrow screens follow the walker horizontally. Never stretch the art.
    const aspect=innerWidth/innerHeight;
    const h=Math.max(558,Math.min(1024,1024/aspect)),w=h*aspect;
    const center=w>=1024?512:Math.max(w/2,Math.min(1024-w/2,x));
    camera.left=-w/2;camera.right=w/2;camera.top=h/2;camera.bottom=-h/2;
    camera.position.set(center,800,512+1600*Math.sqrt(.75));camera.lookAt(center,0,512);
    camera.updateProjectionMatrix();
    uniforms.viewport.value.set(w/2048,h/1024,center/1024);
    renderer.setRenderTarget(null);renderer.render(scene,camera);
    dirty=false;lastKey=key;
  }
  return {
    reset,render,leave,invalidate(){dirty=true},
    // Foot position on the outer half of the tiled entrance, past the slippers.
    get atExit(){return x>=432 && x<=564 && y>=438 && y<=483}
  };
};

window.createRoom202Navigation = function(free){
  // Build the reachable component once, using the same foot clearance as the player.
  function walkGraph(){
    const start={x:504,y:402,links:[]};
    const cells=[start],known=new Map([[start.y*1024+start.x,start]]);
    for(const cell of cells){
      for(const [dx,dy] of [[8,0],[-8,0],[0,6],[0,-6]]){
        const x=cell.x+dx,y=cell.y+dy,key=y*1024+x;
        if(!known.has(key)){
          const next=free(x,y)?{x,y,links:[]}:null;
          known.set(key,next);
          if(next)cells.push(next);
        }
        const next=known.get(key);
        if(next&&free(cell.x+dx/2,cell.y+dy/2))cell.links.push(next);
      }
    }
    return cells;
  }
  const cells=walkGraph();
  function nearest(u,v,exclude){
    let best,score=Infinity;
    for(const cell of cells){
      const d=(cell.x-u)**2+2*(cell.y-v)**2;
      if(d>=score||exclude?.(cell))continue;
      best=cell;score=d;
    }
    return best;
  }
  function route(start,end){
    if(!end||start===end)return [];
    const queue=[start],prev=new Map([[start,null]]);
    for(const cell of queue){
      for(const next of cell.links){
        if(prev.has(next))continue;
        prev.set(next,cell);
        if(next===end){
          const path=[];
          for(let p=end;p!==start;p=prev.get(p))path.push(p);
          return path;
        }
        queue.push(next);
      }
    }
    return [];
  }
  return {nearest,route};
};
