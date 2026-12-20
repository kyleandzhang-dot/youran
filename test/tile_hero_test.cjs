const {test}=require('node:test');
const assert=require('node:assert/strict');
const vm=require('node:vm');
const fs=require('node:fs');
const ctx={window:{}};
vm.runInNewContext(fs.readFileSync(require.resolve('../assets/tile/hero.js'),'utf8'),ctx);
const {sample,solve,stride}=ctx.window.YoranHero;
const near=(a,b)=>assert.ok(Math.abs(a-b)<1e-5,a+' vs '+b);
test('all four player motions loop without jumping',()=>{
  for(const mode of ['idle','walk','run','attack']){
    const start=sample(mode,0),end=sample(mode,1-1e-10);
    for(const side of ['front','back']){
      for(const key of ['ankle','knee','wrist','elbow','shoulder','foot']){
        for(let i=0;i<2;i++)near(start[side][key][i],end[side][key][i]);
      }
    }
  }
});
test('walk and run feet alternate and stay planted through mid stance',()=>{
  for(const mode of ['walk','run']){
    const a=sample(mode,.12),b=sample(mode,.21);
    near(a.front.ankle[0]-b.front.ankle[0],stride[mode]*.09);
    near(a.front.ankle[1]+77,1492);
    near(a.front.ankle[0],sample(mode,.62).back.ankle[0]);
    assert.ok(a.front.contact&&!a.back.contact);
    assert.ok(a.front.wrist[0]<a.back.wrist[0]);
  }
});
test('walking maintains support and running includes a flight phase',()=>{
  for(const mode of ['walk','run']){
    const flight=Array.from({length:100},(_,i)=>sample(mode,i/100)).some(p=>!p.front.contact&&!p.back.contact);
    assert.equal(flight,mode==='run');
  }
});
test('mixed gait and stopping keep both limbs inside the rig',()=>{
  for(let i=0;i<100;i++)for(const k of [0,.25,.5,.75,1]){
    const pose=solve(i/100,k,1-k,i/100);
    for(const limb of [pose.front,pose.back])for(const joint of ['ankle','knee','wrist','elbow','shoulder','foot']){
      const [x,y]=limb[joint];
      assert.ok(x>=0&&x<1024&&y>0&&y<1536);
    }
  }
});
