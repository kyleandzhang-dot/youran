const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
const html=fs.readFileSync(require.resolve('../assets/tile/index.html'),'utf8');
const code=html.split('/* YORAN_BUILDING_MATTE_BEGIN */')[1].split('/* YORAN_BUILDING_MATTE_END */')[0];
const ctx={};vm.runInNewContext(code,ctx);const matte=ctx.buildingWhiteMatte;
function pixel(im,x,y,r,g,b,a=255){im.data.set([r,g,b,a],4*(y*im.width+x))}
function image(touch=false){
 const im={width:64,height:64,data:new Uint8ClampedArray(64*64*4).fill(255)};
 for(let y=10;y<=54;y++)for(let x=touch?0:10;x<=54;x++)pixel(im,x,y,40,45,50);
 for(let y=13;y<52;y++)for(let x=13;x<52;x++)pixel(im,x,y,255,255,255);
 for(let y=20;y<28;y++)for(let x=20;x<28;x++)pixel(im,x,y,254,254,254);
 return im;
}
const p=(data,x,y)=>Array.from(data.slice(4*(64*y+x),4*(64*y+x)+4));
test('border white disappears while enclosed white paint and windows stay opaque',()=>{
 const im=image(),original=new Uint8ClampedArray(im.data),result=matte(im);
 assert.equal(result.status,'applied');assert.deepEqual(p(result.data,0,0),[0,0,0,0]);
 assert.deepEqual(p(result.data,32,32),[255,255,255,255]);assert.deepEqual(p(result.data,24,24),[254,254,254,255]);
 assert.deepEqual(im.data,original);assert.deepEqual(Array.from(result.metadata.bbox),[10,10,55,55]);
});
test('one-pixel white fringe becomes partial alpha without eroding the interior',()=>{
 const im=image();for(let y=10;y<=54;y++)pixel(im,10,y,225,226,227);
 const r=matte(im);assert.equal(r.status,'applied');const q=p(r.data,10,32);
 assert(q[3]>0&&q[3]<255);assert(q[0]<100);assert.deepEqual(p(r.data,32,32),[255,255,255,255]);
});
test('unsafe margin and empty silhouette stop processing instead of damaging the source',()=>{
 const im=image(true),copy=new Uint8ClampedArray(im.data);assert.equal(matte(im).status,'rejected');assert.deepEqual(im.data,copy);
 const empty={width:64,height:64,data:new Uint8ClampedArray(64*64*4).fill(255)};
 assert.equal(matte(empty).status,'rejected');
});
test('existing transparent PNG is reused without another matte',()=>{
 const im=image(),first=matte(im),again=matte({...im,data:first.data});
 assert.equal(again.status,'existing-alpha');assert.equal(again.data,first.data);
});
test('a faint isolated encoding speck at the border is removed',()=>{
 const im=image();pixel(im,63,63,240,237,242);const r=matte(im);
 assert.equal(r.status,'applied');assert.equal(p(r.data,63,63)[3],0);
});
test('both automatic scene import and editor upload use the guarded matte',()=>{
 assert(html.includes('result=buildingWhiteMatte(sourcePic)'));
 assert(html.includes('buildingMatteCache.set(sourcePic,result)'));
 const bridge=fs.readFileSync(require.resolve('../assets/tile/bridge.js'),'utf8');
 assert(bridge.includes("buildingMatteResult?.status==='rejected'"));
});
test('prop sheets allow sparse silhouettes and keep enclosed white enamel',()=>{
 const im={width:64,height:64,data:new Uint8ClampedArray(64*64*4).fill(255)};
 for(let y=6;y<58;y++)pixel(im,6,y,50,51,52);
 for(let y=30;y<=43;y++)for(let x=39;x<=50;x++)
   if(x===39||x===50||y===30||y===43)pixel(im,x,y,31,32,33);
 assert.equal(matte(im).status,'rejected');
 const result=matte(im,true);
 assert.equal(result.status,'applied');
 assert.equal(p(result.data,16,26)[3],0);
 assert.equal(p(result.data,6,27)[3],255);
 assert.equal(p(result.data,43,36)[3],255);
});
