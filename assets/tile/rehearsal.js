'use strict';
(() => {
  const T=window.THREE, $=s=>document.querySelector(s);
  const scene=new T.Scene(), cam=new T.PerspectiveCamera(36,1,.1,90);
  const renderer=new T.WebGLRenderer({antialias:true});
  renderer.setPixelRatio(Math.min(devicePixelRatio,1.8));
  renderer.outputColorSpace=T.SRGBColorSpace;
  renderer.shadowMap.enabled=true;
  renderer.shadowMap.type=T.PCFSoftShadowMap;
  $('#world').append(renderer.domElement);
  scene.background=new T.Color(0x213339);
  scene.fog=new T.Fog(0x283936,18,40);
  scene.add(new T.HemisphereLight(0xfff2dc,0xb9c6d3,1.28));
  const sun=new T.DirectionalLight(0xffdfa4,1.65);
  sun.position.set(-5,10,4);
  sun.castShadow=true;
  Object.assign(sun.shadow.camera,{left:-10,right:10,top:9,bottom:-9,near:.1,far:35});
  sun.shadow.mapSize.set(2048,2048);
  sun.shadow.normalBias=.018;
  scene.add(sun);
  const materials=new Map(), cube=new T.BoxGeometry(), ball=new T.SphereGeometry(1,20,14);
  const group=(parent,x=0,y=0,z=0)=>{
    const g=new T.Group();g.position.set(x,y,z);parent.add(g);return g;
  };
  function mesh(parent,shape,color,x,y,z,w=1,h=1,d=1){
    if(!materials.has(color))materials.set(color,new T.MeshStandardMaterial({color,roughness:.82}));
    const m=new T.Mesh(shape,materials.get(color));
    m.scale.set(w,h,d);m.position.set(x,y,z);m.castShadow=true;m.receiveShadow=true;parent.add(m);return m;
  }
  const box=(p,c,...v)=>mesh(p,cube,c,...v);
  const orb=(p,c,...v)=>mesh(p,ball,c,...v);
  const tube=(p,c,x,y,z,r,h,b=r)=>mesh(p,new T.CylinderGeometry(r,b,h,20),c,x,y,z);
  const wood=0x612e25, dark=0x2b2024, gold=0xd8a550, jade=0x1b5455;
  // Fitted floor tiles, inlaid compass rose and raised council bench.
  box(scene,0x343635,0,-.19,0,20,.25,18);
  for(let i=-5;i<=5;i++)for(let j=-4;j<=4;j++)
    box(scene,[0x737973,0x82847b,0x797d74][Math.abs(i+2*j)%3],i*1.7,-.05,j*1.7,1.686,.1,1.686);
  for(const r of [2.42,2.5,2.73]){
    const ring=mesh(scene,new T.RingGeometry(r,r+.028,96),gold,0,.012,0);
    ring.rotation.x=-Math.PI/2;
  }
  for(let i=0;i<16;i++){
    const g=group(scene);g.rotation.y=i*Math.PI/8;
    box(g,gold,0,.012,2.64,.09,.01,.09).rotation.y=Math.PI/4;
    if(i%2===0)box(g,0xbba26c,0,.011,1.9,.036,.01,.83);
  }
  for(const side of [-1,1]){
    box(scene,0x823631,side*4.55,.01,0,1.68,.02,14);
    for(const offset of [-.74,.74])box(scene,gold,side*4.55+offset,.025,0,.034,.01,14);
  }
  box(scene,wood,0,.13,-4,9,.26,2.6);
  box(scene,gold,0,.22,-2.7,9,.034,.05);
  box(scene,wood,0,.058,-2.52,6,.116,.42);
  const glow=new T.MeshBasicMaterial({color:0xffdeb1});
  function bay(x,z,angle){
    const g=group(scene,x,0,z);g.rotation.y=angle;
    box(g,jade,0,3,0,3.4,6,.14);
    const paper=box(g,gold,0,2.7,.1,2.85,3.32,.12);
    paper.material=glow;paper.castShadow=false;
    for(let i=-3;i<=3;i++)box(g,wood,i*.44,2.7,.2,.048,3.4,.06);
    for(const y of [1,1.4,3.96,4.4,4.8])box(g,wood,0,y,.21,3.4,.085,.1);
    tube(g,wood,1.6,2.8,.24,.23,5.6);
    for(const y of [.21,.49,4.26,4.42])tube(g,gold,1.6,y,.24,.25,.075);
    for(const y of [.18,4.69])box(g,dark,0,y,.23,3.4,.22,.27);
    const lamp=group(g,1.6,3.3,.75);
    tube(lamp,dark,0,.9,0,.015,1.1);
    const light=orb(lamp,0xe96934,0,0,0,.28,.42,.28);
    light.material.emissive.setHex(0xbd300a);
    for(const y of [-.36,.36])tube(lamp,gold,0,y,0,.185,.08);
    tube(lamp,0xc52925,0,-.55,0,.038,.32);
  }
  for(let i=-2;i<=2;i++)bay(i*3.2,-5.8,0);
  for(const side of [-1,1])for(let i=-1;i<=2;i++)bay(side*7.9,i*3.2,-side*Math.PI/2);
  box(scene,0x113c40,0,2.6,-5.32,3.12,4.95,.14);
  for(const x of [-1.46,1.46])box(scene,gold,x,2.6,-5.21,.055,4.86,.07);
  mesh(scene,new T.RingGeometry(1,1.06,64),gold,0,3.05,-5.19);
  for(let i=0;i<8;i++)orb(scene,gold,0,3.05,-5.15,.1,.83,.045).rotation.z=i*Math.PI/4;
  for(const x of [-2.75,0,2.75]){
    box(scene,wood,x,.9,-4.6,1.17,1.5,.14);
    box(scene,gold,x,1.66,-4.6,1.25,.08,.2);
    box(scene,0x862827,x,.54,-4.25,1.05,.46,.8);
  }
  const cast={};
  function actor(id,name,x,z,coat,hair,sash,seat=false){
    const root=group(scene,x,seat?.26:0,z), body=group(root);
    const skin=0xf1b789;
    const head=group(body,0,1.43,0);
    orb(head,skin,0,0,0,.38,.37,.35);
    orb(head,hair,0,.16,-.065,.411,.332,.382);
    orb(head,hair,0,.49,-.13,.185,.19,.185);
    tube(head,sash,0,.38,-.13,.19,.058);
    for(const side of [-1,1]){
      orb(head,hair,side*.329,.014,-.04,.088,.27,.232);
      orb(head,0x241f21,side*.135,-.036,.331,.034,.058,.023);
      box(head,hair,side*.137,.065,.333,.117,.022,.02).rotation.z=side*.13;
      orb(head,0xe88e72,side*.216,-.115,.268,.048,.019,.027);
    }
    const mouth=orb(head,0x8d483a,0,-.156,.323,.045,.011,.012);
    tube(body,coat,0,.84,0,.232,.65,.315);
    tube(body,sash,0,.797,0,.289,.093);
    tube(body,gold,0,.526,0,.322,.034);
    box(body,sash,.02,1,.236,.065,.37,.05).rotation.z=-.62;
    box(body,gold,0,.8,.295,.11,.1,.04).rotation.z=.78;
    const legs=[],arms=[];
    for(const side of [-1,1]){
      const arm=group(body,side*.262,1.083);
      tube(arm,coat,0,-.19,0,.098,.4,.137);
      tube(arm,sash,0,-.375,0,.143,.06);
      orb(arm,skin,0,-.45,.015,.086,.106,.093);
      arms.push(arm);
      const leg=group(root,side*.128,.63);
      tube(leg,dark,0,-.26,0,.099,.51);
      box(leg,dark,0,-.547,.053,.2,.155,.32);
      legs.push(leg);
    }
    cast[id]={name,root,body,head,mouth,arms,legs,seat,home:[x,z],phase:0};
  }
  actor('chief','堂主',0,-3.93,0x73453f,0x574744,gold,true);
  actor('west','账房',-2.75,-3.93,0x545882,0xa6a49a,gold,true);
  actor('east','老舵手',2.75,-3.93,0x416354,0xbcb0a0,gold,true);
  actor('envoy','使者',3,-1.3,0x3f587b,dark,0xffcc78);
  actor('pilot','闻舟',2.4,.15,0xb23e32,0x302230,0xffde97);
  actor('mate','阿砚',-3,1.15,0x337e72,dark,0xdeddac);
  actor('left','学徒',-4.5,-.84,0x627491,dark,0xffc470);
  actor('right','学徒',4.5,1.5,0x836946,dark,0xeecf80);
  actor('you','你',0,3,0x245479,0x192231,0xffbc54);

  // Positions are absolute marks. Only the indicated actors leave their marks.
  const intro=[
    [null,'风灯渡，试航前夜。两船合渡的契书刚铺开，北岸的使者却带来一封退契。',{you:[0,2.1]}],
    ['chief','关门。两岸九盏引航灯，今夜总得有人去点。'],
    ['envoy','北岸决定撤船。你们的领航员，连一张完整的潮图都没有。',{envoy:[1.55,-1.4]},'chief'],
    ['mate','潮图是我弄丢的，我去找。',{mate:[-1.35,1.7]},'you'],
    ['pilot','别去。图在我这儿。',{pilot:[.58,.05]},'mate'],
    ['pilot','你若坚持今夜出航，就得独自过暗礁。还要我在这张契上签字吗？',{},'you'],
  ];
  const routes=[
    [
      ['you','不必签了。给我一季，等春潮回来，我们在雾门比一场。',{you:[-.26,1]}],
      ['chief','赌什么？',{chief:[0,-3.22]}],
      ['you','赌一条新航线。谁先穿过雾门，就由谁领航。'],
      ['pilot','好。春潮第一日，我在南堤等你。',{pilot:[1.48,-.22]},'you'],
      ['envoy','闻舟，船要开了。',{envoy:[3.2,-.8]},'pilot'],
      [null,'铜铃响了一声。春潮之约已定，阿砚将半张旧海图塞进了你手里。',{pilot:[3.9,2.45],envoy:[4.98,3.7],mate:[-1.3,1]}],
    ],[
      ['you','慢着。你攥着图，袖口却全是水。你刚才下过河？'],
      ['pilot','……北岸最外面那盏灯，昨夜被水冲走了。',{pilot:[-.23,-.24]},'you'],
      ['east','没了它，进港的船都会撞上暗礁！',{east:[2.75,-3.22]}],
      ['mate','备用灯在西仓，我去拿！',{mate:[-2.5,.6]},'pilot'],
      ['you','契书明日再谈。闻舟，你掌舵，我去船头照水。',{you:[.68,.68]}],
      [null,'门外风声渐紧。两岸的船第一次并肩驶进夜色。',{mate:[-4,3.6],pilot:[-1.15,3.7],you:[.65,3.7]}],
    ],
  ];
  const options=['立下春潮之约','追问潮图的下落'];
  let pages,index,auto=false,wide=false,elapsed,ready,branch;
  const label=$('#label'),nav=$('nav'),vec=new T.Vector3(),center=new T.Vector3();
  function button(text,fn){
    const b=document.createElement('button');b.textContent=text;b.onclick=fn;nav.append(b);
  }
  function play(i){
    index=i;elapsed=0;ready=false;
    const [speaker,line,marks={},to]=pages[i];
    for(const [id,a] of Object.entries(cast)){
      a.dest=marks[id]||[a.root.position.x,a.root.position.z];
      a.look=id===speaker?(to||(id==='you'?'pilot':'you')):(speaker||'you');
      if(marks[id])a.seat=false;
    }
    $('#name').textContent=cast[speaker]?.name||'风灯渡';
    $('#line').textContent=line;
    $('#count').textContent=branch!==null&&i===pages.length-1?'终幕 · '+['春潮之约','并舟夜航'][branch]:
        i===intro.length-1?'轮到你了':('第 '+(i+1)+' / '+(intro.length+routes[0].length)+' 幕');
    nav.replaceChildren();
    if(i===intro.length-1){
      options.forEach((text,k)=>button(text,()=>{
        branch=k;pages=intro.concat(routes[k]);play(i+1);
      }));
    }else if(i===pages.length-1)button('再演一次',reset);
    else button('下一幕  ›',()=>play(i+1));
    for(const b of nav.children)b.disabled=true;
  }
  function reset(){
    pages=intro;branch=null;
    for(const a of Object.values(cast)){
      const [x,z]=a.home;
      a.seat=z< -3;
      a.root.position.set(x,a.seat?.26:0,z);
      a.root.rotation.y=Math.atan2(-x,-z);
      a.phase=0;
    }
    play(0);
  }
  $('#reset').onclick=reset;
  $('#auto').onclick=e=>{auto=!auto;e.target.textContent=auto?'手动':'自动'};
  $('#wide').onclick=e=>{wide=!wide;e.target.textContent=wide?'跟拍':'全景'};
  function advance(){
    if(ready&&nav.children.length===1&&index<pages.length-1)play(index+1);
  }
  renderer.domElement.onclick=advance;
  addEventListener('keydown',e=>{
    if(e.code==='Space'&&!e.repeat&&e.target.tagName!=='BUTTON'){e.preventDefault();advance()}
  });
  const clock=new T.Clock();
  function resize(){
    renderer.setSize(innerWidth,innerHeight);
    cam.aspect=innerWidth/innerHeight;
    cam.updateProjectionMatrix();
  }
  addEventListener('resize',resize);
  resize();reset();
  let distance=17;
  function frame(){
    const dt=Math.min(.05,clock.getDelta()),t=clock.elapsedTime;
    elapsed+=dt;
    const speaker=cast[pages[index][0]];
    let walking=false;
    for(const a of Object.values(cast)){
      const p=a.root.position;
      const dx=a.dest[0]-p.x,dz=a.dest[1]-p.z,gap=Math.hypot(dx,dz);
      const moving=gap>.001,step=Math.min(dt*2.05,gap);
      if(moving){
        walking=true;p.x+=dx*step/gap;p.z+=dz*step/gap;
        a.phase+=step*6.4;
      }
      const other=cast[a.look].root.position;
      const angle=moving?Math.atan2(dx,dz):Math.atan2(other.x-p.x,other.z-p.z);
      const delta=angle-a.root.rotation.y;
      if(other!==p||moving)a.root.rotation.y+=Math.atan2(Math.sin(delta),Math.cos(delta))*Math.min(1,dt*9);
      const swing=moving?Math.sin(a.phase)*.54:0;
      const speaking=a===speaker&&elapsed<3.3;
      a.body.position.y=(a.seat?-.17:0)+Math.abs(swing)*.084+Math.sin(t*2.55+p.x)*.012;
      a.head.rotation.x=speaking?.09*Math.sin(t*6):0;
      a.mouth.scale.y=speaking?.012+Math.abs(Math.sin(t*13))*.027:.01;
      for(let j=0;j<2;j++){
        const side=j?1:-1;
        a.legs[j].rotation.x=a.seat?-1.12:side*swing;
        a.arms[j].rotation.z=side*.18;
        a.arms[j].rotation.x= -side*swing-(speaking&&j===1?.93*Math.sin(Math.min(Math.PI,elapsed*1.6)):0);
      }
    }
    if(!ready&&!walking&&elapsed>.38){
      ready=true;for(const b of nav.children)b.disabled=false;
    }
    if(auto&&elapsed>Math.max(3.6,pages[index][1].length*.135))advance();
    const follow=speaker&&!wide;
    vec.set(0,.1,0);
    if(follow){
      const p=speaker.root.position;
      vec.set(p.x*.69,.56,p.z*.65);
    }
    const smooth=1-Math.exp(-dt*4.4);
    center.lerp(vec,smooth);
    distance+=((follow?Math.max(8.2,8/cam.aspect):Math.max(14,17.5/cam.aspect))-distance)*smooth;
    cam.position.copy(center).add(vec.set(.22,.54,.815).multiplyScalar(distance));
    cam.lookAt(center);
    cam.setViewOffset(innerWidth,innerHeight,0,innerHeight*.077,innerWidth,innerHeight);
    if(speaker){
      vec.copy(speaker.root.position);vec.y+=2.23;vec.project(cam);
      label.textContent=speaker.name;
      label.style.left=(vec.x+1)*50+'%';label.style.top=(1-vec.y)*50+'%';
    }
    label.hidden=!speaker;
    renderer.render(scene,cam);
    requestAnimationFrame(frame);
  }
  frame();
})();
