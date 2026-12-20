const test=require('node:test'),assert=require('node:assert/strict'),vm=require('node:vm'),fs=require('node:fs');
const ctx={window:{}};
vm.runInNewContext(fs.readFileSync(require.resolve('../assets/tile/frontage.js'),'utf8'),ctx);
const {cells,clearMarginShadow,split}=ctx.window.YoranFrontage;
test('sheet separates shifted sprites and leaves a missing slot empty',()=>{
 const data=new Uint8ClampedArray(300*300*4);
 for(let i=0;i<9;i++){
   if(i===4)continue;
   for(let y=14;y<75;y++)for(let x=29;x<75;x++)
     data[((Math.floor(i/3)*100+y)*300+i%3*100+x)*4+3]=255;
 }
 const boxes=cells(data,300,300);
 assert.equal(boxes.length,9);assert.equal(boxes[4],null);
 assert.deepEqual(Array.from(boxes[8]),[229,214,46,61]);
});
test('edge shadow cleanup preserves the door and upper facade',()=>{
 const data=new Uint8ClampedArray(100*100*4);
 for(let i=0;i<10000;i++)data.set([116,132,155,255],4*i);
 clearMarginShadow({data,width:100,height:100});
 assert.equal(data[4*8500],255);assert.equal(data[4*8550],116);
 assert.equal(data[4*3200],116);
});
test('a featureless base has no safe threshold and keeps its full silhouette',()=>{
 const data=new Uint8ClampedArray(128*128*4).fill(255);
 assert.equal(split({width:128,height:128,getContext:()=>({getImageData:()=>({data})})}),null);
});
test('two-sided saved shops face the street without rewriting scene identity',()=>{
 const {upperRow}=ctx.window.YoranFrontage;
 const old=[{id:'variety',u:.7,v:.66,width:.15,rotation:2,facing:'N'},
            {id:'phone',u:.2,v:.18,width:.15},{id:'market',u:.53,v:.22,width:.15}];
 const row=upperRow(old);
 assert.equal(old[0].v,.66);
 assert.deepEqual(row.map(b=>b.id),old.map(b=>b.id));
 assert.equal(row[1].u,.2);assert.equal(row[2].u,.53);
 assert.ok(row[0].u>row[2].u+.15);
 for(const b of row){
   assert.equal(b.facing,'S');assert.equal(b.rotation,0);
   assert.ok(b.v<=.25);assert.ok(Math.abs(b.placement.top+b.placement.depth-b.v)<1e-8);
 }
 assert.equal(upperRow(row),row);
});
test('seven mixed shops have separate upper footprints and shallow depth',()=>{
 const {upperRow,streetDepth}=ctx.window.YoranFrontage;
 const row=upperRow(Array.from({length:7},(_,i)=>({u:.3+i*.03,v:i%2?.7:.2,width:.15})));
 let edge=0;
 for(const {placement:p} of row){
   assert.ok(p.left>=edge-1e-8);edge=p.left+p.width;
 }
 assert.ok(edge<=1);
 assert.equal(streetDepth(30,54),7);
 assert.equal(streetDepth(30,5),5);
 assert.equal(streetDepth(40,54),6.25);
});
test('aprons keep a visible landing without reaching the street center',()=>{
 const {apronSize}=ctx.window.YoranFrontage;
 const normal=apronSize({w:33,z:-29});
 assert.ok(normal.depth>=15&&normal.width>33);
 assert.equal(apronSize({w:40,z:-13}).depth,10);
});

test('automatic frontage cuts shifted silhouettes and keeps the doorway clear',()=>{
 const frame={width:200,height:150,data:new Uint8ClampedArray(200*150*4)};
 function fill(x,y,w,h){
   for(let j=y;j<y+h;j++)for(let i=x;i<x+w;i++)frame.data[4*(j*200+i)+3]=255;
 }
 fill(10,15,118,117);fill(146,10,35,44);fill(142,82,45,35);
 const {detectAtlas}=ctx.window.YoranFrontage;
 const a=detectAtlas(frame,2);
 assert.deepEqual(Array.from(a.face),[10,15,118,117]);
 assert.equal(a.props.length,2);
 for(const p of a.props)assert.ok(Math.abs(p.offset)-p.width/2>.18);
 fill(125,80,25,20);
 const joined=detectAtlas(frame,2);
 assert.equal(joined.props.length,0);
 assert.deepEqual(Array.from(joined.face),[10,10,177,122]);
});
test('chooses one complete variant and preserves a thin standing sign',()=>{
 const frame={width:200,height:150,data:new Uint8ClampedArray(200*150*4)};
 for(const [x,y,w,h] of [[10,8,112,49],[12,76,110,61],[167,14,6,46],[151,94,42,34]]){
   for(let j=y;j<y+h;j++)for(let i=x;i<x+w;i++)frame.data[4*(j*200+i)+3]=255;
 }
 const a=ctx.window.YoranFrontage.detectAtlas(frame,2);
 assert.deepEqual(Array.from(a.face),[12,76,110,61]);
 assert.equal(a.props.length,2);
});

test('prop cleanup opens enclosed railing cells, preserves tinted paint and edges',()=>{
 const frame={data:new Uint8ClampedArray(40*40*4),width:40,height:40};
 const {data}=frame;
 for(let y=2;y<38;y++)for(let x=2;x<38;x++){
   const k=(40*y+x)*4;
   const value=x===2||y===2||x===37||y===37||x===19?55:x<19?253:221;
   data.set([value,value,value,255],k);
 }
 data.set([255,255,255,100],4*(40*6+6));
 assert.equal(ctx.window.YoranFrontage.clearWhiteIslands(frame),true);
 assert.equal(data[4*(40*7+6)+3],0);
 assert.equal(data[4*(40*6+6)+3],100);
 assert.equal(data[4*(40*7+19)+3],255);
 assert.equal(data[4*(40*7+22)+3],255);
});
test('portrait cleanup keeps large white clothing and eye glints',()=>{
 const data=new Uint8ClampedArray(40*40*4);
 for(let y=2;y<38;y++)for(let x=2;x<38;x++){
   const value=(x===5&&y===5)||(x>=10&&x<16&&y>=10&&y<16)||(x>20&&y>15)?255:55;
   data.set([value,value,value,255],4*(40*y+x));
 }
 assert.equal(ctx.window.YoranFrontage.clearWhiteIslands({data,width:40,height:40},true),true);
 for(const [x,y,a] of [[5,5,255],[12,12,0],[27,23,255]])assert.equal(data[4*(40*y+x)+3],a);
});
test('facade removes trapped white in foliage and unmattes edges without clearing window paint',()=>{
 const data=new Uint8ClampedArray(9*9*4);
 const at=(x,y)=>4*(y*9+x);
 for(let y=2;y<7;y++)for(let x=2;x<7;x++)data.set([45,85,25,255],at(x,y));
 data.set([253,251,254,255],at(4,3));
 data.set([255,255,255,255],at(4,5));
 data.set([213,221,209,255],at(2,4));
 ctx.window.YoranFrontage.cleanFacadeEdges({width:9,height:9,data},[[3,2,6,4]]);
 assert.equal(data[at(4,3)+3],0);
 assert.equal(data[at(4,5)+3],255);
 assert.deepEqual(Array.from(data.slice(at(2,4),at(2,4)+4)),[45,85,25,51]);
});
