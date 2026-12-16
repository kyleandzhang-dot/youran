const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
const source=fs.readFileSync(require.resolve('../assets/tile/index.html'),'utf8');
const photo=source.slice(source.indexOf('function photoFinish('),source.indexOf('function alphaWalls('));
const update=source.slice(source.indexOf('function updateBlock('),source.indexOf('function rebuildModels('));
function context(night=0,lit=36){
 const color={value:0,set(v){this.value=v;return this}};
 const mat={map:{},userData:{},emissive:{set(v){this.value=v}},emissiveIntensity:.2,color};
 const face={material:mat,userData:{face:true}},body={position:{set(){}},scale:{setScalar(){}},rotation:{},children:[face]};
 const ctx={C:class {constructor(value){this.value=value}},models:{children:[body]},placed:[{id:0,x:0,z:0,w:20,lit}],assets:[{keepContour:true}],terrainY:()=>0,R:{shadowMap:{}},
  lightColor(values,target){target.set(values[night?2:0])},lightValue:values=>values[night?2:0]};
 vm.createContext(ctx);vm.runInContext(photo+update,ctx);return {ctx,face,mat};
}
test('photo facade has no full-texture emission or inferred bright-window emission',()=>{
 const {ctx,face,mat}=context();ctx.photoFinish(face);
 assert.equal(mat.emissiveMap,null);assert.equal(mat.emissiveIntensity,0);assert.equal(mat.emissive.value,0);
 const shader={fragmentShader:'#include <map_fragment>\n#include <emissivemap_fragment>'};mat.onBeforeCompile(shader);
 assert(!shader.fragmentShader.includes('windowGlow'));
 assert(!shader.fragmentShader.includes('totalEmissiveRadiance*='));
 assert.equal(face.receiveShadow,true);
});
test('day facade keeps its original albedo while night receives a darker cool tint',()=>{
 for(const night of [0,1]){
  const {ctx,face,mat}=context(night);ctx.photoFinish(face);ctx.updateBlock(0);
  assert.equal(mat.color.value,night?0x73829b:0xffffff);assert.equal(mat.emissiveIntensity,0);
 }
});
test('the legacy building brightness slider cannot make photo walls self-illuminating',()=>{
 for(const lit of [0,36,100]){
  const {ctx,face,mat}=context(1,lit);ctx.photoFinish(face);ctx.updateBlock(0);assert.equal(mat.emissiveIntensity,0);
 }
});
