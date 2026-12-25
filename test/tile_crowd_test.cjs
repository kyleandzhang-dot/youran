const {test}=require('node:test'),assert=require('node:assert/strict'),vm=require('node:vm'),fs=require('node:fs');
const read=name=>fs.readFileSync(require.resolve('../assets/tile/'+name),'utf8');
const three=read('three.min.js');
const ctx={window:{},console:{warn(){}},document:{createElement:()=>({style:{},append(){},remove(){}})}};
vm.runInNewContext(three,ctx);
vm.runInNewContext(read('crowd.js'),ctx);
const C=ctx.window.YoranCrowd,T=ctx.THREE;
T.TextureLoader.prototype.load=function(url){
  assert.equal(url,'pedestrians.webp');
  return new T.Texture();
};
const world={width:96,depth:52,doors:[],free:()=>true,height:()=>0};
test('peak, night markets, bad weather and empty private scenes',()=>{
  assert.equal(C.population({count:20},690,'clear'),20);
  assert.equal(C.population({count:20},180,'clear'),1);
  assert.equal(C.population({count:20,hours:'night'},1250,'clear'),20);
  assert.equal(C.population({count:20},690,'heavyRain'),5);
  assert.equal(C.population({count:0},690,'clear'),0);
});
test('navigation does not cross a wall',()=>{
  const {nodes}=C.streets({...world,free:x=>Math.abs(x)>.7});
  assert.equal(C.route(nodes[0],nodes.at(-1)).length,0);
});
test('real Three.js crowd batches, changes population and cleans up',()=>{
  const scene=new T.Scene(),camera=new T.OrthographicCamera(-60,60,40,-40,.1,500);
  camera.position.set(0,65,72);camera.lookAt(0,0,0);camera.updateMatrixWorld();
  const c=C.create(T,scene,{appendChild(){}},world);
  const spec={count:20,minute:700,types:[{weight:1,color:'#876048',look:'pack',motion:'pass',lines:['走吧。']}]};
  const advance=()=>{for(let i=0;i<140;i++)c.tick(.05,spec,{x:0,z:0},camera)};
  advance();assert.ok(c.count>=17&&c.count<=20);
  for(const mesh of scene.children[0].children.slice(0,1)){
    assert.ok(mesh.castShadow&&mesh.customDepthMaterial);
    assert.equal(mesh.receiveShadow,false);
    for(const key of ['basic','depth']){
      const shader={...T.ShaderLib[key]};
      (key==='depth'?mesh.customDepthMaterial:mesh.material).onBeforeCompile(shader);
      assert.match(shader.vertexShader,/visibility=crowdFade/);
      assert.match(shader.vertexShader,/vMapUv=.*pose/);
      assert.match(shader.fragmentShader,/visibility<=fract/);
    }
  }
  assert.equal(scene.children[0].children.length,2);
  for(const mesh of scene.children[0].children){
    assert.ok(mesh.count>0&&mesh.count<=mesh.instanceMatrix.count);
    assert.ok(mesh.instanceMatrix.array.every(Number.isFinite));
  }
  spec.minute=125;advance();if(!c.count)c.tick(.05,spec,{x:0,z:0},camera);assert.equal(c.count,1);
  c.dispose();assert.equal(scene.children.length,0);
});
test('walkers and story actors dim together in shade and at night, with local shop warmth',()=>{
  const bridge=read('bridge.js');
  const source=bridge.slice(bridge.indexOf('  function portraitTone('),bridge.indexOf('  function updateNpcShadow('));
  const env={visualNight:0,skyMode:0,plate:{visible:true},shopLamps:[],sources:[],yaw:0,portraitHeight:40,
    clamp:x=>Math.max(0,Math.min(1,x)),smooth:x=>x*x*(3-2*x)};
  vm.runInNewContext(source,env);
  const scene=new T.Scene(),camera=new T.OrthographicCamera(-60,60,40,-40,.1,500);
  const crowd=C.create(T,scene,{appendChild(){}},{...world,portraitTone:env.portraitTone});
  const body=scene.children[0].children[0];
  assert.ok(body.material.isMeshBasicMaterial&&!body.material.toneMapped&&!body.material.fog);
  const shader={...T.ShaderLib.basic,uniforms:{}};
  body.material.onBeforeCompile(shader);
  assert.match(shader.fragmentShader,/sRGBTransferOETF/);
  for(const target of [null,{depthTexture:{}}]){
    body.onBeforeRender({getRenderTarget:()=>target});
    assert.equal(shader.uniforms.portraitPass.value,!!target);
  }
  const spec={count:1,minute:720,types:[{weight:1,motion:'pass',lines:[]}]};
  function sample(){
    crowd.tick(.05,spec,{x:0,z:0,avoid:false},camera);
    const m=body.instanceMatrix.array;
    const expected=env.portraitTone(m[12],m[14]);
    const actual=body.geometry.attributes.portraitTone.array;
    const flip=body.geometry.attributes.pose.getZ(0);
    for(const [i,v] of [expected.r,expected.g,expected.b,expected.rim*flip].entries())
      assert.ok(Math.abs(actual[i]-v)<.0001);
    return expected;
  }
  const day=sample();
  assert.ok(day.r>day.b&&day.g<.9);
  const actor=C.portrait(T,{width:576,height:1254});
  assert.ok(actor.material.depthTest&&actor.material.depthWrite&&!actor.material.transparent);
  assert.equal(actor.material.alphaTest,body.material.alphaTest);
  actor.userData.grade(day,-1,1);
  assert.equal(actor.geometry.attributes.portraitTone.getY(0),Math.fround(day.g));
  assert.equal(actor.geometry.attributes.crowdFade.getX(0),1);
  for(const mat of [actor.material,actor.customDepthMaterial]){
    const shader={...T.ShaderLib[mat===actor.material?'basic':'depth']};
    mat.onBeforeCompile(shader);
    assert.doesNotMatch(shader.vertexShader,/attribute vec3 pose/);
    assert.match(shader.fragmentShader,/visibility<=fract/);
  }
  assert.equal(body.material.alphaTest,body.customDepthMaterial.alphaTest);
  assert.ok(body.material.alphaTest>.5);
  env.visualNight=.5;
  const sunset=sample();
  assert.ok(sunset.r<day.r&&sunset.r>sunset.b&&sunset.b<day.b);
  env.visualNight=1;
  const night=sample();
  assert.ok(night.r<.55&&night.r<night.g&&night.g<night.b);
  const m=body.instanceMatrix.array;
  env.shopLamps.push({visible:true,position:{x:m[12]+12,z:m[14]-17}});
  const lit=sample();
  assert.ok(lit.r>lit.b&&lit.rim>0);
  env.yaw=Math.PI;
  assert.ok(sample().rim<0);
  env.shopLamps.length=0;
  env.visualNight=0;env.plate.visible=false;
  env.sources.push({x:m[12],z:m[14],w:1});
  const shade=sample();
  assert.ok(shade.r<day.r&&shade.g<day.g&&shade.b>shade.r);
  env.plate.visible=true;
  assert.equal(sample().r,day.r);
  crowd.dispose();
});
test('20 walkers keep clearance and make sustained progress around player and NPCs',()=>{
  vm.runInNewContext('let seed=19;Math.random=()=> (seed=seed*16807%2147483647)/2147483647',ctx);
  const scene=new T.Scene(),camera=new T.OrthographicCamera(-60,60,40,-40,.1,500);
  camera.position.set(0,65,72);camera.lookAt(0,0,0);camera.updateMatrixWorld();
  let bubble;
  const c=C.create(T,scene,{appendChild(el){bubble=el}},{...world,depth:33,free:(x,z)=>Math.abs(x)>2||z<7});
  const spec={count:20,minute:700,types:[{weight:1,color:'#876048',motion:'pass',lines:['走吧。']}]};
  const actors=[{x:0,z:-5},{x:14,z:5}];
  let prev=new Map(),progress=new Map(),talked=false,exits=0,arrivals=0,peak=0;
  for(let frame=0;frame<800;frame++){
    c.tick(.05,spec,actors[0],camera,actors.slice(1));
    if(bubble.style.display==='block')talked=true;
    if(frame<85)continue;
    const pos=[],m=scene.children[0].children[1].instanceMatrix.array;
    const sizes=scene.children[0].children[0].instanceMatrix.array;
    peak=Math.max(c.count,peak);
    assert.ok(c.count<=20&&c.count>=14);
    const current=new Map();
    for(let i=0;i<c.count;i++){
      // Each walker keeps its height through turns and store visits.
      const id=sizes[i*16+5];
      const x=m[i*16+12],z=m[i*16+14];
      assert.ok(Math.abs(x)>2||z<7);
      for(const q of actors)assert.ok(Math.hypot(q.x-x,q.z-z)>4.17);
      for(const q of pos)assert.ok(Math.hypot(q.x-x,q.z-z)>2.97);
      if(prev.has(id))progress.set(id,(progress.get(id)||0)+Math.abs(x-prev.get(id)));
      else if(prev.size){assert.ok(Math.abs(x)>42);arrivals++}
      current.set(id,x);
      pos.push({x,z});
    }
    for(const [id,x] of prev)if(!current.has(id)){assert.ok(Math.abs(x)>42);exits++}
    prev=current;
  }
  assert.ok(talked);
  assert.equal(peak,20);
  assert.ok(exits>=16&&arrivals>=16);
  assert.ok([...progress.values()].filter(d=>d>55).length>=16);
  c.dispose();
});

