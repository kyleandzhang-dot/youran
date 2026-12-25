const {test}=require('node:test'),assert=require('node:assert/strict'),vm=require('node:vm'),fs=require('node:fs');
const read=name=>fs.readFileSync(require.resolve('../assets/tile/'+name),'utf8');
const ctx={window:{},console:{warn(){}},atob};
vm.runInNewContext(read('three.min.js'),ctx);
vm.runInNewContext(read('landscape.js'),ctx);
const T=ctx.THREE, {create}=ctx.window.YoranLandscape;
const street={painted_ground:true,width:1536,walk_band_px:[532,600],segments:[],
  motion:{kind:'shore-v1',width:1536,height:724,cols:129,rows:65,foliage_base:483,
    shoreline:631,depth:Buffer.alloc(129*65,100).toString('base64')}};
function plate(){
  return new T.Mesh(new T.PlaneGeometry(384,362),new T.MeshStandardMaterial({
    map:new T.Texture({width:1536,height:724})}));
}
test('non-landscapes, stale or malformed samples leave the plane intact',()=>{
  const p=plate(),original=p.geometry;
  for(const s of [null,{...street,segments:[{}]}, {...street,painted_ground:false},
    ...[{depth:'bad'},{cols:128},{height:768}].map(m=>({...street,motion:{...street.motion,...m}}))]){
    assert.equal(create(T,p,s),undefined);
    assert.equal(p.geometry,original);
  }
});
test('static camera preserves the original artwork and weather without automatic surf',()=>{
  const p=plate();
  p.material.onBeforeCompile=s=>s.uniforms.streetRain={value:1};
  const fx=create(T,p,street);
  const shader={...T.ShaderLib.standard,uniforms:{}};
  p.material.onBeforeCompile(shader);
  assert.equal(shader.uniforms.streetRain.value,1);
  assert.equal(shader.fragmentShader,T.ShaderLib.standard.fragmentShader);
  assert.equal(shader.vertexShader,T.ShaderLib.standard.vertexShader);
  fx.update(.05,{reduceMotion:true});
});

test('full depth beach binds a single foreground field without replacing portrait shading',()=>{
  const p=plate();
  p.material.map.image.height=768;
  const motion={...street.motion,height:768,foreground:Buffer.alloc(384*192,140).toString('base64')};
  const layer=create(T,p,{...street,motion}).foreground;
  const material=new T.MeshBasicMaterial();
  material.onBeforeCompile=s=>s.uniforms.tone={value:1};
  layer.attach(material);
  const version=material.version;
  layer.attach(material);
  assert.equal(material.version,version);
  const shader={...T.ShaderLib.basic,uniforms:{}};
  material.onBeforeCompile(shader);
  assert.equal(shader.uniforms.tone.value,1);
  assert.equal(shader.uniforms.foregroundMap.value.image.data[0],140);
  assert.match(shader.fragmentShader,/baseRow>beachPosition.z/);
  layer.enabled.value=false;
  assert.equal(shader.uniforms.useForeground.value,false);
});

test('vertical steps and tiny direction corrections never flip a moving portrait',()=>{
  const src=read('bridge.js');
  const context={};
  vm.runInNewContext(src.slice(src.indexOf('  function portraitFlip('),src.indexOf('  function drawNpcs(')),context);
  const actor={spec:{facing:'W'}};
  for(let i=0;i<20;i++){
    actor.spec.facing=i%2?'N':'W';
    assert.equal(context.portraitFlip(actor,.01,.3),-1);
  }
  assert.equal(context.portraitFlip(actor,.03,0),-1);
  assert.equal(context.portraitFlip(actor,.22,0),1);
});

