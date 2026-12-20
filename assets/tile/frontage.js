// Scene assets use coordinates on the unbent world. The camera bends only
// the final render, so art, entrances and collision stay registered.
window.YoranFrontage = (() => {
  // Only old two-sided street layouts need new slots. Keep the original
  // array order for door indices and never mutate the saved scene package.
  function upperRow(buildings){
    const lower=b=>b.facing==='N'||b.rotation===2||b.v>=.5;
    if(!buildings.some(lower))return buildings;
    const sorted=[...buildings].sort((a,b)=>a.u-b.u);
    const slot=.9/sorted.length;
    return buildings.map(b=>{
      const index=sorted.indexOf(b),center=.05+slot*(index+.5);
      const width=Math.min(slot*.88,b.width);
      const slack=(slot-width)*.5;
      const u=lower(b)?center:Math.max(center-slack,Math.min(center+slack,b.u));
      const v=lower(b) ? .19 : Math.min(.25,Math.max(.15,b.v));
      return {...b,u,v,width,facing:'S',rotation:0,edge:'top',
        placement:{left:u-width/2,top:v-.1,width,depth:.1}};
    });
  }

  function streetDepth(width,reserved){
    // Preserve the doorway baseline and limit the roof visible from above.
    return Math.min(reserved,7,100*2.5/width);
  }

  function apronSize(shop){
    const clearance=Math.abs(shop.z)-3;
    return {width:shop.w*1.12,depth:Math.min(16,shop.w*.47,Math.max(6,clearance))};
  }

  function surface(w,h){
    const c=document.createElement('canvas');
    c.width=w;c.height=h;
    return c.getContext('2d',{willReadFrequently:true});
  }

  // Some generators leave a pale, cool cast shadow at the lower side
  // margins. Limit the cleanup to edge-connected pixels outside the door.
  function clearMarginShadow({data,width:w,height:h}){
    for(let y=Math.floor(h*.6);y<h;y++){
      for(const step of [1,-1]){
        for(let x=step===1?0:w-1;Math.abs(x-w/2)>w*.26;x+=step){
          const k=4*(y*w+x),r=data[k],g=data[k+1],b=data[k+2];
          const shadow=b>g&&g>=r&&b-r<50&&r>85;
          if(!shadow&&(Math.min(r,g,b)<195||Math.max(r,g,b)-Math.min(r,g,b)>9))break;
          data[k]=data[k+1]=data[k+2]=255;
        }
      }
    }
  }

  // Look for a continuous threshold above the apron. Reject weak seams and
  // vertical details crossing the proposed cut instead of slicing a fixture.
  function split(image){
    const w=image.width,h=image.height;
    if(w<96||h<96)return null;
    const pixels=image.getContext('2d').getImageData(0,0,w,h).data;
    const brightness=(x,y)=>{
      const k=4*(y*w+x);
      return (pixels[k]+2*pixels[k+1]+pixels[k+2])/4;
    };
    const lo=Math.floor(w*.22),hi=w-lo;
    let cut=0,best=0;
    for(let y=Math.floor(h*.83);y<h*.94;y++){
      let edge=0,solid=0;
      for(let x=lo;x<hi;x+=2){
        if(pixels[4*(y*w+x)+3]<180)continue;
        edge+=Math.min(55,Math.abs(brightness(x,y+2)-brightness(x,y-2)));
        solid++;
      }
      if(solid<(hi-lo)*.45)continue;
      const score=edge/solid*(1-2*Math.abs(y/h-.89));
      if(score>best){best=score;cut=y}
    }
    if(best<10||!cut)return null;
    const start=cut+3,end=Math.floor(h*.963);
    if(end-start<6)return null;
    let left=w,right=0;
    for(let x=0;x<w;x++){
      let count=0;
      for(let y=0;y<cut;y+=3)if(pixels[(y*w+x)*4+3]>128)count++;
      if(count>h*.032){left=Math.min(left,x);right=x}
    }
    if(right-left<w*.52)return null;
    const face=surface(right-left+1,cut);
    face.drawImage(image,-left,0);
    const apron=surface(384,96);
    // Exclude the flared corners but retain the full paving pattern.
    const inset=Math.round((right-left)*.08);
    apron.drawImage(image,left+inset,start,right-left-2*inset,end-start,0,0,384,96);
    return {face:face.canvas,apron:apron.canvas,cut};
  }

  // Bake only the blends once. One extra texture lookup for the entire
  // street, before the normal ground lighting, weather and shadow passes.
  function blend(T,material,shops,X,Z){
    if(!shops.length)return;
    const ctx=surface(1536,Math.round(1536*Z/X));
    const scale=ctx.canvas.width/(2*X);
    for(const {shop,apron,paving} of shops){
      const size=apronSize(shop);
      if(paving?.span==="narrow")size.width*=.58;
      const w=Math.round(size.width*scale),h=Math.round(size.depth*scale);
      if(w<4||h<4)continue;
      const patch=surface(w,h);
      patch.drawImage(apron,0,0,w,h);
      const frame=patch.getImageData(0,0,w,h);
      for(let j=0;j<h;j++)for(let i=0;i<w;i++){
        const edge=Math.min(i/(.09*w),(w-i-1)/(.09*w),(h-j-1)/(.19*h));
        const a=Math.max(0,Math.min(1,edge+.09*Math.sin(i*.47+j*.31)*Math.sin(i*.14-j*.13)));
        const k=(j*w+i)*4;
        frame.data[k+3]*=a*a*(3-2*a);
      }
      patch.putImageData(frame,0,0);
      ctx.save();
      ctx.translate((shop.x+X)*scale,(shop.z+Z)*scale);
      if(shop.rot===2)ctx.rotate(Math.PI);
      ctx.drawImage(patch.canvas,-w/2,-1);
      ctx.restore();
    }
    const map=new T.CanvasTexture(ctx.canvas);
    map.flipY=false;map.colorSpace=T.SRGBColorSpace;
    const compile=material.onBeforeCompile,key=material.customProgramCacheKey();
    material.customProgramCacheKey=()=>key+'-aprons-v2';
    material.onBeforeCompile=function(sh,r){
      compile.call(this,sh,r);
      sh.uniforms.shopAprons={value:map};
      sh.fragmentShader='uniform sampler2D shopAprons;\n'+sh.fragmentShader.replace('if(tileId>=6.)',`
        vec4 patchColor=texture2D(shopAprons,ground/mapSpan);
        if(tileId< -8.5 && useGround>.5){
          vec3 toned=patchColor.rgb*(1.04+.16*diffuseColor.rgb);
          diffuseColor.rgb=mix(diffuseColor.rgb,toned,patchColor.a);
        }
        if(tileId>=6.)`);
    };
    material.needsUpdate=true;
  }

  // Find whitespace near the nominal thirds, separately for each row.
  function cells(data,w,h){
    const ink=(x,y)=>data[(y*w+x)*4+3]>100;
    function cuts(size,span,occupied){
      const edges=[0];
      for(let k=1;k<3;k++){
        let best=Infinity,cut=0;
        for(let x=Math.floor(size*(k-.22)/3);x<size*(k+.22)/3;x++){
          let score=Math.abs(x-k*size/3)/size;
          for(let i=0;i<span;i++)if(occupied(x,i))score++;
          if(score<best){cut=x;best=score}
        }
        edges.push(cut);
      }
      return [...edges,size];
    }
    const rows=cuts(h,w,(y,x)=>ink(x,y)),result=[];
    for(let j=0;j<3;j++){
      const top=rows[j],bottom=rows[j+1],cols=cuts(w,bottom-top,(x,y)=>ink(x,y+top));
      for(let i=0;i<3;i++){
        let l=w,t=h,r=0,b=0;
        for(let y=top;y<bottom;y++)for(let x=cols[i];x<cols[i+1];x++){
          if(!ink(x,y))continue;
          l=Math.min(l,x);r=Math.max(r,x);t=Math.min(t,y);b=Math.max(b,y);
        }
        const valid=r-l>8&&b-t>12&&l>cols[i]&&t>top&&r<cols[i+1]-1&&b<bottom-1;
        result.push(valid?[l,t,r-l+1,b-t+1]:null);
      }
    }
    return result;
  }

  // Run on individual props or portraits only, never the building facade.
  // Grow near-white islands, requiring a bright, neutral core. Preserve small
  // catchlights, translucent edges and white fabric with substantial shading.
  function clearWhiteIslands({data,width:w,height:h},portrait=false){
    const size=w*h,mask=new Uint8Array(size);
    let candidates=0,opaque=0,changed=false;
    for(let i=0;i<size;i++){
      const k=i*4;
      if(data[k+3]<250)continue;
      opaque++;
      const lo=Math.min(data[k],data[k+1],data[k+2]);
      if(lo<235||Math.max(data[k],data[k+1],data[k+2])-lo>10)continue;
      mask[i]=lo>=249?2:1;
      candidates++;
    }
    if(!candidates||candidates===opaque)return false;
    const queue=new Uint32Array(candidates);
    let end=0;
    function visit(i){
      if(mask[i]===1||mask[i]===2){
        queue[end++]=i;
        mask[i]+=2;
      }
    }
    for(let i=0;i<size;i++){
      if(!mask[i]||mask[i]>2)continue;
      end=0;visit(i);
      let bright=0,border=0;
      for(let j=0;j<end;j++){
        const p=queue[j],x=p%w;
        if(mask[p]===4)bright++;
        if(!x||x===w-1||p<w||p>=size-w)border++;
        if(x)visit(p-1);
        if(x<w-1)visit(p+1);
        if(p>=w)visit(p-w);
        if(p<size-w)visit(p+w);
      }
      if(end<(portrait?9:3)||bright<end*(portrait ? .72 : .35))continue;
      if(portrait&&end>opaque*.08&&border<(w+h)*.5)continue;
      for(let j=0;j<end;j++){
        const k=4*queue[j];
        data[k]=data[k+1]=data[k+2]=data[k+3]=0;
      }
      changed=true;
    }
    return changed;
  }

  // Only clean enclosed whites in declared openings, never across painted walls.
  function cleanFacadeEdges(frame,openings){
    const {width:w,height:h,data}=frame;
    for(const [left,top,right,bottom] of openings){
      for(let y=top;y<bottom;y++)for(let x=left;x<right;x++){
        const k=4*(y*w+x),lo=Math.min(data[k],data[k+1],data[k+2]);
        if(lo>=231&&Math.max(data[k],data[k+1],data[k+2])-lo<14)data[k+3]=0;
      }
    }
    // Remove white mixed into antialiased pixels using a nearby opaque sample.
    const src=data.slice(),stride=4*w;
    for(let y=1;y<h-1;y++)for(let x=1;x<w-1;x++){
      const k=y*stride+4*x;
      if(!src[k+3]||Math.min(src[k],src[k+1],src[k+2])<80)continue;
      if(src[k-1]&&src[k+7]&&src[k-stride+3]&&src[k+stride+3])continue;
      let best=1;
      for(const d of [-stride,stride,-4,4]){
        const j=k+d;
        if(!src[j+3])continue;
        const r=255-src[j],g=255-src[j+1],b=255-src[j+2];
        const norm=r*r+g*g+b*b;
        if(norm<3600)continue;
        const a=((255-src[k])*r+(255-src[k+1])*g+(255-src[k+2])*b)/norm;
        if(a>=best||Math.max(Math.abs(255-src[k]-a*r),Math.abs(255-src[k+1]-a*g),
            Math.abs(255-src[k+2]-a*b))>14)continue;
        best=a;
        data[k]=src[j];data[k+1]=src[j+1];data[k+2]=src[j+2];
      }
      data[k+3]=255*best;
    }
  }

  async function furniture(T,spec,world){
    const sheet=spec.decor;
    if(!sheet?.url||sheet.items?.length!==9)return null;
    const response=await fetch(sheet.url,{credentials:'omit',signal:AbortSignal.timeout?.(10000)});
    if(!response.ok)throw Error('Furniture HTTP '+response.status);
    const url=URL.createObjectURL(await response.blob());
    let image;
    try{image=await decode(url)}finally{URL.revokeObjectURL(url)}
    const w=image.width,h=image.height,ctx=surface(w,h);
    ctx.drawImage(image,0,0);
    const frame=ctx.getImageData(0,0,w,h),result=buildingWhiteMatte(frame,true);
    if(!result.data)return null;
    frame.data.set(result.data);
    const blocks=[],positions=[],uv=[],indices=[];
    const {X,Z,shops,spawn}=world;
    const boxes=cells(frame.data,w,h);
    clearWhiteIslands(frame);
    ctx.putImageData(frame,0,0);
    for(const [i,rect] of boxes.entries()){
      if(!rect)continue;
      const [a,b,width,height]=rect,kind=sheet.items[i].kind;
      const scale=Math.min(({low:5,medium:7,side:6,tall:15}[kind]||5)/height,12/width);
      const half=width*scale/2,radius=half+.6;
      const front=kind==='low'||kind==='side';
      // Only low silhouettes in front. Keep a continuous central walk lane.
      for(let n=0;n<15;n++){
        const x=(((i*7+n*4)%15+1)/16-.5)*X*1.64,z=Z*(front ? .32 : -.34);
        if(Math.abs(x-spawn.x)<radius+3&&Math.abs(z-spawn.z)<5)continue;
        if(shops.some(s=>Math.abs(s.x-x)<s.w*.58+radius&&Math.abs(s.z-z)<s.w*.38+4))continue;
        if(blocks.some(q=>Math.abs(q.x-x)<q.r+radius+1&&Math.abs(q.z-z)<5))continue;
        const y=terrainY(x,z);
        if([-half,0,half].some(dx=>blocked(x+dx,z)||Math.abs(terrainY(x+dx,z)-y)>1||
          (water.visible&&terrainY(x+dx,z)<=sea+.1)))continue;
        const start=positions.length/3,top=y+scale*height;
        positions.push(x-half,y,z,x+half,y,z,x+half,top,z,x-half,top,z);
        const u=a/w,v=1-b/h,u2=(a+width)/w,v2=1-(b+height)/h;
        uv.push(u,v2,u2,v2,u2,v,u,v);
        indices.push(start,start+1,start+2,start,start+2,start+3);
        blocks.push({x,z,r:radius});
        break;
      }
    }
    if(!blocks.length)return null;
    const geo=new T.BufferGeometry(),map=new T.CanvasTexture(ctx.canvas);
    map.colorSpace=T.SRGBColorSpace;
    geo.setAttribute('position',new T.Float32BufferAttribute(positions,3));
    geo.setAttribute('uv',new T.Float32BufferAttribute(uv,2));
    geo.setIndex(indices);geo.computeVertexNormals();
    const group=new T.Mesh(geo,new T.MeshLambertMaterial({map,alphaTest:.42,side:T.DoubleSide}));
    group.castShadow=group.receiveShadow=true;
    return {group,blocked:(x,z)=>blocks.some(q=>Math.abs(q.x-x)<q.r&&Math.abs(q.z-z)<1.6)};
  }
  // Locate separated silhouettes after white removal. Never slice through
  // a continuous facade just to satisfy the requested number of fixtures.
  function detectAtlas({data,width:w,height:h},count){
    function bounds(left,right,top,bottom){
      let x0=right,x1=left,y0=bottom,y1=top,n=0;
      for(let y=top;y<bottom;y++)for(let x=left;x<right;x++){
        if(data[4*(y*w+x)+3]<100)continue;
        x0=Math.min(x0,x);x1=Math.max(x1,x);
        y0=Math.min(y0,y);y1=Math.max(y1,y);n++;
      }
      return n>w*h*.0015?[x0,y0,x1-x0+1,y1-y0+1]:null;
    }
    function gap(vertical,start,end,from,to,ideal){
      let best=Infinity,cut=null,run=0;
      for(let a=Math.ceil(start);a<end;a++){
        let pixels=0;
        for(let b=from;b<to;b++){
          const i=vertical?b*w+a:a*w+b;
          if(data[4*i+3]>=100&&++pixels>1)break;
        }
        run=pixels>1?0:run+1;
        if(run<3)continue;
        const score=Math.abs(a-ideal);
        if(score<best){best=score;cut=a}
      }
      return cut;
    }
    const props=[],whole=bounds(0,w,0,h);
    if(!whole)throw Error('Empty building atlas');
    if(!count)return {face:whole,props};
    const x=gap(true,.44*w,.89*w,0,h,.7*w);
    if(!x)return {face:whole,props};
    let face=bounds(0,x,0,h);
    const side=bounds(x,w,0,h);
    if(!face||!side||face[2]<w*.32||face[3]<h*.2)return {face:whole,props};
    // Duplicate design variants may be stacked in the left column.
    const mid=gap(false,face[1]+face[3]*.3,face[1]+face[3]*.7,0,x,face[1]+face[3]/2);
    if(mid){
      const variants=[bounds(0,x,0,mid),bounds(0,x,mid,h)];
      if(variants.every(r=>r&&r[2]>=face[2]*.7&&r[3]>=h*.16)){
        face=variants.sort((a,b)=>b[2]*b[3]-a[2]*a[3])[0];
      }
    }
    const y=count===2?gap(false,side[1]+side[3]*.16,side[1]+side[3]*.84,x,w,side[1]+side[3]/2):null;
    const boxes=y?[bounds(x,w,0,y),bounds(x,w,y,h)]:[side];
    for(const rect of boxes){
      if(!rect||rect[3]>h*.58||rect[2]<w*.018||rect[3]<h*.05)continue;
      const width=Math.min(.265,.23*rect[2]/rect[3]);
      props.push({rect,width,offset:props.length ? .34:-.34,forward:props.length ? .38:.49});
    }
    return {face,props};
  }

  // Bake paving into the shared terrain texture so lighting and weather
  // remain continuous. Use a stable grain pattern across reloads.
  // A translucent layer over the actual street. Keep the threshold worn
  // and let dust settle towards the sides where fewer people walk.
  function entranceWear(spec){
    if(!spec)return null;
    const ctx=surface(384,160);
    let seed=parseInt(spec.color?.slice(1),16)||123;
    function noise(){seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/4294967296}
    function haze(x,y,rx,ry,color,opacity){
      ctx.save();
      ctx.translate(x,y);
      ctx.scale(rx,ry);
      const g=ctx.createRadialGradient(0,0,0,0,0,1);
      g.addColorStop(0,color);
      g.addColorStop(1,color+'00');
      ctx.globalAlpha=opacity;
      ctx.fillStyle=g;
      ctx.fillRect(-1,-1,2,2);
      ctx.restore();
    }
    haze(192,0,190,36,'#514338',.34);
    for(const side of [-1,1]){
      for(let i=0;i<24;i++){
        const x=192+side*(49+noise()*93);
        haze(x,noise()**2*88,16+noise()*47,10+noise()*32,'#c69858',.075+noise()*.11);
      }
    }
    haze(192,35,82,128,'#dfbe88',.35);
    for(let i=0;i<64;i++){
      const y=noise()*130;
      haze(192+(noise()-.5)*(70+y),y,5+noise()*18,2+noise()*6,'#efdbb6',.09);
    }
    const pixels=ctx.getImageData(0,0,384,160);
    for(let k=3;k<pixels.data.length;k+=4){
      pixels.data[k]=Math.min(124,pixels.data[k]*(.72+.56*noise()));
    }
    ctx.putImageData(pixels,0,0);
    if(spec.tactile){
      ctx.fillStyle='#dbaa46';ctx.fillRect(100,47,184,16);ctx.fillRect(184,63,16,97);
      ctx.fillStyle='#ffe097';for(let i=0;i<3;i++)ctx.fillRect(186+i*5,63,2,97);
    }
    return ctx.canvas;
  }

  function entranceSteps(T,group,shop,spec){
    const width=shop.w*.49,dir=shop.rot===2?-1:1;
    const run=Math.min(1.55,apronSize(shop).depth*.14);
    const rise=Math.min(.32,run*.25),n=spec.steps===2?2:1;
    const material=new T.MeshLambertMaterial({color:/^#[0-9a-f]{6}$/i.test(spec.color)?spec.color:0xaaa599});
    for(let i=0;i<n;i++){
      const height=rise*(n-i),z=shop.z+dir*run*(i+.5);
      const geo=new T.BoxGeometry(width, height+.12,run,16,1,2);
      const pos=geo.attributes.position;
      for(let j=0;j<pos.count;j++){
        const base=terrainY(shop.x+pos.getX(j),z+pos.getZ(j));
        pos.setY(j,base+(pos.getY(j)>0?height:-.12));
      }
      geo.computeVertexNormals();
      const mesh=new T.Mesh(geo,material);
      mesh.position.set(shop.x,0,z);
      mesh.receiveShadow=mesh.castShadow=true;
      group.add(mesh);
    }
    return (x,z)=>{
      const distance=(z-shop.z)*dir;
      return distance>=0&&distance<n*run&&Math.abs(x-shop.x)<=width/2
        ?rise*(n-Math.floor(distance/run)):0;
    };
  }

  // Rectangles are in source pixels. Offsets use facade width and apron depth.
  function readAtlas(image,atlas){
    const {width:w,height:h}=image;
    if(w*h>4194304)throw Error('Oversized shop atlas');
    const source=surface(w,h);
    source.drawImage(image,0,0);
    const frame=source.getImageData(0,0,w,h),matte=buildingWhiteMatte(frame,true);
    if(!matte.data)throw Error(matte.reason);
    frame.data.set(matte.data);
    if(atlas.openings)cleanFacadeEdges(frame,atlas.openings);
    source.putImageData(frame,0,0);
    function crop([x,y,width,height],prop=false){
      if(![x,y,width,height].every(Number.isInteger)||x<0||y<0||width<=0||height<=0||x+width>w||y+height>h)
        throw Error('Invalid shop atlas bounds');
      const ctx=surface(width,height);
      ctx.drawImage(source.canvas,-x,-y);
      if(prop){
        const pixels=ctx.getImageData(0,0,width,height);
        if(clearWhiteIslands(pixels))ctx.putImageData(pixels,0,0);
      }
      return ctx.canvas;
    }
    const paving=atlas.paving;
    if(atlas.auto)atlas=detectAtlas(frame,atlas.count);
    const props=atlas.props.filter(p=>Math.abs(p.offset)<=.55&&p.forward>0&&p.forward<=1&&p.width>0&&p.width<=.5)
      .map(p=>({...p,image:crop(p.rect,true)}));
    return {face:crop(atlas.face),apron:atlas.apron?crop(atlas.apron):entranceWear(paving),paving,props,metadata:matte.metadata};
  }

  function addProps(T,district,fronts){
    const blocks=[],stairs=[];
    district??={group:new T.Group(),generated:true};
    for(const {shop,props,paving} of fronts){
      if(paving?.steps===1||paving?.steps===2)stairs.push(entranceSteps(T,district.group,shop,paving));
      const dir=shop.rot===2?-1:1;
      for(const p of props||[]){
        const w=shop.w*p.width,h=w*p.image.height/p.image.width;
        const x=shop.x+dir*shop.w*p.offset,z=shop.z+dir*apronSize(shop).depth*p.forward;
        const map=new T.CanvasTexture(p.image);
        map.colorSpace=T.SRGBColorSpace;
        const mesh=new T.Mesh(new T.PlaneGeometry(w,h,8,2),
          new T.MeshLambertMaterial({map,alphaTest:.45,side:T.DoubleSide}));
        // A flat sprite depicts upward-facing surfaces too. Let them catch skylight
        // without changing the silhouette, shadow caster or collision footprint.
        const normals=mesh.geometry.attributes.normal;
        for(let i=0;i<normals.count;i++)normals.setXYZ(i,0,.8,.6);
        mesh.position.set(x,terrainY(x,z)+h/2,z);
        mesh.castShadow=mesh.receiveShadow=true;
        district.group.add(mesh);
        blocks.push({x,z,r:w*.5+.4});
      }
    }
    if(stairs.length)district.stepHeight=(x,z)=>{
      for(const sample of stairs){
        const rise=sample(x,z);
        if(rise)return rise;
      }
      return 0;
    };
    if(blocks.length){
      const previous=district.blocked?.bind(district);
      district.blocked=(x,z)=>blocks.some(b=>Math.abs(x-b.x)<b.r&&Math.abs(z-b.z)<1.6)||!!previous?.(x,z);
    }
    return district;
  }
  return {cleanFacadeEdges,clearWhiteIslands,detectAtlas,readAtlas,addProps,upperRow,streetDepth,apronSize,clearMarginShadow,split,blend,cells,furniture};
})();