test('customers fade at the threshold, return from the same shop and keep their size',()=>{
  const scene=new T.Scene(),camera=new T.OrthographicCamera(-60,60,40,-40,.1,500);
  const c=C.create(T,scene,{appendChild(){}},{...world,depth:44,doors:[{x:0,z:-19,name:'超市'}]});
  const spec={count:12,minute:700,types:[{weight:1,color:'#867555',role:'主妇',motion:'browse',lines:[]}]};
  const [trim,shade]=scene.children[0].children;
  const entered=new Map();
  let returned=false;
  for(let frame=0;frame<1300&&!returned;frame++){
    c.tick(.05,spec,{x:0,z:0,avoid:false},camera);
    for(let i=0;i<c.count;i++){
      const m=shade.instanceMatrix.array,x=m[16*i+12],z=m[16*i+14];
      if(Math.abs(x)>.1||z>-18.5)continue;
      const id=trim.instanceMatrix.array[16*i+5];
      assert.ok(shade.geometry.attributes.crowdFade.getX(i)<.2);
      assert.ok(Math.hypot(m[i*16],m[i*16+2])>1.3);
      if(!entered.has(id))entered.set(id,frame);
      if(frame-entered.get(id)>140)returned=true;
    }
  }
  assert.ok(returned);
  c.dispose();
});
test('mobile budgets tolerate idle pacing, reduce sustained load and recover slowly',()=>{
  const sample=C.performanceBudget(true,true);
  const run=(frames,ms,moving=true)=>{
    let result;
    while(frames--)result=sample(ms,moving);
    return result;
  };
  assert.equal(run(300,34,false).limit,15);
  assert.equal(run(1,200).limit,15);
  assert.equal(run(1,600).limit,15);
  const low=run(10,55);
  assert.equal(low.limit,8);
  assert.equal(low.cast,false);
  assert.equal(run(15,55).limit,8);
  assert.equal(run(30,55).limit,4);
  assert.equal(run(150,16).limit,4);
  assert.equal(run(300,16).limit,8);
  assert.equal(run(400,33,false).limit,15);
  assert.equal(run(700,16).limit,20);
  const eco=C.performanceBudget(true,false);
  for(let i=0;i<500;i++)assert.equal(eco(16,true).limit,8);
});
test('budget keeps nearby pedestrians, fades excess pedestrians and restores shadows',()=>{
  const scene=new T.Scene(),camera=new T.OrthographicCamera(-70,70,55,-55,.1,500);
  camera.position.set(0,65,72);camera.lookAt(0,0,0);camera.updateMatrixWorld();
  const c=C.create(T,scene,{appendChild(){}},world);
  const spec={count:15,minute:700,types:[{weight:1,color:'#876048',motion:'pass',lines:[]}]};
  const high=C.performanceBudget(true,true)(16,true),low=C.performanceBudget(true,false)(16,true);
  const [body,shade]=scene.children[0].children;
  const frame=(budget,dt=.05)=>c.tick(dt,spec,{x:0,z:0},camera,[],budget);
  for(let i=0;i<62;i++)frame(high);
  const full=body.count;
  frame(low,.01);
  assert.ok(body.count<=full && body.count===shade.count);
  assert.ok(!body.castShadow);
  const m=shade.instanceMatrix.array;
  const alpha=shade.geometry.attributes.crowdFade;
  const ranked=Array.from({length:shade.count},(_,i)=>({dist:Math.hypot(m[i*16+12],m[i*16+14]),opacity:alpha.getX(i)})).sort((a,b)=>a.dist-b.dist);
  assert.equal(ranked[0].opacity,1);
  assert.ok(ranked.at(-1).opacity<1);
  for(let i=0;i<12;i++)frame(low);
  assert.ok(c.count<=8);
  frame(high);
  assert.ok(body.castShadow);
  camera.position.x=300;camera.updateMatrixWorld();
  frame(high);
  assert.equal(body.count,0);
  assert.ok(c.count>0);
  c.dispose();
});
test('greeter uses a crowd slot, speaks near the player, and leaves at closing',()=>{
  const scene=new T.Scene(),camera=new T.OrthographicCamera(-60,60,40,-40,.1,500);
  camera.position.set(0,65,72);camera.lookAt(0,0,0);camera.updateMatrixWorld();
  const door={x:0,z:-16,name:'饭馆',call:'进来坐坐吧！'};
  let bubble;
  let portraits=[],loaded=false;
  const c=C.create(T,scene,{appendChild(el){bubble=el}},{...world,doors:[door],portraitHeight:11,
    syncStaff(list){portraits=list},staffReady:id=>id==='14'&&loaded});
  const spec={count:0,types:[],minute:720};
  function run(n){for(let i=0;i<n;i++)c.tick(.05,spec,{x:0,z:0},camera)}
  run(40);
  assert.equal(c.count,0); // No anonymous replacement for an unstaffed door.
  door.staff={id:'14',url:'clerk.png'};
  run(40);
  assert.equal(c.count,1);
  assert.equal(portraits.length,1);
  assert.equal(portraits[0].url,'clerk.png');
  assert.equal(portraits[0].id,'14');
  assert.equal(bubble.style.display,'none');
  for(const mesh of scene.children[0].children)assert.equal(mesh.count,0);
  loaded=true;run(15);
  assert.equal(bubble.style.display,'block');
  spec.quiet=true;run(1);assert.equal(bubble.style.display,'none');
  spec.quiet=false;door.closed=true;run(12);
  assert.equal(c.count,0);
  assert.equal(portraits.length,0);
  door.closed=false;door.call='';run(12);
  assert.equal(c.count,0);
  door.call='欢迎光临';run(12);
  assert.equal(c.count,1);
  spec.count=10;spec.types=[{weight:1,motion:'pass',color:'#654321',lines:[]}];
  run(120);
  assert.equal(portraits.length,1);
  assert.equal(scene.children[0].children[1].count,c.count-1);
  c.dispose();
  assert.equal(portraits.length,0);
});
test('shoppers never walk into a closed shop',()=>{
  const scene=new T.Scene(),camera=new T.OrthographicCamera(-60,60,40,-40,.1,500);
  const c=C.create(T,scene,{appendChild(){}},{...world,depth:44,doors:[{x:0,z:-19,name:'超市',closed:true}]});
  const spec={count:12,minute:700,quiet:true,types:[{weight:1,color:'#867555',role:'主妇',motion:'browse',lines:[]}]};
  const shade=scene.children[0].children[1];
  for(let frame=0;frame<450;frame++){
    c.tick(.05,spec,{x:0,z:0,avoid:false},camera);
    const m=shade.instanceMatrix.array;
    for(let i=0;i<c.count;i++)assert.ok(Math.abs(m[i*16+12])>.1||m[i*16+14]>-18);
  }
  c.dispose();
});