test('walking keeps geometry and camera steady while only labeled water moves',()=>{
  const p=plate(),fx=create(T,p,street);
  const {position,uv}=p.geometry.attributes;
  const before=position.array.slice(),base=uv.array.slice();
  const env={regionKey:'a',regions:[{motion:'water',box:[0,750,1000,1000]}]};
  for(let i=0;i<10;i++)fx.update(.04,env);
  assert.deepEqual(position.array,before);
  assert.deepEqual(uv.array.slice(0,2*129*48),base.slice(0,2*129*48));
  assert.notDeepEqual(uv.array,base);
  const paused=uv.array.slice();
  fx.update(.04,{...env,paused:true});
  assert.deepEqual(uv.array,paused);
  fx.update(.04,{...env,reduceMotion:true});
  assert.deepEqual(uv.array,base);
  assert.ok(!read('bridge.js').includes('orbitLandscape'));
});

test('local depth separates layers while leaving level ground and edges fixed, without waves',()=>{
  const p=plate(),samples=Buffer.alloc(129*65,96);
  samples[129*25+56]=0;
  const motion={kind:'terrain-v1',width:1536,height:724,cols:129,rows:65,depth:samples.toString('base64')};
  const fx=create(T,p,{...street,walk_band_px:null,motion});
  const {position}=p.geometry.attributes;
  assert.ok(position.getZ(129*27+56)<0);
  const centre=position.getZ(129*27+56),adjacent=position.getZ(129*27+55);
  assert.ok(centre<adjacent && adjacent<0);
  assert.equal(position.getZ(129*27+54),0);
  const shader={...T.ShaderLib.standard,uniforms:{}};
  p.material.onBeforeCompile(shader);
  assert.equal(shader.fragmentShader,T.ShaderLib.standard.fragmentShader);
  assert.ok(fx);
});

test('changing plates clears leaf and fabric animation',()=>{
  const p=plate(),fx=create(T,p,street);
  const uv=p.geometry.attributes.uv,base=uv.array.slice();
  fx.update(.04,{regionKey:'b',regions:[{motion:'leaf',box:[0,10,250,400]},{motion:'fabric',box:[500,300,750,550]}]});
  assert.notDeepEqual(uv.array,base);
  fx.update(.04,{});
  assert.deepEqual(uv.array,base);
});

test('depth mesh preserves front projection for both near and distant features',()=>{
  const samples=Buffer.alloc(129*65,128);
  for(let y=9;y<20;y++)for(let x=24;x<80;x++)samples[y*129+x]=x<52?0:255;
  const p=plate();
  create(T,p,{...street,motion:{...street.motion,depth:samples.toString('base64')}});
  const pos=p.geometry.attributes.position;
  const far=14*129+37,near=14*129+65;
  assert.ok(pos.getZ(near)-pos.getZ(far)>50);
  const screen=i=>pos.getY(i)*.5+pos.getZ(i)*Math.sqrt(3)/2;
  assert.ok(Math.abs(screen(far)-screen(near))<.0001);
});

test('lower camera raises the backdrop but keeps the walking surface level',()=>{
  const p=plate(),pitch=27*Math.PI/180;
  const spans=Array.from({length:768},(_,i)=>i<384?[]:[0,1536]);
  p.material.map.image.height=768;
  create(T,p,{...street,motion:{...street.motion,height:768},walk_mask:{spans}},pitch);
  const pos=p.geometry.attributes.position;
  assert.ok(pos.getZ(8*129+64)>15);
  for(let row=32;row<65;row++)assert.equal(pos.getZ(row*129+64),0);
});

test('contact texture uses the same foot depth for all walker limbs and scales by row',()=>{
  const p=plate();
  p.material.map.image.height=768;
  const motion={...street.motion,height:768,kind:'terrain-v1',plane:[.0016,-.26],
    foreground:Buffer.alloc(768*384,98).toString('base64')};
  const order=p.renderOrder, depthWrite=p.material.depthWrite;
  const fx=create(T,p,{...street,motion});
  assert.equal(p.material.depthWrite,depthWrite);
  assert.equal(p.renderOrder,order);
  assert.ok(fx.scaleAt(-20)<fx.scaleAt(50));
  assert.ok(fx.scaleAt(50)<fx.scaleAt(150));
  for(const walker of [true,true,false]){
    const mat=new T.MeshStandardMaterial();
    fx.foreground.attach(mat,walker);
    const shader={...T.ShaderLib.standard,uniforms:{}};
    mat.onBeforeCompile(shader);
    assert.equal(shader.uniforms.foregroundMap.value.image.width,768);
    assert.equal(shader.uniforms.walkerRow,fx.foreground.walkerRow);
    assert.equal(shader.vertexShader.includes('2.*modelMatrix[3].z'),!walker);
    assert.match(shader.fragmentShader,/1020\./);
  }
});

