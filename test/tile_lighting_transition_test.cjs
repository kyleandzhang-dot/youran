const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
const html=fs.readFileSync(require.resolve('../assets/tile/index.html'),'utf8');
const helpers=html.split('/* YORAN_CONTINUOUS_LIGHT_BEGIN */')[1].split('/* YORAN_CONTINUOUS_LIGHT_END */')[0];
const bridge=fs.readFileSync(require.resolve('../assets/tile/bridge.js'),'utf8');
const environment=bridge.slice(bridge.indexOf('  let environmentKey=""'),bridge.indexOf('  const contactShadows='));
function runtime(){
 class Color{set(v){this.v=v;return this}lerp(other,t){this.v+=(other.v-this.v)*t;return this}}
 const ctx={window:{},photoFinish(){},C:Color,lighting:[0,0,0,0,0],presets:[[0,0,88],[0,0,96],[0,0,58]],
  R:{shadowMap:{}},air:{value:0},lights(){ctx.samples.push({night:vm.runInContext('visualNight',ctx),power:ctx.lightValue([1,.75,.2])})},samples:[]};
 vm.createContext(ctx);vm.runInContext(helpers+environment,ctx);
 return ctx;
}
function run(c,code){return vm.runInContext(code,c)}
test('native time update fades from the displayed value and reaches the exact target',()=>{
 const c=runtime();run(c,"environment({night:0,weather:'none'})");
 run(c,"environment({night:1,weather:'none'})");assert.equal(c.samples.at(-1).night,0);
 run(c,'advanceEnvironment(1.4)');assert(Math.abs(c.samples.at(-1).night-.5)<1e-9);
 run(c,'advanceEnvironment(1.4)');assert.equal(c.samples.at(-1).night,1);
});
test('a second time update starts where the first fade currently is',()=>{
 const c=runtime();run(c,"environment({night:0});environment({night:1});advanceEnvironment(1)");
 const visible=c.samples.at(-1).night;run(c,'environment({night:0})');assert.equal(c.samples.at(-1).night,visible);
 run(c,'advanceEnvironment(.1)');assert(c.samples.at(-1).night<visible);assert(c.samples.at(-1).night>0);
});
test('old day/night thresholds do not introduce exposure jumps',()=>{
 const c=runtime();
 for(const boundary of [.18,.25,.5,.62,.75]){
  c.lighting=[0,0,0,0,0,boundary-.00001];const before=c.lightValue([1,.75,.2]);
  c.lighting=[2,0,0,0,0,boundary+.00001];const after=c.lightValue([1,.75,.2]);
  assert(Math.abs(after-before)<.0001);
 }
});
test('initial nighttime scene starts at the saved time, without a daytime flash',()=>{
 const c=runtime();run(c,'environment({night:1})');assert.equal(c.samples[0].night,1);
 run(c,'environment({night:1})');assert.equal(c.samples.length,1);
});