test('pausing preserves pedestrians and discards elapsed time before resume',()=>{
  const source=read('bridge.js');
  const step=source.slice(source.indexOf('  function pedestrians('),source.indexOf('  function tick(t){'));
  const spec={key:'street',paused:true,count:1,types:['visitor']};
  const frames=[];
  const scene={
    current:{17:spec},buildingsReady:true,window:{YoranCrowd:C},crowdKey:spec.key,
    crowd:{count:1,tick:dt=>frames.push(dt)},crowdElapsed:.02,crowdCasting:false,
    crowdBudget:()=>({interval:.03,cast:false}),px:0,pz:0,cam:{},npcSprites:new Map(),performance,
  };
  vm.runInNewContext(step,scene);
  for(let i=0;i<100;i++)scene.pedestrians(.04,40,false);
  assert.deepEqual(frames,[]);
  spec.paused=false;
  scene.pedestrians(.04,40,false);
  assert.deepEqual(frames,[.04]);
});

test('walkers share a cutout atlas and keep the same skin when the camera reverses',()=>{
  const scene=new T.Scene(),cam=new T.OrthographicCamera(-80,80,60,-60,.1,500);
  const view=z=>{cam.position.set(0,60,z);cam.lookAt(0,0,0);cam.updateMatrixWorld()};
  view(72);
  const crowd=C.create(T,scene,{appendChild(){}},world);
  const spec={count:12,minute:700,types:[{weight:1,motion:'pass',lines:[]}]};
  const step=dt=>crowd.tick(dt,spec,{x:0,z:0},cam);
  for(let i=0;i<70;i++)step(.05);
  const [mesh]=scene.children[0].children;
  const pose=mesh.geometry.attributes.pose;
  assert.equal(mesh.material.map,mesh.customDepthMaterial.map);
  assert.ok(mesh.material.alphaTest>0);
  assert.ok(mesh.count>0);
  const rows=Array.from({length:mesh.count},(_,i)=>pose.getY(i));
  const flips=Array.from({length:mesh.count},(_,i)=>pose.getZ(i));
  assert.ok(rows.every(r=>r>=0&&r<6));
  assert.ok(rows.some((_,i)=>pose.getX(i)>0));
  view(-72);
  step(.00001);
  assert.ok(rows.every((r,i)=>r===pose.getY(i)));
  assert.ok(flips.some((f,i)=>f===-pose.getZ(i)));
  crowd.dispose();
});

