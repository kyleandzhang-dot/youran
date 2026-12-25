const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
const bridge=fs.readFileSync(require.resolve('../assets/tile/bridge.js'),'utf8');
const code=bridge.slice(bridge.indexOf('  function buildingWorldLayout('),bridge.indexOf('  let layoutKey='));
function layout(rot){const c={X:128,Z:64,playWidth:()=>128*1.8,buildingCollider:()=>({front:.5})};vm.createContext(c);vm.runInContext(code,c);
return c.buildingWorldLayout({sceneObjectId:'shop',buildingSceneId:'scene',name:'shop',x:0,z:20,w:20,depth:50,rot});}
test('bottom-side rotation puts the footprint behind the door and reports entrance toward the street',()=>{
 const north=layout(2),south=layout(0);
 assert.equal(north.facing,'N');assert(north.entrance.y<north.footprint.y);
 assert(north.footprint.y+north.footprint.h<=.9);
 assert.equal(south.facing,'S');assert(south.entrance.y>south.footprint.y+south.footprint.h);
 assert(Math.abs(north.footprint.w-south.footprint.w)<1e-12);
});

test('entrance follows the screen-right side of a rotated shop and clears on departure',()=>{
  const layouts=[];
  const camera={turn:1};
  class Point {
    set(x,y,z){Object.assign(this,{x,y,z});return this}
    applyMatrix4(matrix){this.x+=matrix.dx;return this}
    project(cam){this.x*=cam.turn;return this}
  }
  const ctx={drop:()=>.08,T:{Vector3:Point},cam:camera,innerWidth:1000,innerHeight:500,
    assets:{shop:{W:100,H:100}},placed:[{id:'shop',rot:2}],
    models:{children:[{matrixWorld:{dx:.1},updateWorldMatrix(){}}]},
    send:({layout})=>layouts.push(layout)};
  vm.createContext(ctx);
  vm.runInContext(bridge.slice(bridge.indexOf('  let lastDoor='),bridge.indexOf('  function shopHighlight(')),ctx);
  ctx.publishEntrance('a',0);
  ctx.publishEntrance('a',0);
  assert.equal(layouts.length,1);
  assert.equal(layouts[0].doorAnchor[0],.8);
  assert.equal(layouts[0].doorAnchor[1],.36);
  camera.turn=-1;
  ctx.publishEntrance('a',0);
  assert.equal(layouts[1].doorAnchor[0],.7);
  ctx.publishEntrance('',-1);
  assert.equal(layouts[2].doorAnchor,null);
});

test('painted entrance uses the registered door instead of the hidden model',()=>{
  const ctx={paintedStreet:true,cam:{},innerWidth:1000,innerHeight:500,
    T:{Vector3:class {set(x,y,z){this.x=x;this.y=z;return this} project(){return this}}},
    assets:{shop:{}},placed:[{id:'shop',x:-.4,z:-.2}],models:{children:[{}]},
    send:({layout})=>ctx.result=layout};
  vm.createContext(ctx);
  vm.runInContext(bridge.slice(bridge.indexOf('  let lastDoor='),bridge.indexOf('  function shopHighlight(')),ctx);
  ctx.publishEntrance('shop',0);
  assert.deepEqual([...ctx.result.doorAnchor],[.3,.6]);
});

test('street framing leads travel smoothly, recenters when blocked and clamps to art',()=>{
  const ctx={innerWidth:900,innerHeight:450,dist:100,X:300,px:0,pz:0,current:[],
    plate:{visible:true,geometry:{parameters:{height:360}},position:{z:-102}},
    pitch:Math.PI/6,rolling:()=>false,terrainY:()=>0,orbitFocus:{set(){}},
    clamp:(x,a,b)=>Math.min(b,Math.max(a,x)),target:{set(x){this.x=x}}};
  vm.createContext(ctx);
  vm.runInContext(bridge.slice(bridge.indexOf('  let streetLead='),bridge.indexOf('  function camera()')),ctx);
  function step(frames,dx){
    for(let i=0;i<frames;i++)ctx.updateStreetLead(1/60,dx*.32,0);
    ctx.orbitTarget();
    return ctx.target.x;
  }
  const start=step(12,-1);
  assert.ok(start<3&&start>-3);
  assert.ok(step(108,-1)<-12);
  assert.ok(step(1,1)<-12);
  assert.ok(step(30,1)<0);
  assert.ok(step(120,1)>12);
  ctx.px=195;
  assert.equal(step(1,1),199);
  ctx.px=0;
  assert.equal(step(270,0),0);
});

test('precipitation travels opposite actual camera motion and settles at a stop',()=>{
  const offset={x:0,y:0,z:0};
  const ctx={innerWidth:900,innerHeight:450,dist:100,
    cam:{matrixWorld:{elements:[1,0,0,0,0,1,0,0,0,0,1]}},
    weatherFX:{particles:{visible:true},uniforms:{streetMotion:{value:offset}}},
    clamp:(x,a,b)=>Math.min(b,Math.max(a,x))};
  vm.runInNewContext(bridge.slice(bridge.indexOf('  function moveWeather('),bridge.indexOf('  function camera()')),ctx);
  ctx.moveWeather(2,1,0,.05);
  assert.equal(offset.x,-.01);
  assert.equal(offset.y,-.01);
  assert.ok(offset.z>0);
  for(let i=0;i<60;i++)ctx.moveWeather(0,0,0,1/60);
  assert.ok(Math.abs(offset.z)<.00001);
  assert.equal(offset.x,-.01);
  ctx.moveWeather(-2,-1,0,.05);
  assert.equal(offset.x,0);
  assert.equal(offset.y,0);
  assert.ok(offset.z<0);
});

test('steps use distance, alternate feet and skip stationary or teleported actors',()=>{
  const marks=[];
  const ctx={footFX:{land:(...args)=>marks.push(args)}};
  vm.runInNewContext(bridge.slice(bridge.indexOf('  function actorStep('),bridge.indexOf('  function drawNpcs(')),ctx);
  const actor={x:0,z:0};
  for(const dx of [0,100,1,1,1])ctx.actorStep(actor,dx,0,1);
  assert.equal(marks.length,0);
  for(let i=0;i<4;i++)ctx.actorStep(actor,1,0,1);
  assert.equal(marks.length,2);
  assert.ok(marks[0][1]*marks[1][1]<0);
});

test('the closest facade label appears before entry, clears on departure and never unlocks a closed shop',()=>{
  const ctx={window:{},placed:[{sceneBuilding:true,name:'木屋',x:0,z:0,buildingSceneId:'hut'}],
    continuousStreet:true,plate:{visible:true},models:{children:[]},shopOutlines:new Map(),
    buildingCollider:()=>({front:0,half:10,back:-20}),px:0,pz:19,
    publishEntrance:(door,i,name)=>ctx.result=[door,name]};
  vm.createContext(ctx);
  vm.runInContext(bridge.slice(bridge.indexOf('  function shopHighlight('),bridge.indexOf('  const npcSprites=')),ctx);
  ctx.shopHighlight();
  assert.deepEqual(ctx.result,['','木屋']);
  ctx.pz=10;ctx.shopHighlight();
  assert.deepEqual(ctx.result,['hut','木屋']);
  ctx.placed[0].closed=true;ctx.shopHighlight();
  assert.deepEqual(ctx.result,['','木屋']);
  ctx.px=60;ctx.shopHighlight();
  assert.deepEqual(ctx.result,['','']);
});
