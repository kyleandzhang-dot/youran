// Calibrated landscape plates only. Ordinary streets keep the original plane.
window.YoranLandscape = (() => {
  // Trace the inside of the current PNG, not the edge of the occluding
  // object. Sample in screen pixels so the stroke survives pose and zoom changes.
  const rimGLSL=`
    float rimCoverage(vec2 uv,vec2 d){
      return min(min(texture2D(map,uv+vec2(d.x,0.)).a,texture2D(map,uv-vec2(d.x,0.)).a),
                 min(texture2D(map,uv+vec2(0.,d.y)).a,texture2D(map,uv-vec2(0.,d.y)).a));
    }
    vec4 hiddenPortrait(vec2 uv,vec2 pixel){
      float inner=rimCoverage(uv,pixel*3.8);
      if(inner>.68)discard;
      float edge=1.-smoothstep(.28,.68,rimCoverage(uv,pixel*2.4));
      return vec4(mix(vec3(.12,.17,.21),vec3(1.,.96,.80),edge),1.-smoothstep(.35,.68,inner));
    }
  `;

  // Ordinary 3D props and indoor depth plates already write scene depth.
  // Reuse the live portrait plane; only fragments behind nearer geometry pass.
  function depthOutline(T,plane){
    const mat=new T.MeshBasicMaterial({
      map:plane.material.map,side:T.DoubleSide,alphaTest:plane.material.alphaTest,
      transparent:true,depthFunc:T.GreaterDepth,depthWrite:false,
      fog:false,toneMapped:false,forceSinglePass:true
    });
    mat.customProgramCacheKey=()=>'occluded-portrait-rim-v1';
    mat.onBeforeCompile=shader=>{
      shader.fragmentShader=shader.fragmentShader.replace('void main() {',rimGLSL+'\nvoid main() {')
        .replace('#include <alphatest_fragment>',`
          vec2 rimPixel=fwidth(vMapUv);
          #include <alphatest_fragment>
          gl_FragColor=hiddenPortrait(vMapUv,rimPixel);
          gl_FragColor.a*=opacity;
          return;
        `);
    };
    const rim=new T.Mesh(plane.geometry,mat);
    rim.renderOrder=4900;
    rim.raycast=()=>{};
    plane.add(rim);
    return rim;
  }

  // A separate screen pass AFTER scene lighting, water and the film composite.
  // It shares the final world matrix, including flip, stride and breathing.
  function portraitOverlay(T){
    const scene=new T.Scene();
    function add(plane,field){
      const mat=new T.MeshBasicMaterial({
        map:plane.material.map,side:T.DoubleSide,alphaTest:plane.material.alphaTest,
        transparent:true,depthTest:false,depthWrite:false,
        fog:false,toneMapped:false,forceSinglePass:true
      });
      field.attach(mat,false,true);
      const rim=new T.Mesh(plane.geometry,mat);
      rim.matrixAutoUpdate=false;
      rim.frustumCulled=false;
      rim.visible=false;
      scene.add(rim);
      return {field, sync(opacity){
        rim.visible=plane.visible&&field.enabled.value&&opacity>0;
        mat.opacity=opacity;
        plane.updateWorldMatrix(true,false);
        rim.matrix.copy(plane.matrixWorld);
        rim.matrixWorldNeedsUpdate=true;
      },dispose(){
        scene.remove(rim);
        mat.dispose();
      }};
    }
    function draw(renderer,camera){
      if(!scene.children.some(m=>m.visible))return;
      const clear=renderer.autoClear;
      try{
        renderer.autoClear=false;
        renderer.render(scene,camera);
      }finally{renderer.autoClear=clear}
    }
    return {add,draw};
  }

  // Foreground depth is measured in source-image rows, relative to the
  // same ground plane as walking. Clip only the covered portrait fragments.
  function foreground(T, encoded, pitch, square) {
    if(typeof encoded!=='string')return;
    const contact=encoded.length===393216;
    if(!contact && encoded.length!==98304)return;
    const width=contact?768:384, height=width/2;
    let bytes;
    try { bytes=Uint8Array.from(atob(encoded),ch=>ch.charCodeAt(0)); } catch { return; }
    if(bytes.length!==width*height)return;
    const map=new T.DataTexture(bytes,width,height,T.RedFormat);
    map.magFilter=map.minFilter=T.LinearFilter;
    map.needsUpdate=true;
    const enabled={value:true};
    const attached=new WeakSet();
    // Every body part of the rig must use the same ground contact.
    const walkerRow={value:384};
    function attach(mat,walker=false,outline=false){
      if(attached.has(mat))return;
      attached.add(mat);
      const compile=mat.onBeforeCompile, key=mat.customProgramCacheKey();
      mat.customProgramCacheKey=()=>key+'-shore-occlusion-'+contact+'-'+walker+'-'+outline;
      mat.onBeforeCompile=function(shader,renderer){
        compile.call(this,shader,renderer);
        shader.uniforms.foregroundMap={value:map};
        shader.uniforms.useForeground=enabled;
        shader.uniforms.walkerRow=walkerRow;
        const shared='varying vec3 beachPosition; uniform float walkerRow;\n';
        shader.vertexShader=shared+shader.vertexShader.replace('#include <project_vertex>',`
          #include <project_vertex>
          vec3 beachWorld=(modelMatrix*vec4(transformed,1.)).xyz;
          // Project portrait fragments back onto the same ground plane.
          beachPosition=vec3(.5+beachWorld.x/${square?'192.':'384.'},
              .5+(beachWorld.z-(beachWorld.y-2.1)*${(1/Math.tan(pitch)).toFixed(8)})/384.,
              ${walker?'walkerRow':'384.+2.*modelMatrix[3].z'});
        `);
        shader.fragmentShader=shared+'uniform sampler2D foregroundMap; uniform bool useForeground;\n'+
          shader.fragmentShader.replace('void main() {',(outline?rimGLSL:'')+'\nvoid main() {')
          .replace('#include <alphatest_fragment>',`
          ${outline?'vec2 rimPixel=fwidth(vMapUv);':''}
          #include <alphatest_fragment>
          float baseRow=texture2D(foregroundMap,beachPosition.xy).r*${contact?'1020.':'765.'};
          bool covered=useForeground && baseRow>beachPosition.z+6.;
          ${outline?`
            if(!covered)discard;
            gl_FragColor=hiddenPortrait(vMapUv,rimPixel);
            gl_FragColor.a*=opacity;
            return;
          `:'if(covered)discard;'}
        `);
      };
      mat.needsUpdate=true;
    }
    return {attach,enabled,walkerRow};
  }

  function create(T, plate, street, pitch=Math.PI/6) {
    const m = street?.motion;
    const shore = m?.kind === 'shore-v1';
    if (!street?.painted_ground || street.segments?.length || (!shore && m?.kind !== 'terrain-v1')) return;
    const {width,height,cols,rows,depth} = m;
    const image = plate.material.map.image;
    if ((street.square ? (image.width!==1280 || image.height!==1280) : (width !== street.width || width !== image.width || height !== image.height)) ||
        ![724,768].includes(height) || cols !== 129 || rows !== 65 ||
        typeof depth !== 'string' || depth.length !== 11180) return;
    let samples;
    try { samples = atob(depth); } catch { return; }
    if (samples.length !== cols*rows) return;

    // Estimate a neutral depth for each ground row. Foreground objects and
    // distant scenery move in opposite directions relative to the walking plane.
    const neutral = [];
    for (let j=0; j<rows; j++) {
      const line = Array.from(samples.slice(j*cols,(j+1)*cols), c=>c.charCodeAt(0));
      neutral.push(line.sort((a,b)=>a-b)[cols>>1]/255);
    }
    const old = plate.geometry;
    const mesh = new T.PlaneGeometry(old.parameters.width, old.parameters.height, cols-1, rows-1);
    const smooth = T.MathUtils.smoothstep;
    // Painted full-frame maps already include perspective. Keep their collision coordinates exact.
    if (shore || height !== 768) {
    // Raise the backdrop only above the first walkable row. The lower
    // camera compresses the floor while the distant scenery stands upright.
    const spans = street.walk_mask?.spans;
    const horizon = new Float32Array(cols);
    horizon.fill((street.walk_band_px?.[0] ?? height*.55)/height);
    if(Array.isArray(spans)){
      const step=width/(cols-1);
      for(let y=0;y<spans.length;y++){
        const line=spans[y];
        if(!Array.isArray(line))continue;
        for(let i=0;i<line.length;i+=2){
          const end=Math.min(cols-1,Math.ceil(line[i+1]/step));
          for(let x=Math.max(0,Math.floor(line[i]/step));x<=end;x++)
            horizon[x]=Math.min(horizon[x],y/height);
        }
      }
      // Limit the slope across columns to avoid kinks beside narrow paths.
      for(let x=1;x<cols;x++)horizon[x]=Math.min(horizon[x],horizon[x-1]+.009);
      for(let x=cols-2;x>=0;x--)horizon[x]=Math.min(horizon[x],horizon[x+1]+.009);
    }
    const slope = 1/Math.tan(pitch);
    const lift = pitch < Math.PI/6 ? (.5-Math.sin(pitch))*3.5/Math.cos(pitch) : 0;
    const pos = mesh.attributes.position;
    const {height:h} = old.parameters;

    const heights = new Float32Array(samples.length);
    for (let i=0; i<samples.length; i++) {
      const x = i%cols, row = Math.floor(i/cols);
      const v = shore ? row : row*height/768;
      const j = Math.floor(v), k = Math.min(rows-1,j+1);
      const sample = n=>samples.charCodeAt(n*cols+x)/255-neutral[n];
      const delta = T.MathUtils.lerp(sample(j),sample(k),v-j);
      heights[i] = (delta<0 ? -38 : 23)*smooth(Math.abs(delta),.025,.31);
    }
    for(let i=0;i<samples.length;i++){
      const x=i%cols, row=Math.floor(i/cols);
      const inset=Math.min(x,cols-1-x,row,rows-1-row);
      // Spread the guard band over the outer 8% rather than stretching one column.
      const edge = 1-smooth(Math.min(x,cols-1-x),0,10);
      pos.setX(i,pos.getX(i)+Math.sign(pos.getX(i))*26*edge);
      if(row===0 || row===rows-1)pos.setY(i,Math.sign(pos.getY(i))*(h/2+20));
      const sum=inset===0 ? 0 : heights[i-1]+heights[i+1]+heights[i-cols]+heights[i+cols];
      const relief=(heights[i]*.5+sum*.125)*smooth(inset,0,4);
      const above=Math.max(0,horizon[x]-row/(rows-1));
      const rise=lift*h*above*smooth(above,0,.1);
      pos.setY(i,pos.getY(i)-slope*relief);
      pos.setZ(i,relief+rise);
    }
    }
    plate.geometry = mesh;
    old.dispose();
    // UVs follow only observed objects. The terrain, camera and hit plane stay fixed.
    const uv=mesh.attributes.uv, base=uv.array.slice();
    const pixels=image.getContext?.('2d')?.getImageData(0,0,image.width,image.height).data;
    let key='', points=[], clock=0, displaced=false;
    function bind(regions){
      points=[];
      for(let i=0;i<uv.count;i++){
        const x=base[i*2],y=1-base[i*2+1],z=samples.charCodeAt(i)/255;
        const px=(Math.floor(y*(image.height-1))*image.width+Math.floor(x*(image.width-1)))*4;
        let strength=0,kind;
        for(const {box,motion} of regions){
          const [l,t,r,b]=box;
          const u=(x*1000-l)/(r-l),v=(y*1000-t)/(b-t);
          if(!(u>0&&u<1&&v>0&&v<1))continue;
          let weight=smooth(Math.min(u,1-u),0,.15);
          if(motion==='leaf'){
            const green=pixels?smooth(pixels[px+1]-pixels[px],-15,11):1;
            weight*=green*smooth(v,0,.14)*smooth(1-v,0,.62)*(.56+z*1.65);
          }else if(motion==='water'){
            const spans=m.waterRows?.[Math.floor(y*(height-1))];
            if(spans){
              const sx=x*(width-1);
              if(!spans.some((left,j)=>j%2===0 && left<=sx && sx<spans[j+1]))continue;
              weight=smooth(v,0,.08);
            }
            const blue=pixels?smooth(pixels[px+2]-pixels[px],-30,4):1;
            weight*=(spans?1:blue*smooth(v,0,.25))*smooth(1-v,0,.15);
          }else if(motion==='fabric'){
            weight*=smooth(v,0,.65)*smooth(1-v,0,.17);
          }else continue;
          if(weight>strength){kind=motion;strength=weight}
        }
        if(strength>.01)points.push({i,x:x*width,y:y*height,z,kind,strength});
      }
    }
    function restore(){
      if(displaced){uv.array.set(base);uv.needsUpdate=true;displaced=false}
    }
    function update(dt,env){
      const next=env?.regionKey||'';
      if(next!==key){
        restore();key=next;bind(env?.regions||[]);
      }
      if(env?.sceneEffects===false || env?.reduceMotion){restore();return}
      if(!points.length||env?.paused||!(dt>0))return;
      clock+=Math.min(.08,dt);
      const t=clock, wind=['wind','thunderstorm','blizzard'].includes(env.weather)?1.35:.95;
      for(const {i,x,y,z,kind,strength} of points){
        let dx,dy;
        if(kind==='water'){
          const f=y*.066+t*2.3+1.6*Math.sin(x*.026-t*.65)+z*6;
          dx=2.6*Math.sin(f+t);dy=4.6*Math.sin(f)+2*Math.sin(t*1.45+x*.017);
        }else if(kind==='fabric'){
          dx=3.7*Math.sin(t*3.3+y*.045);dy=2.8*Math.sin(x*.115-t*4);
        }else{
          const k=x*.014+y*.007+z*4, gust=.72+.28*Math.sin(t*.83-x*.006);
          dx=6*gust*(Math.sin(t*2-k)+.39*Math.sin(3.3*t-k*1.8));
          dy=2.6*gust*Math.cos(t*2-k)*Math.sin(x*.026+t);
        }
        uv.setXY(i,base[2*i]+dx*strength*wind/width,base[2*i+1]-dy*strength*wind/height);
      }
      uv.needsUpdate=true;displaced=true;
    }
    function scaleAt(z){
      const row=384+2*z;
      const [slope,offset]=m.plane??[1/768,-.33];
      const depth=slope*row+offset;
      return height===768?Math.max(.49,Math.min(1.49,.94+(row-510)*.00135+.32*(depth-.28))):1;
    }
    return {scaleAt,foreground:height===768?foreground(T,m.foreground,pitch,street.square):null,update};
  }
  return {create,depthOutline,portraitOverlay};
})();