test('walk cycles keep pace with travel at both street scales and match portrait proportions',t=>{
  const math=vm.runInContext('Math',ctx),random=math.random;
  t.after(()=>{math.random=random});
  math.random=()=>.45;
  for(const actorScale of [1,3.1]){
    const scene=new T.Scene(),cam=new T.OrthographicCamera(-120,120,80,-80,.1,500);
    cam.position.set(0,50,86.6);cam.lookAt(0,0,0);cam.updateMatrixWorld();
    const portraitHeight=12.9*actorScale;
    const crowd=C.create(T,scene,{appendChild(){}},{...world,width:240,actorScale,portraitHeight});
    const spec={count:1,minute:700,types:[{weight:1,motion:'pass',lines:[]}]};
    const [body]=scene.children[0].children;
    const pose=body.geometry.attributes.pose;
    let previous,frames=0,travel=0;
    for(let i=0;i<=90;i++){
      crowd.tick(1/60,spec,{x:0,z:0,avoid:false},cam);
      if(i<30)continue;
      const m=body.instanceMatrix.array;
      const height=m[5]*188/208;
      assert.ok(height>portraitHeight*.91&&height<portraitHeight*1.03);
      assert.ok(Math.abs(m[0]/m[5]-cam.matrixWorld.elements[5])<.001);
      assert.ok(Math.abs(m[13]-m[5]*(.5-6/208)-.06)<.001);
      const frame=pose.getX(0);
      assert.ok(frame>=1&&frame<=15);
      if(previous){
        frames+=(frame-previous.frame+15)%15;
        travel+=Math.hypot(m[12]-previous.x,m[14]-previous.z);
      }
      previous={x:m[12],z:m[14],frame};
    }
    assert.ok(frames>=15&&frames<=23);
    assert.ok(Math.abs(frames*6/208*body.instanceMatrix.array[0]-travel)<.5*actorScale);
    crowd.dispose();
  }
});

