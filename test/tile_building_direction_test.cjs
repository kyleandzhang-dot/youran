const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
const bridge=fs.readFileSync(require.resolve('../assets/tile/bridge.js'),'utf8');
const code=bridge.slice(bridge.indexOf('  function buildingWorldLayout('),bridge.indexOf('  let layoutKey='));
function layout(rot){const c={X:128,Z:64,buildingCollider:()=>({front:.5})};vm.createContext(c);vm.runInContext(code,c);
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
