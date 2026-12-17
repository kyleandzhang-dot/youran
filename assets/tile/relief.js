/* Meter-scale relief recipes. Coordinates use the source image's top-left origin. */
const Relief = (() => {
  let active=null, overlay=null, group=null, baseMap=null, display='plan'
  const example={"type":"relief","name":"京东大学 · 比例地形","mapSize":[440,440],"characterHeight":1.7,"spawn":[500,562],"terrain":[{"kind":"hill","center":[43,40],"radius":[155,132],"height":16},{"kind":"hill","center":[965,25],"radius":[142,145],"height":12},{"kind":"hill","center":[46,944],"radius":[135,132],"height":9},{"kind":"hill","center":[953,942],"radius":[150,123],"height":13},{"kind":"hill","center":[390,793],"radius":[75,138],"height":4},{"kind":"grass","polygon":[[397,162],[603,162],[603,275],[397,275]],"height":0,"blend":3},{"kind":"grass","polygon":[[352,387],[646,387],[646,604],[352,604]],"height":0,"blend":3},{"kind":"paving","polygon":[[523,492],[522,499],[518,506],[514,510],[506,514],[499,515],[492,514],[485,510],[480,506],[476,499],[475,492],[476,485],[480,478],[485,474],[492,470],[499,469],[506,470],[514,474],[518,478],[522,485]]},{"kind":"paving","polygon":[[440,608],[556,608],[556,664],[522,682],[474,682],[440,663]]},{"kind":"track","polygon":[[77,603],[86,566],[108,537],[145,515],[185,506],[228,511],[261,528],[283,556],[293,592],[293,744],[284,777],[264,807],[231,829],[195,837],[155,833],[121,818],[95,793],[77,750]],"height":0,"blend":3},{"kind":"grass","polygon":[[123,554],[259,554],[259,793],[123,793]],"height":0,"blend":3},{"kind":"water","polygon":[[604,766],[622,734],[658,713],[694,700],[699,683],[734,679],[754,672],[784,681],[821,656],[846,652],[852,626],[838,593],[858,569],[870,542],[889,545],[905,560],[926,566],[932,585],[929,606],[942,624],[936,644],[910,654],[909,674],[925,681],[921,701],[911,715],[919,740],[902,762],[870,775],[845,807],[811,819],[788,839],[752,841],[723,826],[714,804],[679,781],[640,792],[620,785]],"depth":3,"blend":5},{"kind":"forest","polygon":[[826,755],[844,727],[866,726],[880,750],[872,766],[846,774]],"height":1,"blend":2},{"kind":"forest","polygon":[[356,696],[435,691],[435,881],[383,903],[300,878],[331,790]]},{"kind":"forest","polygon":[[0,0],[443,0],[398,33],[307,44],[197,116],[120,125],[0,234]]},{"kind":"forest","polygon":[[559,0],[1000,0],[1000,234],[925,163],[852,155],[774,112],[684,43],[596,39]]}],"roads":[{"path":[[470,936],[421,936],[344,904],[214,877],[141,870],[95,842],[39,760],[32,722],[33,612],[59,523],[32,460],[32,415],[53,345],[30,247],[43,216],[109,147],[139,134],[191,132],[232,112],[308,57],[348,45],[415,45],[490,16],[516,17],[585,48],[668,49],[711,69],[762,120],[841,163],[912,169],[947,201],[970,293],[941,370],[951,449],[927,511],[936,551],[976,628],[979,683],[954,759],[914,809],[778,881],[730,896],[640,907],[578,936],[527,936]],"width":5.9,"kind":"road"},{"path":[[480,1000],[480,670]],"width":8.8,"kind":"road"},{"path":[[516,1000],[516,670]],"width":8.8,"kind":"road"},{"path":[[499,360],[499,619]],"width":4.9,"kind":"path"},{"path":[[289,492],[498,492],[716,492]],"width":4.9,"kind":"path"},{"path":[[348,383],[652,383],[652,610],[348,610],[348,383]],"width":4.2,"kind":"path"},{"path":[[285,336],[454,336],[544,336],[712,336],[931,343]],"width":4.2,"kind":"path"},{"path":[[289,175],[289,421],[289,491],[195,472],[117,487],[58,524]],"width":4.2,"kind":"path"},{"path":[[758,120],[716,157],[711,208],[711,490],[778,496],[830,477],[922,481]],"width":4.2,"kind":"path"},{"path":[[499,167],[499,279]],"width":4.2,"kind":"path"},{"path":[[431,226],[565,226]],"width":3.5,"kind":"path"},{"path":[[79,306],[177,326],[246,315],[287,335]],"width":3.8,"kind":"path"},{"path":[[714,541],[677,577],[676,644],[632,676],[588,717],[577,793],[603,825],[688,831],[763,857],[858,815],[924,758],[920,705],[947,636],[927,567],[896,531],[859,529],[800,545],[714,541]],"width":3.5,"kind":"path"},{"path":[[275,887],[308,802],[348,736],[353,647],[322,612],[325,490]],"width":3.1,"kind":"path"},{"path":[[177,260],[177,470]],"width":3,"kind":"path"},{"path":[[828,303],[828,478]],"width":3,"kind":"path"},{"path":[[499,309],[499,370]],"width":3,"kind":"path"},{"path":[[761,609],[761,642],[705,642],[675,636]],"width":3,"kind":"path"},{"path":[[711,490],[714,541]],"width":3,"kind":"path"}],"buildings":[{"name":"主楼北翼","polygon":[[389,69],[609,69],[609,130],[389,130]],"height":18},{"name":"主楼西翼","polygon":[[318,69],[389,69],[389,292],[318,292]],"height":18},{"name":"主楼东翼","polygon":[[609,69],[681,69],[681,292],[609,292]],"height":18},{"name":"内院南廊","polygon":[[389,281],[609,281],[609,309],[389,309]],"height":7.2},{"name":"西北宿舍楼","polygon":[[81,215],[260,215],[260,260],[81,260]],"height":18},{"name":"西南宿舍楼","polygon":[[81,356],[260,356],[260,403],[81,403]],"height":18},{"name":"东北教学楼","polygon":[[737,199],[923,199],[923,303],[737,303]],"height":14.4},{"name":"东侧实验楼","polygon":[[749,368],[923,368],[923,439],[749,439]],"height":10.8},{"name":"湖畔阅览楼","polygon":[[720,557],[804,557],[804,609],[720,609]],"height":10.8},{"name":"西门房","polygon":[[407,888],[453,888],[453,904],[407,904]],"height":3.6},{"name":"东门房","polygon":[[544,888],[589,888],[589,904],[544,904]],"height":3.6}]}
  const palette={land:'#e2e3da',grass:'#bbceb3',forest:'#94b19b',track:'#d6a78e',paving:'#f7f3e8',road:'#a5adb1',path:'#fffdf5',water:'#c3dce0'}
  function validate(raw){
    const error=s=>{throw Error('地形 JSON · '+s)}
    const check=(v,n,lo,hi)=>{if(!Number.isFinite(v)||v<lo||v>hi)error(n+' 需要 '+lo+' 到 '+hi+' 的数字');return v}
    function pair(p,n,lo,hi){
      if(!Array.isArray(p)||p.length!==2)error(n+' 应为两个数')
      return p.map(v=>check(v,n,lo,hi))
    }
    const [w,d]=pair(raw.mapSize,'mapSize（米）',20,4000)
    if(Math.max(w/d,d/w)>4)error('长宽比不能超过 4:1')
    const unit=128/Math.max(w,d), W=w*unit,D=d*unit
    const actor=check(raw.characterHeight??1.7,'characterHeight',.5,3)
    const point=(p,n)=>pair(p,n,0,1000).map((v,j)=>(v/1000-.5)*(j?D:W))
    let count=0
    const list=k=>{
      const a=raw[k]??[]
      if(!Array.isArray(a)||a.length>256)error(k+' 需要数组，最多 256 项')
      return a
    }
    function vertices(a,n,closed=true){
      if(!Array.isArray(a)||a.length<(closed?3:2))error(n+' 顶点不足')
      count+=a.length;if(count>4096)error('总顶点数不能超过 4096')
      let p=a.map(v=>point(v,n)).filter((v,i,arr)=>!i||v[0]!==arr[i-1][0]||v[1]!==arr[i-1][1])
      if(closed&&p.length&&p[0][0]===p.at(-1)[0]&&p[0][1]===p.at(-1)[1])p.pop()
      if(p.length<(closed?3:2)||closed&&Math.abs(p.reduce((s,[x,z],i)=>{let q=p[(i+1)%p.length];return s+x*q[1]-z*q[0]},0))<.00001)error(n+' 轮廓面积为零或顶点重复')
      return p
    }
    const meters=(v,n)=>check(v,n,-12/unit,48/unit)*unit
    const terrain=list('terrain').map((t,i)=>{
      let n='terrain['+i+']'
      if(!t||!['hill','flat','grass','forest','track','paving','water','slope'].includes(t.kind))error(n+' 的 kind 无效')
      if(t.kind==='hill')return {kind:t.kind,c:point(t.center,n),r:pair(t.radius,n,.1,4000).map(v=>v*unit),h:meters(t.height,n)}
      let a={kind:t.kind,p:vertices(t.polygon,n),blend:check(t.blend??0,n,0,4000)*unit}
      if(t.kind==='water')a.h=-unit-check(t.depth??2,n,.1,12/unit)*unit
      else if(t.kind==='slope'){
        a.start=point(t.from,n);a.end=point(t.to,n)
        if(a.start.join()===a.end.join())error(n+' 坡道起终点不能相同')
        a.h=meters(t.startHeight,n);a.top=meters(t.endHeight,n)
      }else if(t.height!==undefined||t.kind==='flat')a.h=meters(t.height??0,n)
      return a
    })
    const roads=list('roads').map((r,i)=>{
      let n='roads['+i+']'
      if(!r||!['road','path'].includes(r.kind??'road'))error(n+' 类型须为 road 或 path')
      return {p:vertices(r.path,n,false),width:check(r.width,n,.1,Math.max(w,d))*unit,kind:r.kind||'road'}
    })
    const buildings=list('buildings').map((b,i)=>{
      let n='buildings['+i+']'
      return {p:vertices(b?.polygon,n),h:check(b.height,n,.1,160/unit)*unit}
    })
    if(!terrain.length&&!roads.length&&!buildings.length)error('至少提供一个区域、道路或建筑')
    return {w,d,W,D,unit,actor,terrain,roads,buildings,spawn:point(raw.spawn??[500,500],'spawn'),name:String(raw.name||'比例地形').slice(0,22)}
  }
  function inside(p,x,z){
    let hit=false
    for(let i=0,j=p.length-1;i<p.length;j=i++){
      const [a,b]=p[j],[u,v]=p[i]
      if((b>z)!==(v>z)&&x<a+(z-b)*(u-a)/(v-b))hit=!hit
    }
    return hit
  }
  const saturate=v=>Math.max(0,Math.min(1,v))
  function project(x,z,[a,b],[u,v]){
    return saturate(((x-a)*(u-a)+(z-b)*(v-b))/((u-a)**2+(v-b)**2||1))
  }
  function distance(p,x,z){
    let min2=Infinity
    for(let i=0,j=p.length-1;i<p.length;j=i++){
      const [a,b]=p[j],[u,v]=p[i],t=project(x,z,p[j],p[i])
      min2=Math.min(min2,(x-a-t*(u-a))**2+(z-b-t*(v-b))**2)
    }
    return Math.sqrt(min2)
  }
  function grid(plan){
    const {W,D,unit}=plan,heights=new Float32Array(M),datum=unit
    for(const t of plan.terrain){
      if(t.h===undefined)continue
      const xs=t.p?.map(p=>p[0]),zs=t.p?.map(p=>p[1])
      const bounds=xs?[Math.min(...xs)-t.blend,Math.max(...xs)+t.blend,Math.min(...zs)-t.blend,Math.max(...zs)+t.blend]:null
      for(let i=0;i<M;i++){
        const x=(i%L/N-.5)*W,z=(Math.floor(i/L)/N-.5)*D
        if(!bounds){
          const v=saturate(1-((x-t.c[0])/t.r[0])**2-((z-t.c[1])/t.r[1])**2)
          heights[i]+=t.h*v*v
          continue
        }
        if(x<bounds[0]||x>bounds[1]||z<bounds[2]||z>bounds[3])continue
        const within=inside(t.p,x,z)
        if(!within&&!t.blend)continue
        let f=within?1:1-saturate(distance(t.p,x,z)/t.blend)
        f=f*f*(3-2*f)
        const target=t.kind==='slope'?t.h+(t.top-t.h)*project(x,z,t.start,t.end):t.h
        heights[i]+=(target-heights[i])*f
      }
    }
    const water=plan.terrain.some(t=>t.kind==='water')
    for(let i=0;i<M;i++){
      // Flat land is one metre above the common water plane.
      let y=heights[i]+datum
      if(y< -12||y>59)throw Error('起伏叠加超过网格高度范围，请降低高度或扩大地图')
      heights[i]=y
    }
    return {heights,sea:water?0:-12}
  }
  function make(raw){
    const plan=validate(raw),{heights,sea}=grid(plan)
    const aspect=Math.max(.25,(innerWidth-($('panel').hidden?0:282))/innerHeight)
    const span=Math.max((plan.W+.13*plan.D)/aspect,.78*(plan.D+.13*plan.W))*1.23
    let spawn=plan.spawn
    const free=([x,z])=>!plan.buildings.some(b=>inside(b.p,x,z))&&heights[Math.round((x/plan.W+.5)*N)+L*Math.round((z/plan.D+.5)*N)]>sea
    if(!free(spawn)){
      spawn=plan.roads.flatMap(r=>r.p).find(p=>free(p)&&Math.abs(p[0])<plan.W*.4&&Math.abs(p[1])<plan.D*.4)
      for(let i=0;!spawn&&i<400;i++){const p=[(i%20-10)*plan.W/22,(Math.floor(i/20)-10)*plan.D/22];if(free(p))spawn=p}
      if(!spawn)throw Error('没有找到可站立的出生点')
    }
    const a={tile:1,recipe:raw,scenery:true,seed:1876,sea,kind:1,rockSolid:false,city:false,assets:[],placed:[],library:[],builds:[],terrainMap:null,cameraMode:2,viewData:[-.13,.87,span,0,plan.unit,0,0],actorAt:spawn,light:[0,295,39,76,0],density:0,weather:[2,0,0,0],climate:[0,0],H:heights,P:new Uint8Array(M)}
    keepScene();appendScene(plan.name,a);visit(trail.list.length-1,0)
    traveller.visible=true;$('actor').classList.add('on');tab(0);moveActor(0)
  }
  function renderMap(plan,white){
    const c=document.createElement('canvas'),ctx=c.getContext('2d')
    c.width=Math.round(plan.W*12);c.height=Math.round(plan.D*12)
    ctx.scale(12,12);ctx.translate(plan.W/2,plan.D/2)
    ctx.fillStyle=white?'#e8e7e1':palette.land
    ctx.fillRect(-plan.W/2,-plan.D/2,plan.W,plan.D)
    const trace=p=>{ctx.beginPath();for(const v of p)ctx.lineTo(...v)}
    for(const t of plan.terrain){
      if(!t.p||!palette[t.kind])continue
      trace(t.p);ctx.closePath()
      ctx.fillStyle=white?({forest:'#d7d7d3',grass:'#deded9',track:'#cccbc6',paving:'#faf9f6'}[t.kind]||'#e6e5e0'):palette[t.kind]
      ctx.fill()
    }
    ctx.lineJoin=ctx.lineCap='round'
    for(const road of plan.roads){
      trace(road.p);ctx.lineWidth=road.width
      ctx.strokeStyle=white?(road.kind==='road'?'#c4c4bf':'#fff'):palette[road.kind];ctx.stroke()
    }
    return c
  }
  function clear(){
    if(!active)return
    group.removeFromParent()
    for(const m of group.children)m.geometry.dispose()
    group.userData.wall.dispose();group.userData.roof.dispose()
    group=active=baseMap=overlay=null
    traveller.scale.setScalar(1);walkCam.near=.21;walkCam.updateProjectionMatrix()
    $('reliefTools').hidden=true
  }
  function mount(raw,img,style){
    active=validate(raw);currentRecipe=raw
    const p=active
    shape(false,1,[p.W/2,p.D/2])
    traveller.scale.setScalar(p.actor*p.unit/9.53)
    walkCam.near=Math.min(.21,p.unit*.08);walkCam.updateProjectionMatrix();headY=null
    group=new T.Group();S.add(group)
    const wall=group.userData.wall=new T.MeshStandardMaterial({color:0xd6d5cc,roughness:1})
    const roof=group.userData.roof=new T.MeshStandardMaterial({color:0xfffdf5,roughness:1})
    for(const b of p.buildings){
      const outline=new T.Shape(b.p.map(([x,z])=>new T.Vector2(x,-z)))
      const geo=new T.ExtrudeGeometry(outline,{depth:b.h,bevelEnabled:false})
      geo.rotateX(-Math.PI/2)
      const {position,uv}=geo.attributes
      for(let j=0;j<position.count;j++)uv.setXY(j,position.getX(j)/p.W+.5,position.getZ(j)/p.D+.5)
      const m=new T.Mesh(geo,[roof,wall]);m.castShadow=m.receiveShadow=true
      group.add(m)
    }
    overlay=img||null
    $('reliefTools').hidden=false
    $('reliefReadout').textContent=p.w+' × '+p.d+' 米 · 角色 '+p.actor+' 米 · '+p.buildings.length+' 个体块'
    apply(style||'plan')
  }
  function align(){
    if(!active)return
    active.buildings.forEach((b,i)=>{
      let lo=Infinity,hi=-Infinity
      for(let j=0;j<b.p.length;j++){
        let [x,z]=b.p[j],[u,v]=b.p[(j+1)%b.p.length]
        for(let k=0;k<8;k++){
          const y=terrainY(x+(u-x)*k/8,z+(v-z)*k/8)
          lo=Math.min(lo,y);hi=Math.max(hi,y)
        }
      }
      let m=group.children[i]
      m.position.y=lo-.004;m.scale.y=1+(hi-lo+.004)/b.h
    })
    R.shadowMap.needsUpdate=true
  }
  function apply(style){
    if(!active)return
    display=style==='photo'&&overlay?'photo':style==='white'?'white':'plan'
    $('undo').disabled=!past.length;$('redo').disabled=!future.length
    $('reliefStyle').value=display
    $('reliefPhoto').disabled=!overlay
    const photo=display==='photo'
    if(!photo)baseMap=renderMap(active,display==='white')
    fullTex.dispose();fullTex.image=photo?overlay:baseMap;fullTex.needsUpdate=true;mapFlag.value=1
    const roof=group.userData.roof
    roof.map=photo?fullTex:null;roof.needsUpdate=true
    $('reliefOpacityHint').textContent=overlay?'已绑定贴图，可切换显示。保存工程会包含图片。':'普通俯视图贴到地面和屋顶，保留已有高度。'
  }
  function toolbar(){
    const instruction="请读我附上的垂直俯视图，输出一份能被悠然（山屿）编辑器直接导入的地形 JSON。只输出一个合法 JSON 对象，不要 Markdown、注释、图片数据、程序或解释。目标是可贴图的地形和比例白模。请保留原图方向和构图，不裁剪，不补画画面以外的景物。\n\n优先采用我提供的地图实际宽高、比例尺和角色身高。没有比例尺时，根据画面中可靠的已知尺寸估算一次地图宽度，按原图长宽比算地图高度。把估算依据写在 notes 字符串里，明确哪些是猜测。单张图无法确定高程，普通地面按 0 米，缺乏依据时尽量保持平坦。不要将树冠、阴影、屋顶的亮度当作地面高度。\n\n格式示例（仅展示写法，请用本图数据替换）\n{\"type\":\"relief\",\"name\":\"地形示例\",\"mapSize\":[400,300],\"characterHeight\":1.7,\"spawn\":[500,860],\"notes\":\"比例和楼高为估算\",\"terrain\":[{\"kind\":\"hill\",\"center\":[140,120],\"radius\":[65,42],\"height\":9},{\"kind\":\"grass\",\"polygon\":[[300,420],[650,420],[650,600],[300,600]],\"height\":0,\"blend\":3},{\"kind\":\"slope\",\"polygon\":[[130,250],[250,250],[250,450],[130,450]],\"from\":[190,250],\"to\":[190,450],\"startHeight\":7,\"endHeight\":0,\"blend\":4},{\"kind\":\"water\",\"polygon\":[[720,650],[880,700],[825,835],[715,780]],\"depth\":2,\"blend\":3}],\"roads\":[{\"kind\":\"path\",\"width\":3,\"path\":[[500,950],[500,600],[460,400]]}],\"buildings\":[{\"name\":\"教学楼\",\"polygon\":[[330,100],[670,100],[670,250],[330,250]],\"height\":15}]}\n\n约定\n1. type 必须是 relief。mapSize 为 [实际宽度米,实际纵深米]，每边 20 至 4000 米，长宽比在 1:4 至 4:1 之间。characterHeight 默认 1.7 米。spawn 选可走的路面，远离建筑、水面和边缘。\n2. 左上 [0,0]、右下 [1000,1000]。横纵轴各自归一化，横坐标为像素 x 除以图宽再乘 1000，纵坐标为像素 y 除以图高再乘 1000。所有点都遵循此规则。其余长度、高度、宽度和半径都用米。\n3. terrain 按顺序处理，先大地形再局部整平，后写水体。hill 用 center 和椭圆半径 radius（沿 x 和 y，单位米），height 叠加起伏，可为负。flat、grass、forest、paving、track 用 polygon，height 是相对于地面零点的目标高度。后四种省略 height 可只分区。slope 用 polygon、from、to、startHeight、endHeight。water 用 polygon 和正数 depth，统一水面在 -1 米。blend 为边界外过渡宽度米，建议 1 至 3 个地形网格。地形网格每轴 224 格。所有高度起伏宜低于地图长边的 25%，下陷宜低于长边的 8%。\n4. roads 中 road 为车道、path 为步道，path 是至少 2 点的中心折线，width 为全宽（米）。连接处对齐，弯道增加采样点。道路贴合坡面。为保留路网，只记录中心线，不为每条路重复画面。\n5. buildings 是可选的简化立体块，height 为正数米。估算楼高时可按每层 3.3 米。以建筑占地为准，保留朝向。中空内院拆为几块，避免封住空地。若只要地面则 buildings 给空数组。绿地林地只画分区，不要逐棵生成树。\n6. polygon 是按边界顺序排列的至少 3 个非共线点，不自交，不重复首点。三个数组各最多 256 项，折线和多边形总计最多 4096 个点。优先保留主要地形、道路和建筑，省略零碎细节。文件控制在 64 KB 内。\r\n"
    $('reliefPrompt').onclick=async()=>{
      try{await navigator.clipboard.writeText(instruction);$('recipeError').textContent='已复制提示词，和俯视图一起发送给视觉模型即可。'}
      catch{const field=$('reliefPromptText');field.hidden=false;field.value=instruction;field.select();$('recipeError').textContent='请复制上方选中的提示词。'}
    }
    $('reliefExample').onclick=()=>displayRecipe(example)
    $('reliefStyle').onchange=e=>{mark();apply(e.target.value)}
    $('reliefPick').onclick=()=>$('reliefFile').click()
    $('reliefFile').onchange=async e=>{
      const f=e.target.files[0],p=active;e.target.value=''
      if(!f||!p)return
      try{
        if(!['image/png','image/jpeg','image/webp'].includes(f.type))throw Error('请选择 PNG、JPG 或 WebP')
        const url=await new Promise((ok,no)=>{const r=new FileReader();r.onload=()=>ok(r.result);r.onerror=no;r.readAsDataURL(f)})
        const img=await decode(url)
        if(p!==active)return
        mark();overlay=img;apply('photo')
        msg(Math.abs(img.width/img.height/(p.w/p.d)-1)>.025?'图片长宽比与地图不同，已按边界拉伸':'已贴合地形 · 保留高度')
      }catch(err){msg(err.message||'图片读取失败')}
    }
    $('reliefFocus').onclick=()=>{
      if(!active)return
      traveller.visible=true;$('actor').classList.add('on')
      changeCamera(2);dist=Math.max(9,active.unit*23)
      target.set(px,terrainY(px,pz)+active.unit,pz);pitch=.46;yaw=0;view()
    }
    $('reliefSave').onclick=()=>{if(active)download(JSON.stringify(currentRecipe,null,2),'-relief.json')}
  }
  async function hydrateImage(a){
    if(!a.reliefImage)return
    if(typeof a.reliefImage!=='string'||!/^data:image\/(png|jpeg|webp);base64,/i.test(a.reliefImage))throw Error('贴图格式不支持')
    a.reliefImage=await decode(a.reliefImage)
  }
  return {validate,make,clear,mount,align,toolbar,hydrateImage,
    get plan(){return active},
    snapshot:()=>active?{reliefImage:overlay,reliefStyle:display}:{},
    blocked:(x,z)=>active?.buildings.some(t=>inside(t.p,x,z))||false}
})()