test('rain reflections reuse actor geometry, follow batch count and hide when dry',()=>{
  for(const actor of [C.portrait(T,{width:576,height:1254}),
    new T.InstancedMesh(new T.PlaneGeometry(),new T.MeshBasicMaterial(),20)]){
    const reflection=C.reflect(T,actor,.03);
    const mirror=actor.children[0];
    assert.equal(mirror.geometry,actor.geometry);
    assert.equal(mirror.material.depthWrite,false);
    if(actor.isInstancedMesh){
      assert.equal(mirror.instanceMatrix,actor.instanceMatrix);
      actor.count=7;
    }
    reflection.update(.85);
    assert.equal(mirror.visible,true);
    if(actor.isInstancedMesh)assert.equal(mirror.count,7);
    reflection.update(0);
    assert.equal(mirror.visible,false);
    reflection.dispose();
    assert.equal(actor.children.length,0);
  }
});

test('street capacity limits the baseline before applying weather and keeps quiet streets quiet',()=>{
  assert.equal(C.population({count:20},720,'clear','day',11),11);
  assert.equal(C.population({count:20},720,'heavyRain','day',11),3);
  assert.equal(C.population({count:4},720,'clear','day',11),4);
  assert.equal(C.population({count:0},720,'clear','day',11),0);
});