test('only story NPCs reveal PNG edges inside the calibrated occlusion field',()=>{
  const p=plate();
  p.material.map.image.height=768;
  const motion={...street.motion,height:768,foreground:Buffer.alloc(384*192,140).toString('base64')};
  const layer=create(T,p,{...street,motion}).foreground;
  for(const isNpc of [false,true]){
    const mat=new T.MeshBasicMaterial();
    layer.attach(mat,false,isNpc);
    const shader={...T.ShaderLib.basic,uniforms:{}};
    mat.onBeforeCompile(shader);
    assert.equal(shader.fragmentShader.includes('hiddenPortrait(vMapUv,rimPixel)'),isNpc);
    assert.match(shader.fragmentShader,/baseRow>beachPosition.z/);
  }
});

test('depth rim shares live geometry, cannot block picking or write depth',()=>{
  const plane=new T.Mesh(new T.PlaneGeometry(),new T.MeshBasicMaterial({map:new T.Texture(),alphaTest:.5}));
  const rim=ctx.window.YoranLandscape.depthOutline(T,plane);
  assert.equal(rim.parent,plane);
  assert.equal(rim.geometry,plane.geometry);
  assert.equal(rim.material.map,plane.material.map);
  assert.equal(rim.material.depthFunc,T.GreaterDepth);
  assert.equal(rim.material.depthWrite,false);
  const hits=[];
  rim.raycast(null,hits);
  assert.deepEqual(hits,[]);
});

test('the last portrait pass uses the sleeping sprite transform and ignores scene depth',()=>{
  const p=plate();
  p.material.map.image.height=768;
  const motion={...street.motion,height:768,foreground:Buffer.alloc(384*192,180).toString('base64')};
  const field=create(T,p,{...street,motion}).foreground;
  const plane=new T.Mesh(new T.PlaneGeometry(),new T.MeshBasicMaterial({map:new T.Texture(),alphaTest:.56}));
  plane.position.set(-.375,3,20.25);
  plane.scale.set(-11,2,1);
  const layer=ctx.window.YoranLandscape.portraitOverlay(T);
  const rim=layer.add(plane,field);
  let calls=0;
  const renderer={autoClear:true,render(scene){
    calls++;
    assert.equal(this.autoClear,false);
    const edge=scene.children[0];
    assert.ok(edge.matrix.equals(plane.matrixWorld));
    assert.equal(edge.material.depthTest,false);
    assert.equal(edge.material.depthWrite,false);
    const shader={...T.ShaderLib.basic,uniforms:{}};
    edge.material.onBeforeCompile(shader);
    assert.match(shader.fragmentShader,/if\(!covered\)discard/);
  }};
  rim.sync(1);
  layer.draw(renderer,{});
  assert.equal(renderer.autoClear,true);
  field.enabled.value=false;
  rim.sync(1);
  layer.draw(renderer,{});
  rim.dispose();
  layer.draw(renderer,{});
  assert.equal(calls,1);
});

test('painted terrain leaves the upper scenery and walk surface coplanar',()=>{
  const p=plate();
  p.material.map.image.height=768;
  const layer=create(T,p,{...street,motion:{...street.motion,height:768,kind:'terrain-v1'}},Math.PI/6);
  assert.ok(layer);
  const pos=p.geometry.attributes.position;
  for(let i=0;i<129*65;i++)assert.equal(pos.getZ(i),0);
});
