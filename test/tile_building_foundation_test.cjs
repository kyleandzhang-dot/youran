const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
const html=fs.readFileSync(require.resolve('../assets/tile/index.html'),'utf8');
const fit=html.slice(html.indexOf('function fitBuildingFoot('),html.indexOf('function updateBlock('));
test('foundation follows a slope, preserves the upper wall and never accumulates deformation',()=>{
 const data=new Float32Array([-.5,-.5,0,.5,-.5,0,0,.5,0]);
 const p={array:data,count:3,setXYZ(i,x,y,z){data.set([x,y,z],i*3)}};
 const tint={};
 const mesh={userData:{foundationConform:true},geometry:{attributes:{position:p},computeVertexNormals(){},computeBoundingSphere(){}},
  matrixWorld:{},scale:{y:1},material:{userData:{groundBounce:{copy(value){tint.value=value}}}}};
 class V{set(x,y,z){Object.assign(this,{x,y,z});return this}applyMatrix4(){this.x*=10;this.z*=10;return this}}
 const body={children:[mesh],position:{y:2},updateMatrixWorld(){}};
 const ctx={V,buildingGroundBounce:()=>123,terrainY:(x,z)=>2+x*.2,smooth:t=>t*t*(3-2*t),clamp:t=>Math.max(0,Math.min(1,t))};
 vm.createContext(ctx);vm.runInContext(fit,ctx);ctx.fitBuildingFoot(body,{w:10});
 assert(Math.abs((data[1]+.5)*10+2-(1-.035))<1e-6);
 assert(Math.abs((data[4]+.5)*10+2-(3-.035))<1e-6);
 assert.equal(data[7],.5);assert.equal(tint.value,123);
 const first=[...data];ctx.fitBuildingFoot(body,{w:10});assert.deepEqual([...data],first);
});