test('standing portraits breathe independently, settle on motion and respect pause',()=>{
  const player={},npc={};
  const sample=(actor,id)=>Array.from({length:180},()=>C.breathScale(actor,id,1/30,false));
  const heights=sample(player,'player');
  assert.notDeepEqual(heights,sample(npc,'npc'));
  assert.ok(Math.min(...heights)>=1&&Math.max(...heights)<=1.028);
  assert.ok(Math.max(...heights)-Math.min(...heights)>.027);
  assert.equal(C.breathScale(player,'player',1,false,{paused:true}),heights.at(-1));
  for(let i=0;i<30;i++)C.breathScale(player,'player',1/30,true);
  assert.ok(player.breathScale<1.00001);
  assert.equal(C.breathScale(npc,'npc',1/30,false,{reduceMotion:true}),1);
});

test('resting poses breathe gently and sleeping has a longer cycle',()=>{
  const sample=pose=>{
    const actor={};
    return Array.from({length:240},()=>C.breathScale(actor,'player',1/30,false,{},pose));
  };
  const peaks=xs=>xs.filter((v,i)=>v>xs[i-1]&&v>xs[i+1]).length;
  const sleep=sample('sleep'),crouch=sample('crouch');
  assert.ok(peaks(sleep)>0&&peaks(sleep)<peaks(crouch));
  assert.ok(Math.max(...sleep)<=1.022&&Math.max(...crouch)>1.03);
  assert.equal(C.breathScale({},'player',1,false,{reduceMotion:true},'sleep'),1);
});

test('portrait ground light follows the painted surface smoothly and clamps edges',()=>{
  const image={width:2,height:1,data:[38,38,38,255,210,180,130,255]};
  const dark=C.groundTint(image,-1,0),warm=C.groundTint(image,1,2);
  const middle=C.groundTint(image,.5,.5);
  assert.ok(dark[0]<middle[0] && middle[0]<warm[0]);
  assert.ok(warm[0]>warm[1] && warm[1]>warm[2]);
  assert.ok(Math.abs(dark[0]-dark[2])<1e-6);
  assert.ok(Math.abs(C.groundTint(image,.5001,.5)[0]-middle[0])<.001);
});
