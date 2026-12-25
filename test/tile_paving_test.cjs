// Run with node --test test/tile_paving_test.cjs. Exercise the bundled bridge
// with inert WebGL and DOM dependencies, including Tile's camera callbacks.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const noop = () => {};
test('arcade paving follows pitch across edit, camera changes and replacement', async () => {
  const ctx = {
    T:{Vector3:class {},Group:class {children=[]}},
    window:{focus:noop,Yoran:{postMessage(raw){assert.ok(!JSON.parse(raw).error, raw)}}},
    document:{body:{appendChild:noop,classList:{add:noop,toggle:noop}},createElement:()=>({style:{},appendChild:noop,setAttribute:noop})},
    performance, canvas:{addEventListener:noop}, addEventListener:noop, // Resolve startup frames without running the continuous gameplay loop.
    requestAnimationFrame(callback){if(callback.name!=='tick' && callback!==noop)queueMicrotask(callback)},
    $:()=>({}), quality:noop, photoFinish:noop, sun:{shadow:{mapSize:{x:1536}}},
    R:{shadowMap:{},getContext:()=>({isContextLost:()=>false})},
    S:{add:noop},placed:[],renderPlaced:noop,
    X:128,Z:32,sea:0,innerWidth:1100,innerHeight:650,terrainY:()=>0,blocked:()=>false,city:false,water:{visible:false},
    cam:{clearViewOffset:noop,updateProjectionMatrix:noop},target:{set:noop},
    ring:{},traveller:{},keys:new Set(),pavingRepeat:{value:1},clamp:x=>x,
    frame:noop,tab:noop,stopTour:noop,choose:noop,drawScene:noop,view:noop,
    onresize:noop,sculptMap:noop,sync:noop,lens:[72,24],film:true,displayGrades:noop,
    setTerrainMap(map){ctx.terrainMap=map},
    loadGround(src){ctx.setTerrainMap({img:{src}})},
    changeCamera(mode){ctx.cameraMode=mode;ctx.pitch=mode===1?.41:Math.PI/2;ctx.view()}
  };
  vm.runInNewContext(fs.readFileSync(require.resolve('../assets/tile/bridge.js'),'utf8'),ctx);
  const tile=ctx.window.tile;
  const repeat=()=>ctx.pavingRepeat.value;
  const args=[.5,.5,48/38,.41,'auto',100,false,true];
  await tile.start(args);
  assert.equal(ctx.window.tileSkyline,'nature');
  for(const [name,theme] of [['大学校园','campus'],['市中心','city'],['古寺','pagoda'],['山谷','nature']]){
    const scene=args.slice();
    scene[15]=name;
    tile.update(scene);
    assert.equal(ctx.window.tileSkyline,theme);
  }
  const valley=ctx.window.tileHorizonSeed;
  const moved=args.slice();
  moved[0]=.73;moved[15]='山谷';tile.update(moved);
  assert.equal(ctx.window.tileHorizonSeed,valley);
  const forest=moved.slice();forest[15]='松林';tile.update(forest);
  assert.notEqual(ctx.window.tileHorizonSeed,valley);
  // A fresh update must select the same landscape when returning.
  tile.update(moved);
  assert.equal(ctx.window.tileHorizonSeed,valley);
  const play=repeat();
  assert.equal(play,1/Math.sin(.41));
  tile.edit(true);
  assert.equal(repeat(),play);
  ctx.pitch=.58;ctx.view();
  assert.equal(repeat(),1/Math.sin(.58));
  ctx.changeCamera(0);assert.equal(repeat(),1);
  ctx.changeCamera(2);assert.equal(repeat(),1);
  ctx.changeCamera(1);assert.equal(repeat(),play);
  tile.edit(false);assert.equal(repeat(),play);
  tile.edit(true);ctx.loadGround('replacement');
  tile.edit(false);assert.equal(repeat(),1);
});

