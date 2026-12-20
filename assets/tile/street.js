// Street furniture uses the unbent playable plane for collision.
window.AsagayaStreet = (() => {
  // Pixel bounds in the original Z-Image sheet; tight bounds exclude
  // baked drop shadows. World height and footprint are independent of UVs.
  const props={
    bike:    [44,149,271,167,6.6,9,2],
    bench:   [377,165,266,163,6.4,10.5,3],
    lamp:    [824,37,54,298,17,1.6,1.6],
    bin:     [109,421,132,227,5,3,2.6],
    planter: [395,472,243,175,4.8,6,2.5],
    mailbox: [781,413,135,237,7.2,3.6,2],
    vending: [95,733,155,249,11,6.7,3.2],
    sign:    [437,747,158,236,5.4,4,2],
    pole:    [806,716,91,270,24,2,2],
  };

  function atlasTexture(T,image,matte){
    if(!image)return null;
    const canvas=document.createElement('canvas');
    canvas.width=image.width;canvas.height=image.height;
    const ctx=canvas.getContext('2d');
    ctx.drawImage(image,0,0);
    const frame=ctx.getImageData(0,0,canvas.width,canvas.height);
    const result=matte(frame,true);
    if(!result.data)return null;
    const pixels=result.data;
    for(const [name,[x,y,w,h]] of Object.entries(props)){
      // Clear enclosed white holes in spokes, seat slats and sign legs.
      // The vending machine has real white enamel, so keep its interior.
      for(let j=0;j<h;j++)for(let i=0;i<w;i++){
        const k=((y+j)*canvas.width+x+i)*4;
        // The white cabinet blends into this sheet's background at its
        // corners. Preserve the inset face while keeping the feet separate.
        if(name==='vending' && i>=10 && i<w-9 && j>=10 && j<h-23){
          pixels[k+3]=255;
          continue;
        }
        if(!pixels[k+3])continue;
        const low=Math.min(pixels[k],pixels[k+1],pixels[k+2]);
        if(name!=='vending')pixels[k+3]=Math.min(255,Math.max(0,(247-low)*8));
        if(((name==='bench' && j>h*.72) || (name==='bike' && j>h*.93)) && low>126)
          pixels[k+3]=0;
      }
    }
    frame.data.set(pixels);
    ctx.putImageData(frame,0,0);
    const map=new T.CanvasTexture(canvas);
    map.colorSpace=T.SRGBColorSpace;
    return map;
  }

  function create(T,height,shops,image,matte){
    const group=new T.Group(),blocks=[],positions=[],uv=[],indices=[],lamps=[];
    const map=atlasTexture(T,image,matte);
    function place(name,x,z,flip=false){
      if(!map)return;
      const [u,v,w,h,size,width,depth]=props[name];
      const y=height(x,z),half=size*w/h/2,n=positions.length/3;
      const left=(u+(flip?w:0))/map.image.width,right=(u+(flip?0:w))/map.image.width;
      const top=1-v/map.image.height,bottom=1-(v+h)/map.image.height;
      positions.push(x-half,y,z,x+half,y,z,x+half,y+size,z,x-half,y+size,z);
      uv.push(left,bottom,right,bottom,right,top,left,top);
      indices.push(n,n+1,n+2,n,n+2,n+3);
      blocks.push({x,z,w:width/2+.45,d:depth/2+.45});
      if(name==='lamp')lamps.push([x,y+size*.865,z+.1]);
    }
    for(const x of [-99,-40,33,91])place('lamp',x,-21);
    for(const x of [-74,-29,83]){
      place('bench',x,20);place('planter',x-9,20);
    }
    place('bike',-11,21);place('bike',0,22,true);
    place('bin',-20,20);place('mailbox',-30,-22);
    place('vending',-17,-27);place('sign',21,-21);
    for(const [x,z] of [[-36,-36],[57,-33]]){
      // A relocated storefront may now occupy the old utility-pole site.
      const free=[0,8,-8,16,-16,24,-24].map(offset=>x+offset).find(px=>
        shops.every(s=>Math.abs(s.x-px)>s.w/2+3)&&
        blocks.every(b=>Math.abs(b.x-px)>b.w+2||Math.abs(b.z-z)>b.d+3));
      if(free!==undefined)place('pole',free,z);
    }
    for(const shop of shops){
      if(shop.forecourt)continue;
      const sign=shop.rot===2?-1:1;
      const z=shop.z+sign*2.1;
      if(shop.name!=='超市'){place('planter',shop.x-shop.w*.39,z);continue}
      // Keep the grocer's produce stands independent of the decor sheet.
      const crates=new T.InstancedMesh(new T.BoxGeometry(7.3,2.6,3.2),new T.MeshLambertMaterial({color:0xab7449}),2);
      const fruit=new T.InstancedMesh(new T.SphereGeometry(.57,7,5),new T.MeshLambertMaterial(),36);
      let n=0;
      for(const side of [-1,1]){
        const x=shop.x+side*shop.w*.34,y=height(x,z);
        blocks.push({x,z,w:4.1,d:2.05});
        crates.setMatrixAt(side<0?0:1,new T.Matrix4().makeTranslation(x,y+1.28,z));
        for(let i=0;i<6;i++)for(let j=0;j<3;j++){
          fruit.setColorAt(n,new T.Color([0xd15b30,0xf3b83b,0x84a93e][Math.floor(i/2)]));
          fruit.setMatrixAt(n++,new T.Matrix4().makeTranslation(x+i*1.16-2.9,y+2.92-j*.13,z+j-1));
        }
      }
      crates.castShadow=crates.receiveShadow=fruit.castShadow=fruit.receiveShadow=true;
      group.add(crates,fruit);
    }
    const light=new T.MeshBasicMaterial({color:0xffd385,transparent:true,depthWrite:false});
    let decor;
    if(map){
      const geo=new T.BufferGeometry();
      geo.setAttribute('position',new T.Float32BufferAttribute(positions,3));
      geo.setAttribute('uv',new T.Float32BufferAttribute(uv,2));
      geo.setIndex(indices);
      geo.computeVertexNormals();
      const mesh=new T.Mesh(geo,new T.MeshLambertMaterial({
        map,alphaTest:.36,side:T.DoubleSide,emissiveMap:map,emissive:0x767676
      }));
      decor=mesh.material;
      mesh.castShadow=mesh.receiveShadow=true;
      group.add(mesh);
      const bulbs=new T.InstancedMesh(new T.SphereGeometry(1,8,6),light,lamps.length);
      lamps.forEach(([x,y,z],i)=>bulbs.setMatrixAt(i,new T.Matrix4().makeScale(.84,1.12,.18).setPosition(x,y,z)));
      group.add(bulbs);
    }
    return {group,
      update(night){
        light.opacity=night*.9;
        if(decor)decor.emissiveIntensity=1-night*.7;
      },
      blocked(x,z){return blocks.some(b=>Math.abs(x-b.x)<b.w&&Math.abs(z-b.z)<b.d)}
    };
  }
  return {create};
})();
