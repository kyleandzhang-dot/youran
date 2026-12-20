// Right-facing 2:3 walking template. All coordinates are in 1024 x 1536 template space.
window.YoranHero = (() => {
  const {sin,cos,PI,hypot,atan2}=Math;
  function canvas(w,h){
    const c=document.createElement('canvas');c.width=w;c.height=h;return c;
  }
  const TAU=PI*2;
  const clip=(v,a=0,b=1)=>Math.max(a,Math.min(b,v));
  const smooth=v=>{v=clip(v);return v*v*(3-2*v)};
  const mix=(a,b,k)=>a+(b-a)*k;
  const stride={walk:700,run:1210};
  const ground=1492;
  // All positions are in the source pose's pixel space. Angles are radians.
  function solve(phase,amount=1,run=0,breath=0,attack=0){
    const t=phase-Math.floor(phase),a=TAU*t,r=run,k=amount;
    const wind=smooth(attack/.26)-smooth((attack-.26)/.19);
    const strike=smooth((attack-.26)/.19)-smooth((attack-.5)/.35);
    const guard=smooth(attack/.22)-smooth((attack-.6)/.4);
    const rest=sin(TAU*breath)*(1-k);
    const bounce=mix(14*cos(2*a-.83),32*cos(2*a-1.15),r);
    const hip=[465+6*rest-32*wind+22*strike,736+3*rest+k*(bounce+9+42*r)+33*wind+23*strike];
    const lean=.012+.026*k+.166*r*k+.014*k*sin(2*a)-.035*wind+.069*strike;
    const spine=(x,y)=>[hip[0]+x*cos(lean)-y*sin(lean),hip[1]+x*sin(lean)+y*cos(lean)];
    const neck=spine(38,-472-4*rest);
    const headAngle=lean*.38+.009*rest+.014*k*sin(2*a-.7);
    function side(sign){
      const u=(t+(sign===1?0:.5))%1,cycle=TAU*u;
      const stance=mix(.585,.385,r),q=clip((u-stance)/(1-stance));
      const length=mix(stride.walk,stride.run,r),extent=length*stance*.5;
      // During contact the shoe moves back by exactly the distance travelled.
      const swing=sin(PI*q);
      const travel=q===0?extent-length*u:
        -extent+2*extent*smooth(q)-length*(1-stance)*q*(1-q)*(1-2*q);
      const toeOff=mix(.37,.58,r)*smooth((u-stance+.14)/.14);
      const heel=-.15*(1-smooth(u/.085));
      const roll=k*(heel+toeOff-(mix(.52,.73,r))*smooth((q-.32)/.55)+r*.40*swing);
      const raised=k*(76+114*r)*swing*swing*(1+.33*cos(PI*q));
      const pivot=roll>0?151:-48;
      const ax=465+mix(sign*(42+90*guard),travel,k)+pivot*(1-cos(roll))+77*sin(roll);
      const ankle=[ax,ground-77*cos(roll)-pivot*sin(roll)-raised];
      const dx=ax-hip[0],dy=ankle[1]-hip[1],d=hypot(dx,dy);
      // Two-link IK with a soft limit for almost straight knees.
      const len=mix(682,694,k),sag=Math.sqrt(Math.max(0,len*len-d*d))*.5;
      const bend=7+Math.sqrt(sag*sag+144)*.84;
      const knee=[hip[0]+dx*.493+bend*dy/d,hip[1]+dy*.493-bend*dx/d];
      const foot=[ax+150*cos(roll),ankle[1]+150*sin(roll)];
      const shoulder=spine(-7-11*k*cos(cycle-.22)+sign*14*strike,-353-4*rest);
      const swingArm=-cos(cycle-.21);
      let upper=-.115-.19*k*r+(.36+.26*r)*k*swingArm+.018*rest;
      let lower=upper+.25+k*(.09+.13*sin(cycle-.37)+r*.92);
      upper=mix(upper,sign===1?-.53:.22,guard);
      lower=mix(lower,sign===1?1.11:1.72,guard);
      if(sign===1){upper=mix(upper,.84,strike);lower=mix(lower,2.05,strike)}
      const elbow=[shoulder[0]+202*sin(upper),shoulder[1]+202*cos(upper)];
      const wrist=[elbow[0]+226*sin(lower),elbow[1]+226*cos(lower)];
      return {knee,ankle,foot,shoulder,elbow,wrist,contact:u<stance||k<.05};
    }
    return {hip,neck,lean,headAngle,front:side(1),back:side(-1)};
  }
  function sample(mode,t){
    return solve(t,mode==='walk'||mode==='run'?1:0,mode==='run'?1:0,mode==='idle'?t:0,mode==='attack'?t:0);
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
    const torso=layer('M300 264L441 253 551 273 577 320 660 390 660 479H593L550 644 550 710 548 756 Q515 802 401 795 Q365 774 380 728 L391 675 422 567 414 534 451 483 481 349 391 364 340 295Z');
    const nearArm=layer('M361 449 Q420 248 492 322 Q570 363 448 500 L378 566 363 687 303 941 156 909 269 544Z');
    const nearLeg=layer('M384 709 Q477 691 532 713 L607 900 730 1275 915 1406 918 1525 603 1524 479 951 421 845 380 774Z');
    const head=layer('M290 0H800V261L557 311 432 275 303 260Z');
    function far(src){
      const c=canvas(512,768),g=c.getContext('2d');
      g.drawImage(src,0,0);g.globalCompositeOperation='source-atop';
      g.fillStyle='rgba(15,21,37,.23)';g.fillRect(0,0,512,768);return c;
    }
    const farArm=far(nearArm),farLeg=far(nearLeg);
    const out=canvas(256,384),g=out.getContext('2d');
    // Rounded joint masks hide the outer corners of adjacent rotating strips.
    function bone(part,a,b,c,d,min,max,capA=0,capB=0){
      const angle=atan2(d[1]-c[1],d[0]-c[0])-atan2(b[1]-a[1],b[0]-a[0]);
      const scale=hypot(d[0]-c[0],d[1]-c[1])/hypot(b[0]-a[0],b[1]-a[1]);
      g.save();g.translate(...c);g.rotate(angle);g.scale(scale,scale);g.translate(-a[0],-a[1]);
      g.beginPath();
      const top=capA?a[1]:min,bot=capB?b[1]:max;
      g.rect(0,top,1024,bot-top);
      if(capA){g.moveTo(a[0]+capA,a[1]);g.arc(...a,capA,0,TAU)}
      if(capB){g.moveTo(b[0]+capB,b[1]);g.arc(...b,capB,0,TAU)}
      g.clip();
      g.drawImage(part,0,min/2,512,(max-min)/2,0,min,1024,max-min);g.restore();
    }
    function renderPose(p,debug=false){
      const {hip,neck,front,back}=p;
      g.setTransform(.25,0,0,.25,0,0);g.clearRect(0,0,1024,1536);
      function leg(part,l){
        const h=[465,748],k=[596,1071],a=[701,1414];
        bone(part,h,k,hip,l.knee,686,1135,83,53);
        bone(part,k,a,l.knee,l.ankle,1014,1455,51,42);
        bone(part,a,[851,1414],l.ankle,l.foot,1372,1536,43);
      }
      function arm(part,l){
        const s=[458,395],e=[349,573],w=[270,790];
        bone(part,s,e,l.shoulder,l.elbow,280,619,0,42);
        bone(part,e,w,l.elbow,l.wrist,529,956,40);
      }
      arm(farArm,back);leg(farLeg,back);leg(nearLeg,front);
      g.save();g.translate(...hip);g.rotate(p.lean);g.drawImage(torso,-465,-748,1024,1536);g.restore();
      g.save();g.translate(...neck);g.rotate(p.headAngle);g.drawImage(head,-503,-276,1024,1536);g.restore();
      arm(nearArm,front);
      if(debug){
        function line(points,color){
          g.lineWidth=8;g.strokeStyle=color;g.beginPath();
          for(const v of points)g.lineTo(...v);g.stroke();
          for(const v of points){g.beginPath();g.arc(...v,12,0,TAU);g.fillStyle='white';g.fill();g.stroke()}
        }
        for(const l of [back,front]){
          const color=l===back?'#a74328':'#008680';
          line([hip,l.knee,l.ankle,l.foot],color);
          line([neck,l.shoulder,l.elbow,l.wrist],color);
        }
        line([hip,neck],'#3b64cc');
      }
      return out;
    }
    return {renderPose,render:(mode,t,debug)=>renderPose(sample(mode,t),debug)};
  }
  function player(image){
    const rig=bind(image),surface=canvas(256,384),g=surface.getContext('2d');
    let phase=0,speed=0,run=0,clock=0,elapsed=0,initialized=false;
    function advance(distance,height,dt=1/60,running=false){
      if(initialized&&dt<=0)return false;
      const moving=distance>.0001&&distance<height*.4;
      speed=mix(speed,moving?1:0,1-Math.exp(-dt*17));
      run=mix(run,moving&&running?1:0,1-Math.exp(-dt*12));
      if(moving)phase=(phase+distance*1536/(height*mix(stride.walk,stride.run,run)))%1;
      clock=(clock+dt/3.4)%1;elapsed+=dt;
      if(initialized&&elapsed<(speed<.01&&!moving?1/12:1/40))return false;
      initialized=true;elapsed=0;
      g.clearRect(0,0,256,384);
      g.drawImage(rig.renderPose(solve(phase,speed,run,clock)),0,0);
      return true;
    }
    advance(0,1,0);
    return {surface,advance};
  }
  return {bind,player,sample,solve,stride};
})();
