// Depth, collision and actor positions share a 1024 x 512 projection.
window.createRoom202 = async function (T, decode, decodeBundled, layout, source) {
  const [art,depth] = layout ? [source,await decode(layout.depth_url)] : await Promise.all(['room202-art.png','room202-depth.png'].map(url=>decode(url)));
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
    gradient:{value:layout?.gradient??0.002210607778047146}, intercept:{value:layout?.intercept??-0.44116331472898274},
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
 float win=${layout?'1.-smoothstep(.025,.075,abs(mask-.62745))':'spot(p,vec2(492.,124.),vec2(123.,106.))+spot(p,vec2(340.,101.),vec2(86.,64.))+spot(p,vec2(113.,226.),vec2(53.,80.))+spot(p,vec2(691.,128.),vec2(64.,52.))'};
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
 float glass=${layout?'win':'glassMask(p)'};
 if(glass>0.){
   col=mix(col,skyTint*(.13+.62*day),glass*cloud*.36);
   if(precip!=0.)col+=glass*particles(p)*vec3(.48,.56,.61);
 }
 vec3 excess=max(col-.81,0.);
 col=min(col,vec3(.81))+.19*(1.-exp(-excess/.19));
 gl_FragColor=vec4(mix(outside,col,${layout?'smoothstep(.01,.24,mask)':'mask'}),1.);
}`
  });
  const scene=new T.Scene(),camera=new T.OrthographicCamera(-512,512,256,-256,1,4000);
  const backdrop=new T.Mesh(new T.PlaneGeometry(2,2),material);
  backdrop.renderOrder=-10;backdrop.frustumCulled=false;
  const body=new T.Group();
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
  if(layout)ctx.drawImage(depth,0,0);
  else {paint(floor,'white');paint(obstacles,'black');}
  const pixels=ctx.getImageData(0,0,1024,512).data;
  function free(x,y){
    if(x<11||x>1012||y<7||y>504)return false;
    for(let i=-10;i<=10;i+=2)for(let j=-6;j<=6;j+=2){
      if(i*i/100+j*j/36<=1 && !(pixels[4*((Math.round(y)+j)*1024+Math.round(x)+i)+(layout?2:0)]>=200))return false;
    }
    return true;
  }
  const spawn=layout?.spawn??[504,403];
  if(layout&&!free(...spawn))throw Error('Room entrance obstructed');
  const collision=layout ? {size:[32,32],buildings:[],blocked_rows:
    Array.from({length:32},(_,j)=>Array.from({length:32},(_,i)=>
      free(i*32+16,j*16+8)?'0':'1').join(''))} : null;
  let navigation;
  const actors=new Map();
  const stops=[[512,314],[612,288],[724,336],[320,282],[488,245]];
  function occupied(cell,self){
    const close=p=>Math.hypot(cell.x-p.x,(cell.y-p.y)*1.6)<58;
    if(close({x,y}))return true;
    for(const actor of actors.values()){
      if(actor!==self&&(close(actor)||(actor.goal&&close(actor.goal))))return true;
    }
    return false;
  }
  const loader=new T.TextureLoader();
  let fallbackAtlas;
  function clearPortrait(a){
    a.url=null;
    if(!a.plane)return;
    a.body.remove(a.plane);
    a.plane.geometry.dispose();
    a.plane.material.map.dispose();
    a.plane.material.dispose();
    a.plane=null;
  }
  async function portrait(a,url,slot,spec){
    a.pose=spec?.pose??'stand';
    a.heightRatio=spec?.heightRatio;
    if(a.url===url)return;
    a.url=url;
    let map;
    if(url)map=await loader.loadAsync(url).catch(()=>null);
    const fallback=!map;
    if(fallback){
      fallbackAtlas??=decodeBundled('pedestrians.webp');
      const atlas=await fallbackAtlas;
      map=new T.Texture(atlas);
      map.repeat.set(1/16,1/6);
      map.offset.set(0,(5-slot%6)/6);
      map.needsUpdate=true;
    }
    if(a.url!==url){map.dispose();return}
    clearPortrait(a);
    a.url=url;
    map.colorSpace=T.SRGBColorSpace;
    const aspect=fallback?112/208:map.image.width/map.image.height;
    const ratio=a.pose==='sleep' ? (aspect>1 ? 1/aspect : .25)
      : a.pose==='crouch' ? .55 : a.pose==='sit' ? .68 : 1;
    const h=9.5*(fallback ? 1 : a.heightRatio??ratio);
    a.portraitHeight=h;
    const mat=new T.MeshLambertMaterial({map,alphaTest:.5,side:T.DoubleSide});
    const plane=new T.Mesh(new T.PlaneGeometry(h*aspect*Math.sqrt(.75),h),mat);
    plane.position.y=h*(.5-(fallback?6/208:0));
    if(!fallback)window.YoranMotion?.bind(map,url);
    plane.scale.x=a.facing||1;
    a.body.add(plane);
    a.plane=plane;
    dirty=true;
  }
  function release(a){
    scene.remove(a.body,a.shadow);
    clearPortrait(a);
    a.label.remove();
    actors.delete(a.id);
    dirty=true;
  }
  function leave(){
    clearPortrait(player);
    for(const a of actors.values())release(a);
  }
  function addPerson(spec,slot){
    navigation??=window.createRoom202Navigation(free,layout?.spawn);
    const entry=spec.following?[spawn[0]+(slot%2?-44:44),spawn[1]+12]:stops[slot%stops.length];
    const cell=navigation.stageSlot(layout?.stage_marks?.[spec.zone],spec.anchor,occupied)
      ??navigation.nearest(...entry,occupied);
    if(!cell)return;
    const body=new T.Group(),foot=shadow.clone();
    body.scale.setScalar(15);
    const label=document.createElement('span');
    label.setAttribute('data-yoran-npcs','');
    label.style.cssText='position:fixed;left:0;top:0;pointer-events:none;z-index:1;color:#f6f1e4;font:700 15px system-ui;letter-spacing:.8px;white-space:nowrap;text-shadow:0 1px 3px #000,0 0 6px #0009';
    document.body.appendChild(label);
    const a={id:spec.id,label,body,shadow:foot,cell,x:cell.x,y:cell.y,
      phase:0,path:[],nextStop:slot,wait:1+slot*.8,plan:0};
    actors.set(a.id,a);
    scene.add(body,foot);
    dirty=true;
    portrait(a,spec.url||'',slot+1,spec);
  }
  function face(a,target,away){
    if(!target||Math.abs(target.x-a.x)<1)return;
    const side=(target.x<a.x)!==away?-1:1;
    if(a.facing===side)return;
    a.facing=side;
    if(a.plane)a.plane.scale.x=side;
    dirty=true;
  }
  function movePeople(dt,people,story){
    for(const a of actors.values()){
      const spec=people.find(p=>p.id===a.id);
      if(!spec)release(a);
    }
    let follower=0,resident=0;
    // Create everyone before resolving cross-actor references.
    const cast=people.map(spec=>{
      const slot=spec.following?follower++:resident++;
      if(!actors.has(spec.id))addPerson(spec,slot);
      return {spec,slot,a:actors.get(spec.id)};
    });
    for(const {a,spec,slot} of cast){
      if(!a)continue;
      if(a.label.textContent!==(spec.name||''))a.label.textContent=spec.name||'';
      portrait(a,spec.url||'',slot+1,spec);
      const oldX=a.x,oldY=a.y;
      const opacity=spec.opacity??1;
      if(a.plane && a.plane.material.opacity!==opacity){
        a.plane.material.transparent=true;
        a.plane.material.alphaTest=opacity < 1 ? .01 : .5;
        a.plane.material.opacity=opacity;
        a.plane.material.needsUpdate=true;
        a.label.style.opacity=opacity;
        a.shadow.visible=opacity>.5;
        dirty=true;
      }
      const target=spec.look==='player'?player:actors.get(spec.look);
      const order=spec.order&&!story&&!spec.controlled?spec.order:null;
      if(!order)a.orderKey=a.receipt=null;
      const controlled=order?true:navigation.direct(a,spec,story,target,p=>occupied(p,a));
      if(order&&!spec.resting&&dt>0){
        navigation.order(a,order,x,y,p=>occupied(p,a));
      }
      const canMove=controlled ? a.goal!=null : !story;
      const following=spec.following&&!controlled&&!story&&!spec.resting;
      const gap=Math.hypot(x-a.x,y-a.y)-Math.floor(slot/2)*32;
      if(!following){
        a.followDelay=a.followSpeed=0;
      }else if(dt>0){
        if(gap>=32&&gap<=(a.path.length?82:119)&&!occupied(a,a)){
          a.followDelay=a.followSpeed=0;
          a.path=[];a.goal=null;
          animateWalker(a,0,0);
          continue;
        }
        a.followDelay=(a.followDelay||0)+dt;
        if(a.followDelay<.32+.13*(slot%4)){animateWalker(a,0,0);continue;}
        const targetSpeed=gap<32?55:Math.min(178,Math.max(60,75+(gap-85)*.9));
        a.followSpeed=(a.followSpeed||0)+(targetSpeed-(a.followSpeed||0))*(1-Math.exp(-5*dt));
      }
      if(dt>0&&!spec.resting&&canMove){
        if(!controlled){
          a.plan-=dt;
          if(spec.following&&a.plan<=0){
            // Replan at cell boundaries so a turn cannot cut through furniture.
            a.plan=.32;
            const side=slot%2?-1:1;
            const goal=navigation.nearest(x+side*78,y+25+Math.floor(slot/2)*38,p=>occupied(p,a));
            if(goal!==a.goal){
              a.goal=goal;
              const next=a.path.at(-1);
              a.path=navigation.route(next||a.cell,goal);
              if(next)a.path.push(next);
            }
          }else if(!spec.following&&!spec.hold&&!a.path.length&&(a.wait-=dt)<=0){
            a.nextStop=(a.nextStop+1)%stops.length;
            a.goal=navigation.nearest(...stops[a.nextStop],p=>occupied(p,a));
            a.path=navigation.route(a.cell,a.goal);
            a.wait=4+slot%3;
          }
        }
        let budget=dt*(story ? 152 : following ? a.followSpeed : 62);
        while(budget>0&&a.path.length){
          const next=a.path.at(-1),dx=next.x-a.x,dy=next.y-a.y;
          const distance=Math.hypot(dx,dy);
          if(distance>budget){
            a.x+=dx*budget/distance;a.y+=dy*budget/distance;break;
          }
          a.cell=a.path.pop();a.x=next.x;a.y=next.y;budget-=distance;
        }
      }
      if(order&&a.orderKey===order[0]&&!a.path.length&&!a.receipt){
        a.receipt=[a.orderKey,!!a.goal&&a.cell===a.goal];
      }
      const dx=a.x-oldX,dy=2*(a.y-oldY);
      animateWalker(a,dx,dy);
      if((story||spec.look)&&dt>0&&!dx&&!dy)face(a,target,spec.action==='away'||spec.action==='withdraw');
    }
  }
  const player={id:'player',body,shadow};
  let x,y,dirty,lastKey,cameraX;
  let heads={};
  function reset(){
    [x,y]=spawn;cameraX=x;
    player.phase=0;dirty=true;player.wasMoving=false;player.facing=1;
  }
  function move(dt,drive,pace){
    const dx=drive?.[0]||0,dy=drive?.[1]||0;
    // The floor is stored at half depth. Normalize before moving so that
    // a vertical stride covers the same world distance as a lateral one.
    const speed=dt*pace*(drive?.[5] ? 151 : 77)/Math.max(1,Math.hypot(dx,dy));
    const steps=Math.ceil(speed/1.5);
    const a=x,b=y;
    for(let i=0;i<steps;i++){
      const u=x+dx*speed/steps;
      if(free(u,y))x=u;
      const v=y+dy*speed*.5/steps;
      if(free(x,v))y=v;
    }
    player.x=x;player.y=y;
    animateWalker(player,x-a,2*(y-b));
  }
  function animateWalker(actor,dx,dy){
    const {body,shadow,x,y}=actor;
    const length=Math.hypot(dx,dy);
    if(Math.abs(dx)>.001&&Math.abs(dx)>.24*Math.abs(dy)){
      actor.facing=dx<0?-1:1;
      if(actor.plane)actor.plane.scale.x=actor.facing;
    }
    actor.walkDistance=length;
    actor.walkDepth=length?dy/length:0;
    actor.phase+=length*.054;
    const phase=actor.phase;
    const moving=length>0;
    body.position.set(x,moving&&!actor.plane?.material.map.userData?.walk?Math.abs(Math.sin(phase))*2:0,y*2);
    shadow.position.set(x,0,y*2);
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
  function breathe(a,dt,environment){
    if(!a.plane)return;
    const map=a.plane.material.map;
    window.YoranMotion?.setStyle?.(map,environment?.characterStyle);
    if(window.YoranMotion?.tick(map,dt,a.walkDistance||0,a.portraitHeight*a.body.scale.x,environment?.paused,a.walkDepth||0,Math.PI/6,a.facing||1)){
      if(!a.plane.userData.walkWidth){
        const padding=map.userData.walkPadding??1;
        const width=a.portraitHeight*padding*Math.sqrt(.75)*map.image.width/map.image.height;
        a.plane.geometry.scale(width/a.plane.geometry.parameters.width,padding,1);
        a.plane.userData.walkWidth=true;
      }
      dirty=true;
    }
    a.walkDistance=0;
    const stretch=window.YoranCrowd.breathScale(a,a.id,dt,a.wasMoving,environment,a.pose);
    const height=a.body.scale.x*stretch;
    if(Math.abs(a.body.scale.y-height)>.0015 || (stretch===1 && a.body.scale.y!==height)){
      a.body.scale.y=height;
      dirty=true;
    }
  }
  function render(renderer,dt,drive,settings,environment,night,t,flash){
    if(settings.paused)dt=0;
    portrait(player,settings.playerUrl||drive?.[6]||'',0,settings.playerPose);
    move(dt,drive,settings.pace??.85);
    movePeople(dt,settings.people||[],settings.story);
    if(!settings.paused){
      breathe(player,dt,environment);
      for(const a of actors.values())breathe(a,dt,environment);
    }
    const speaker=actors.get(settings.speaker);
    const focus=speaker?x+.7*(speaker.x-x):x;
    if(Math.abs(cameraX-focus)>.25&&dt>0){
      cameraX+=(focus-cameraX)*(1-Math.exp(-dt*6));
      dirty=true;
    }
    const {minute,lamp,torch}=settings;
    const {weather,period}=environment||{};
    const [cloud,r,g,b,precip]=skies[weather]||skies.none;
    // Limit idle weather animation to 20 fps. Dry rooms redraw only on change.
    const frame=precip?Math.floor(t/50):0;
    const key=[innerWidth,innerHeight,renderer.domElement.width,renderer.domElement.height,
      minute,lamp,torch,night,weather,period,frame,flash,settings.speaker].join();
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
    // Room coordinates are in pixels. Compensate for inverse-square attenuation.
    light.intensity=(lit?52000:0)+(torch?34000:0);
    // On narrow screens follow the walker horizontally. Never stretch the art.
    const aspect=innerWidth/innerHeight;
    const h=Math.max(558,Math.min(1024,1024/aspect)),w=h*aspect;
    const center=w>=1024?512:Math.max(w/2,Math.min(1024-w/2,cameraX));
    camera.left=-w/2;camera.right=w/2;camera.top=h/2;camera.bottom=-h/2;
    camera.position.set(center,800,512+1600*Math.sqrt(.75));camera.lookAt(center,0,512);
    camera.updateProjectionMatrix();
    uniforms.viewport.value.set(w/2048,h/1024,center/1024);
    renderer.setRenderTarget(null);renderer.render(scene,camera);
    // Labels and dialogue use the same camera projection, including portrait zoom.
    const head=a=>[.5+(a.x-center)/w,.5+(a.y-256-(a.portraitHeight??9.5)*a.body.scale.y*Math.sqrt(.75))/h];
    heads={'player-dialogue':head(player)};
    for(const a of actors.values()){
      const [u,v]=head(a);
      if(a.plane)heads[a.id]=[u,v];
      const left=innerWidth*u,top=innerHeight*v;
      a.label.style.color=a===speaker?'#fff':'#f6f1e4';
      a.label.style.transform=`translate(${left}px,${top-5}px) translate(-50%,-100%)`;
    }
    dirty=false;lastKey=key;
  }
  return {
    reset,render,leave,invalidate(){dirty=true},
    // Foot position on the outer half of the tiled entrance, past the slippers.
    layout:collision,
    get position(){return [x,y]},
    get exit(){const [u,v]=layout?.exit??[498,460];return [u/1024,v/512]},
    get heads(){return heads},
    get receipts(){
      return Object.fromEntries(Array.from(actors).filter(([,a])=>a.receipt).map(([id,a])=>[id,a.receipt]));
    },
    get people(){
      return Object.fromEntries(Array.from(actors).filter(([,a])=>a.plane).map(([id,a])=>[id,[Math.round(a.x)/1024,Math.round(a.y)/512]]));
    },
    get atExit(){return layout ? Math.hypot(x-layout.exit[0],(y-layout.exit[1])*1.5)<32 : x>=432 && x<=564 && y>=438 && y<=483}
  };
};

window.createRoom202Navigation = function(free,spawn=[504,402]){
  // Build the reachable component once, using the same foot clearance as the player.
  function walkGraph(){
    const start={x:spawn[0],y:spawn[1],links:[]};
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
  function stageGoal(actor,target,action,exclude){
    if(!target||!['approach','withdraw'].includes(action))return;
    const dx=actor.x-target.x,dy=actor.y-target.y;
    const gap=Math.hypot(dx,dy*1.6);
    if(gap<1||(action==='approach'&&gap<=78))return;
    const distance=action==='approach'?72:gap+62;
    // Prefer the current side of the addressee. Never cross the room to
    // "retreat" or take an occupied slot when the ideal mark is blocked.
    return nearest(target.x+dx*distance/gap,target.y+dy*distance/gap,p=>{
      const u=p.x-target.x,v=p.y-target.y,d=Math.hypot(u,v*1.6);
      return d<58||u*dx+v*dy*2.56<=0||
        (action==='approach'?d>=gap||d>112:d<=gap||d>distance+32)||exclude?.(p);
    });
  }
  // Route ownership changes only on a new beat or handoff. Discard the
  // remaining waypoints without snapping the character to a previous slot.
  function direct(actor,spec,story,target,exclude){
    const controlled=!!(spec.controlled||(story&&spec.cue));
    const cue=story&&controlled&&target&&!spec.resting ? spec.cue : null;
    if(controlled!==!!actor.controlled || (controlled&&actor.cue!==cue)){
      actor.controlled=controlled;
      actor.cue=cue;
      actor.path=[];
      actor.goal=null;
      actor.plan=0;
      actor.wait=3;
      if(cue){
        actor.goal=stageGoal(actor,target,spec.action,exclude);
        actor.path=route(actor.cell,actor.goal);
        if(actor.path.length&&Math.hypot(actor.x-actor.cell.x,actor.y-actor.cell.y)>0.01){
          actor.path.push(actor.cell);
        }
      }
    }
    return controlled;
  }
  function stageSlot(mark,anchor,exclude){
    if(!anchor)return;
    const valid=Array.isArray(mark)&&mark.length===2&&mark.every(v=>Number.isFinite(v)&&v>=0&&v<=1);
    if(valid){
      const x=mark[0]*1024,y=mark[1]*512;
      const cell=nearest(x,y,exclude);
      if(cell&&Math.hypot(cell.x-x,cell.y-y)<96)return cell;
    }
    return nearest(anchor[0]*1024,anchor[1]*512,exclude);
  }
  function order(a,[key,u,v,track],px,py,occupied){
    const x=track?px:u*1024,y=track?py:v*512;
    if(a.orderKey===key&&(!track||Math.hypot((x-a.tx)/1024,(y-a.ty)/512)<.012))return;
    a.orderKey=key;a.tx=x;a.ty=y;a.receipt=null;
    a.controlled=false;a.cue=null;
    const outside=p=>track?Math.hypot((p.x-x)/1024,(p.y-y)/512)>.071:
        Math.abs(p.x-x)>60||Math.abs(p.y-y)>30;
    const goal=nearest(x,y,p=>outside(p)||occupied(p)) ??
      nearest(x,y,p=>outside(p)||Math.hypot(p.x-px,(p.y-py)*1.6)<28);
    const next=a.path.at(-1)||a.cell;
    a.goal=goal;
    a.path=route(next,goal);
    if(goal&&(next!==a.cell||Math.hypot(a.x-a.cell.x,a.y-a.cell.y)>.01))a.path.push(next);
  }
  return {nearest,route,stageGoal,stageSlot,direct,order};
};