test('painted beach uses source pixels for actor limits and collision', () => {
  const source = fs.readFileSync('assets/tile/bridge.js','utf8');
  const page = fs.readFileSync('assets/tile/index.html','utf8');
  const ctx = {window:{paintedStreet:true},clamp:(v,l,h)=>Math.max(l,Math.min(h,v))};
  vm.runInNewContext(source.slice(source.indexOf('const streetPixelsPerUnit='),source.indexOf('let terrainHalfWidth;')),ctx);
  vm.runInNewContext(page.slice(page.indexOf('function blocked(x,z)'),page.indexOf(' if(wild?.landscape&&Wilderness.impassable',page.indexOf('function blocked(x,z)')))+'}',ctx);
  ctx.window.plateWalkRange = ctx.plateWalkBounds({walk_band_px:[532,600]},724);
  assert.equal(ctx.limitPlateZ(-99,-20,43),-17);
  assert.equal(ctx.limitPlateZ(99,-20,43),17);
  for(const z of [-17,0,17])assert.equal(ctx.blocked(0,z),false);
  for(const z of [-18,18])assert.equal(ctx.blocked(0,z),true);
  ctx.window.plateWalkRange=ctx.plateWalkBounds({},724);
  assert.equal(ctx.blocked(0,43),false);
  assert.equal(ctx.blocked(0,45),true);
});

test('depth mask uses the same beach pixels for walking, spawning and NPCs', () => {
  const src=fs.readFileSync('assets/tile/bridge.js','utf8');
  const page=fs.readFileSync('assets/tile/index.html','utf8');
  const ctx={window:{paintedStreet:true}};
  vm.runInNewContext(src.slice(src.indexOf('const streetPixelsPerUnit='),src.indexOf('let terrainHalfWidth;')),ctx);
  vm.runInNewContext(page.slice(page.indexOf('function blocked(x,z)'),page.indexOf(' if(wild?.landscape&&Wilderness.impassable',page.indexOf('function blocked(x,z)')))+'}',ctx);
  const rows=Array.from({length:112},(_,j)=>j>=40 && j<60?'1'.repeat(248):'0'.repeat(248));
  rows[45]='0'.repeat(124)+'1'.repeat(124);
  const street={width:1536,painted_ground:true,walk_mask:{version:1,rows}};
  ctx.window.beachMask=ctx.beachMask(street,724);
  assert.equal(ctx.blocked(0,0),false);
  assert.equal(ctx.blocked(-5,-32),true);
  assert.equal(ctx.blocked(5,-32),false);
  assert.equal(ctx.blocked(5,20),true);
  assert.equal(ctx.blocked(5,ctx.limitPlateZ(55,-20,43,5)),false);
  assert.equal(ctx.beachMask({...street,segments:[{}]},724),null);
  assert.equal(ctx.beachMask(street,544),null);
});

test('full depth plate retains the last 44px, water, and both edges', () => {
  const src=fs.readFileSync('assets/tile/bridge.js','utf8');
  const ctx={window:{}};
  vm.runInNewContext(src.slice(src.indexOf('const streetPixelsPerUnit='),src.indexOf('let terrainHalfWidth;')),ctx);
  const spans=Array.from({length:768},(_,y)=>y===400?[0,720,820,1536]:[0,1536]);
  const street={width:1536,painted_ground:true,walk_mask:{version:2,width:1536,height:768,spans}};
  const square=ctx.beachMask({...street,width:1280,square:true},1280);
  assert.equal(square.allows(-96,-192),true);
  assert.equal(square.allows(96,0),false);
  assert.equal(square.allows(0,8),false);
  assert.equal(square.allows(7,8),true);
  const mask=ctx.beachMask(street,768);
  assert.ok(mask.full);
  assert.equal(mask.allows(0,8),false);
  assert.equal(mask.allows(0,mask.snap(0,8)),true);
  assert.equal(mask.allows(-192,-192),true);
  assert.equal(mask.allows(191.99,191.99),true);
  assert.equal(mask.allows(192,0),false);
  assert.equal(mask.allows(0,192),false);
});
