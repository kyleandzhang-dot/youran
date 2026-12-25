const {test} = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');

test('portrait and moving rig share a fine pixel grid without modifying the source or speed', () => {
  const frames = [];
  const canvas = {getContext: () => ({drawImage: (...args) => frames.push(args)})};
  const ctx = {window: {}, document: {createElement: () => canvas}, THREE: {NearestFilter: 1003}};
  vm.runInNewContext(fs.readFileSync(require.resolve('../assets/tile/motion.js'), 'utf8'), ctx);
  const motion = ctx.window.YoranMotion;
  const still = {width: 512, height: 1024};
  const map = {image: still, userData: {}};
  motion.bind(map, 'portrait.webp');
  assert.equal(map.minFilter, 1003);
  assert.equal(map.magFilter, 1003);
  assert.deepEqual(frames[0], [still, 0, 0, 84, 168]);
  const pose = {width: 1024, height: 1024};
  map.userData.walk = {padding: 1, advance(dt, speed) {
    assert.equal(dt, .04);
    assert.equal(speed, .125);
    return pose;
  }};
  assert.equal(motion.tick(map, .04, 1, 8, true), false);
  assert.equal(motion.tick(map, .04, 1, 8, false), true);
  assert.deepEqual(frames[1], [pose, 0, 0, 168, 168]);
  assert.equal(map.image, canvas);
  assert.equal(still.height, 1024);
});

test('portrait supplies focus only while drawing the street, including when the walker is hidden', () => {
  const src = fs.readFileSync(require.resolve('../assets/tile/bridge.js'), 'utf8');
  const start = src.indexOf('  const drawOriginal=drawScene;');
  const end = src.indexOf('  function drawStreet(camera)', start);
  const pos = {x: 5, y: 6, z: -8};
  const ctx = {window: {}, traveller: {visible:true}, rolling: () => false, bend:{value:{z:0}},
    playerSprites:new Map([['player', {ready:true, caster:{position:pos}}]]),
    drawScene(){}, drawStreet() {
      assert.equal(ctx.window.tilePortraitFocus, pos);
      assert.equal(ctx.traveller.visible, false);
      throw Error('interrupted');
    }};
  vm.runInNewContext(src.slice(start, end), ctx);
  assert.throws(() => ctx.drawScene(), /interrupted/);
  assert.equal(ctx.traveller.visible, true);
  assert.equal(ctx.window.tilePortraitFocus, null);
  ctx.playerSprites.clear();
  ctx.drawStreet = () => assert.equal(ctx.window.tilePortraitFocus, null);
  ctx.drawScene();
});

test('standing dialogue turns from back to side or front without a walking step',()=>{
  const source=fs.readFileSync(require.resolve('../assets/tile/motion.js'),'utf8');
  const start=source.indexOf('function advance(dt, distance, depth');
  assert.ok(start>0);
  const advance=vm.runInNewContext('let active=false,v=0,dir=2,angle=0,previousFacing=1;const idle=["front","side","back"];'+
    source.slice(start,source.indexOf('clock += dt;',start))+'} advance');
  assert.equal(advance(.04,0,0,.5,1,null),null);
  assert.equal(advance(.04,0,0,.5,1,.1),'side');
  assert.equal(advance(.04,0,0,.5,1,.1),null);
  assert.equal(advance(.04,0,0,.5,1,1),'front');
  assert.equal(advance(.04,0,0,.5,1,-1),'back');
});

test('painted maps use the same filtered resolution for still and walking frames',()=>{
  const draws=[];
  const canvas={getContext:()=>({drawImage:(...args)=>draws.push(args.slice(-2))})};
  const ctx={window:{},document:{createElement:()=>canvas},THREE:{LinearFilter:1006}};
  vm.runInNewContext(fs.readFileSync(require.resolve('../assets/tile/motion.js'),'utf8'),ctx);
  const map={image:{width:512,height:1024},userData:{painted:true}};
  ctx.window.YoranMotion.bind(map,'portrait.webp');
  map.userData.walk={padding:1,advance:()=>({width:600,height:600})};
  ctx.window.YoranMotion.tick(map,.03,.1,10,false);
  assert.deepEqual(draws,[[144,288],[288,288]]);
  assert.equal(map.magFilter,1006);
  assert.equal(map.minFilter,1006);
});

test('character style switching resamples the original pose without resetting movement',()=>{
  const ctx={window:{},document:{createElement:()=>({getContext:()=>({drawImage(){}})})},THREE:{LinearFilter:1,NearestFilter:2}};
  vm.runInNewContext(fs.readFileSync(require.resolve('../assets/tile/motion.js'),'utf8'),ctx);
  const motion=ctx.window.YoranMotion, map={image:{width:512,height:1024},userData:{},dispose(){}};
  motion.bind(map,'portrait.webp');
  for(const [style,height] of [['fine',168],['pixel',72],['clear',640]]){
    motion.setStyle(map,style);
    assert.equal(map.image.height,height);
    assert.equal(map.magFilter,style==='clear'?1:2);
  }
});
