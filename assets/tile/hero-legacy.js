// Right-facing 2:3 walking template. All coordinates are in 1024 x 1536 template space.
window.YoranLegacy = (() => {
  const {sin,cos,PI,hypot,atan2}=Math;
  function canvas(w,h){
    const c=document.createElement('canvas');c.width=w;c.height=h;return c;
  }
  function bind(image){
    const original=canvas(1024,1536),ctx=original.getContext('2d');
    ctx.drawImage(image,0,0,1024,1536);
    const pixels=ctx.getImageData(0,0,1024,1536);
    const p=pixels.data;
    // Remove only edge-connected paper. Preserve white clothing and shoe soles.
    const todo=[0],seen=new Uint8Array(p.length/4);
    while(todo.length){
      const i=todo.pop(),j=i*4;
      if(i<0||i>=seen.length||seen[i])continue;
      seen[i]=1;
      if(p[j+3]>32&&Math.min(p[j],p[j+1],p[j+2])<238)continue;
      p[j+3]=0;todo.push(i+1024,i-1024);
      if(i%1024)todo.push(i-1);
      if(i%1024!==1023)todo.push(i+1);
    }
    ctx.putImageData(pixels,0,0);
    function layer(path){
      const c=canvas(512,768),g=c.getContext('2d');
      g.scale(.5,.5);g.clip(new Path2D(path));g.drawImage(original,0,0);
      return c;
    }
    const torso=layer('M300 0H850V479H593L550 644 550 710 548 756 Q480 804 383 747 L391 675 422 567 414 534 451 483 481 349 391 364 340 295Z');
    const nearArm=layer('M361 449 Q420 248 492 322 Q570 363 448 500 L378 566 363 687 303 941 156 909 269 544Z');
    const nearLeg=layer('M384 709 Q477 691 532 713 L607 900 730 1275 915 1406 918 1525 603 1524 479 951 421 845 380 774Z');
    const out=canvas(256,384),g=out.getContext('2d');
    function bone(part,a,b,c,d,min,max){
      const angle=atan2(d[1]-c[1],d[0]-c[0])-atan2(b[1]-a[1],b[0]-a[0]);
      const scale=hypot(d[0]-c[0],d[1]-c[1])/hypot(b[0]-a[0],b[1]-a[1]);
      g.save();g.translate(...c);g.rotate(angle);g.scale(scale,scale);g.translate(-a[0],-a[1]);
      g.drawImage(part,0,min/2,512,(max-min)/2,0,min,1024,max-min);g.restore();
    }
    function render(t,strength){
      g.setTransform(.25,0,0,.25,0,0);g.clearRect(0,0,1024,1536);
      const a=2*PI*t,k=strength,bob=k*(11*cos(2*a)-7);
      const hip=[465,748+bob];
      function leg(front){
        const phase=(t+(front?0:.5))%1;
        const q=Math.max(0,(phase-.56)/.44);
        const sweep=phase<.56?1-2*phase/.56:-cos(PI*q);
        const lift=sin(PI*q)**2*k;
        const ankle=[465+(front?12:-12)+k*193*sweep,1409-92*lift];
        const dx=ankle[0]-hip[0],dy=ankle[1]-hip[1],len=hypot(dx,dy);
        const bend=12+Math.sqrt(Math.max(0,1-(len/682)**2))*84+52*lift;
        const knee=[(hip[0]+ankle[0])/2+bend,(hip[1]+ankle[1])/2-bend*dx/dy];
        const part=nearLeg;
        if(!front)g.filter='brightness(.77)';
        const rest=[[465,748],[596,1071],[701,1414],[850,1414]];
        const target=[ankle[0]+150,ankle[1]+k*32*lift];
        bone(part,rest[0],rest[1],hip,knee,685,rest[1][1]+32);
        bone(part,rest[1],rest[2],knee,ankle,rest[1][1]-32,rest[2][1]+15);
        bone(part,rest[2],rest[3],ankle,target,rest[2][1]-22,1536);
        g.filter="none";
      }
      function arm(front){
        const phase=a+(front?0:PI),u=-.12-.36*k*cos(phase-.18),v=u+.26+.12*k*sin(phase);
        const shoulder=[458+6*k*cos(phase),395+bob];
        const elbow=[shoulder[0]+202*sin(u),shoulder[1]+202*cos(u)];
        const wrist=[elbow[0]+226*sin(v),elbow[1]+226*cos(v)];
        // Use the complete visible arm for both sides; the far shoulder is hidden.
        if(!front)g.filter='brightness(.8)';
        bone(nearArm,[458,395],[349,573],shoulder,elbow,280,600);
        bone(nearArm,[349,573],[270,790],elbow,wrist,547,956);
        g.filter='none';
      }
      arm(false);leg(false);leg(true);g.drawImage(torso,0,bob,1024,1536);arm(true);
      return out;
    }
    // Lazily cache only the poses actually visited. One player, at most 9.4 MiB.
    const cache=new Map();
    function pose(index){
      if(!cache.has(index)){
        const c=canvas(out.width,out.height);
        c.getContext('2d').drawImage(render(index<0?0:index/24,index<0?0:1),0,0);
        cache.set(index,c);
      }
      return cache.get(index);
    }
    return {render,pose};
  }
  function player(image){
    const rig=bind(image),surface=canvas(256,384),g=surface.getContext('2d');
    let phase=0,last=null;
    function advance(distance,height){
      const moving=distance>.0001 && distance<height*.4;
      if(moving)phase=(phase+distance/(height*.45))%1;
      const next=moving?Math.floor(24*phase+1e-7)%24:-1;
      if(next===last)return false;
      last=next;
      g.clearRect(0,0,256,384);g.drawImage(rig.pose(next),0,0);
      return true;
    }
    advance(0,1);
    return {surface,advance};
  }
  return {bind,player};
})();
