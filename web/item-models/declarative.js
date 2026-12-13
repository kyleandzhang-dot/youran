import * as THREE from './three.module.js';
// All geometry code is trusted. The LLM can only supply bounded data.
export function createDeclarativeModel(spec) {
  if(spec.version!=='item-mesh-v1'||!Array.isArray(spec.parts)||spec.parts.length<1||spec.parts.length>10)throw Error('Invalid item model');
  const group=new THREE.Group();
  for(const p of spec.parts){
    const vector=(v,min,max)=>Array.isArray(v)&&v.length===3&&v.every(x=>Number.isFinite(x)&&x>=min&&x<=max);
    if(!vector(p.size,.03,3)||!vector(p.position,-3,3)||!vector(p.rotation,-180,180)||!/^#[a-f0-9]{6}$/i.test(p.color))throw Error('Invalid part');
    const [w,h,d]=p.size;let geometry;
    if(p.shape==='box')geometry=new THREE.BoxGeometry(w,h,d);
    else if(p.shape==='sphere')geometry=new THREE.SphereGeometry(.5,24,12).scale(w,h,d);
    else if(p.shape==='torus')geometry=new THREE.TorusGeometry(.43,.07,8,32).rotateX(Math.PI/2).scale(w,h/.14,d);
    else if(['cylinder','cone','hollow_cylinder'].includes(p.shape)){
      if(p.shape==='hollow_cylinder'){
        const pts=[],indices=[],n=32;
        for(let r=0;r<4;r++)for(let i=0;i<n;i++){
          const a=i/n*Math.PI*2,rad=r<2?.5:.39;
          let y=r%2?.5:-.5;if(r===2)y=-.44;
          if(r%2&&p.broken)y+=.055*Math.sin(i*2.31)+.025*Math.cos(i*.87);
          pts.push(Math.cos(a)*rad*w,y*h,Math.sin(a)*rad*d);
        }
        for(const [a,b] of [[0,1],[3,2],[1,3]])for(let i=0;i<n;i++){
          const j=(i+1)%n;indices.push(a*n+i,b*n+i,b*n+j,a*n+i,b*n+j,a*n+j);
        }
        for(const ring of [0,2]){const center=pts.length/3;pts.push(0,(ring===2?-.44:-.5)*h,0);for(let i=0;i<n;i++)indices.push(center,ring*n+i,ring*n+(i+1)%n);}
        geometry=new THREE.BufferGeometry();geometry.setAttribute('position',new THREE.Float32BufferAttribute(pts,3));geometry.setIndex(indices);geometry.computeVertexNormals();
      }else{
        geometry=new THREE.CylinderGeometry(p.shape==='cone'?.005:.5,.5,1,32).scale(w,h,d);
        if(p.broken){const pos=geometry.attributes.position;for(let i=0;i<pos.count;i++)if(pos.getY(i)>0){const a=Math.atan2(pos.getZ(i)/d,pos.getX(i)/w);const k=(a<0?a+Math.PI*2:a)/(Math.PI*2)*32;pos.setY(i,pos.getY(i)+h*(.055*Math.sin(k*2.31)+.025*Math.cos(k*.87)));}geometry.computeVertexNormals();}
      }
    }else throw Error('Unsupported primitive');
    const mesh=new THREE.Mesh(geometry,new THREE.MeshStandardMaterial({color:p.color,roughness:.9,side:THREE.DoubleSide}));
    mesh.position.fromArray(p.position);mesh.rotation.set(...p.rotation.map(THREE.MathUtils.degToRad));group.add(mesh);
  }
  const box=new THREE.Box3().setFromObject(group),center=box.getCenter(new THREE.Vector3());
  for(const child of group.children)child.position.sub(center);
  group.rotation.z=-20*Math.PI/180;
  const size=new THREE.Box3().setFromObject(group).getSize(new THREE.Vector3());group.scale.setScalar(3.1/Math.max(size.x,size.y,size.z));
  return group;
}
