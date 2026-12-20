const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const vm = require('node:vm')
const source = fs.readFileSync(require.resolve('../assets/tile/wilderness.js'),'utf8')
const W = vm.runInNewContext(source+';Wilderness',{
  clamp:x=>Math.min(1,Math.max(0,x)),smooth:x=>x*x*(3-2*x),
  min:Math.min,max:Math.max,floor:Math.floor,hypot:Math.hypot,
  terrainY:(x,z)=>x>0?2*x:z,sea:0
})
test('path knots and ridgeline stay in map space',()=>{
  const p=W.parse(W.example.landscape)
  assert.equal(p.trail(.5),.67)
  assert.equal(p.channel(0),.54)
  assert.equal(p.channel(1),.46)
  assert.ok(W.rise(p,.48,.17,0)>20)
  assert.equal(W.rise(p,0,1,0),0)
})
test('slope and river collision use the terrain height',()=>{
  assert.equal(W.impassable(-2,-3,null),false)
  assert.equal(W.impassable(-2,-3,1.1),true)
  assert.equal(W.impassable(-2,1,1.1),false)
  assert.equal(W.impassable(2,1,1.1),true)
})
test('rejects malformed inputs and excessive planting',()=>{
  for(const input of [{trail:[.5]},{channel:[0,2]},{peaks:[[0,0,0,.1,1]]},
   {groves:[[0,0,.1,.1,35],[0,0,.1,.1,35]]},{maxSlope:90},{unknown:true}])
    assert.throws(()=>W.parse(input))
})
