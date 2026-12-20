// Paths run from one edge to the other. Offsets and zone coordinates are fractions of the map.
const Wilderness = (() => {
  const example = {
    name:'魔兽山脉 · 青岚谷', seed:3812, size:'1:1',
    terrain:{type:'valley',height:.52,roughness:.64,erosion:.42},
    river:{width:.085,speed:.52},
    road:{width:.068,material:'dirt'},
    vegetation:{bamboo:.28,maple:0,grass:.32,fallenLeaves:.25},
    rocks:{density:.68,size:.39,moss:.48},
    environment:{time:'morning',season:'summer',weather:'clear'},
    landscape:{
      channel:[.54,.43,.46,.55,.49,.40,.46],
      trail:[.7,.62,.59,.67,.71,.57,.59],
      peaks:[[.25,.26,.18,.16,.58],[.48,.17,.15,.22,.86],[.73,.26,.17,.16,.63],[.93,.12,.2,.17,.77]],
      groves:[[.26,.35,.23,.12,12],[.7,.32,.22,.11,14],[.16,.74,.1,.1,5],[.84,.8,.11,.12,6]],
      maxSlope:48
    }
  }
  function parse(input){
    const fail=key=>{throw Error('landscape.'+key+' 参数无效')}
    if(!input || typeof input!=='object'||Array.isArray(input))fail('配置')
    for(const key of Object.keys(input))if(!['channel','trail','peaks','groves','maxSlope'].includes(key))fail(key)
    const fraction=n=>Number.isFinite(n)&&n>=0&&n<=1
    function path(key){
      const a=input[key]
      if(a===undefined)return null
      if(!Array.isArray(a)||a.length<2||a.length>32||!a.every(fraction))fail(key)
      return u=>{
        const t=clamp(u)*(a.length-1),i=min(a.length-2,floor(t))
        return a[i]+(a[i+1]-a[i])*smooth(t-i)
      }
    }
    function zones(key){
      const a=input[key]===undefined?[]:input[key]
      if(!Array.isArray(a)||a.length>16)fail(key)
      for(const z of a){
        if(!Array.isArray(z)||z.length!==5||!z.slice(0,4).every(fraction)||!z[2]||!z[3])fail(key)
        if(key==='peaks'?!fraction(z[4]):!Number.isInteger(z[4])||z[4]<1||z[4]>48)fail(key)
      }
      return a
    }
    const groves=zones('groves'),degrees=input.maxSlope
    if(groves.reduce((sum,z)=>sum+z[4],0)>64)fail('groves 总树数最多 64')
    if(degrees!==undefined&&!(Number.isFinite(degrees)&&degrees>=10&&degrees<=85))fail('maxSlope')
    return {channel:path('channel'),trail:path('trail'),peaks:zones('peaks'),groves,
      grade:degrees===undefined?null:Math.tan(degrees*Math.PI/180)}
  }
  function rise(plan,u,v,detail){
    let h=0
    for(const [x,z,w,d,amp] of plan.peaks){
      const r=hypot((u-x)/w,(v-z)/d)
      if(r<1)h=max(h,amp*(1-smooth(r))*(31+detail*6))
    }
    return h
  }
  function plant(plan,free){
    let id=0
    for(const [x,z,w,d,count] of plan.groves){
      for(let i=0,n=0;i<count*12&&n<count;i++){
        const k=++id,a=hash(k,918)*Math.PI*2,r=Math.sqrt(hash(k,919))
        const u=(x+w*r*cos(a)-.5)*2*X,v=(z+d*r*sin(a)-.5)*2*Z
        if(!free(u,v)||sources.some(b=>hypot(b.x-u,b.z-v)<5.8))continue
        growTree(u,v,.29+hash(k,920)*.24,k+900)
        n++
      }
    }
  }
  function impassable(x,z,grade){
    if(grade===null)return false
    if(terrainY(x,z)<sea-.06)return true
    return hypot(terrainY(x+.5,z)-terrainY(x-.5,z),terrainY(x,z+.5)-terrainY(x,z-.5))>grade
  }
  return {example,parse,rise,plant,impassable}
})()
