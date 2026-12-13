import * as THREE from './three.module.js';

// Deterministic, reusable geometry. No network textures or generated images.
export function createBamboo(model = 'broken_bamboo_tube') {
  const group = new THREE.Group();
  const bark = new THREE.MeshStandardMaterial({color:0x7e8647, roughness:.93});
  const inner = new THREE.MeshStandardMaterial({color:0xb7a474, roughness:1, side:THREE.DoubleSide});
  const dark = new THREE.MeshStandardMaterial({color:0x484733, roughness:1});
  const fiber = new THREE.MeshStandardMaterial({color:0xceba83, roughness:1});
  function mesh(geometry, material, x=0,y=0,z=0) {
    const m=new THREE.Mesh(geometry,material); m.position.set(x,y,z); group.add(m); return m;
  }
  if (model === 'broken_bamboo_slip') {
    for(let i=0;i<3;i++) {
      const h=[2.8,3.15,2.55][i];
      mesh(new THREE.BoxGeometry(.44,h,.14),bark,(i-1)*.49,(i-1)*.11);
      for(let j=0;j<8;j++) {
        const line=mesh(new THREE.BoxGeometry(.008,h*.86,.006),j%3?inner:dark,(i-1)*.49+(j-3.5)*.047,0,.075);
      }
      // Broken pale splinters at the upper edge.
      for(let j=0;j<4;j++) mesh(new THREE.ConeGeometry(.055,.15+j*.035,3),fiber,(i-1)*.49+(j-1.5)*.105,h/2+(i-1)*.11,.02);
    }
    for(const y of [-.78,.72]) mesh(new THREE.BoxGeometry(1.5,.055,.18),dark,0,y,.01);
    group.rotation.set(-.18,-.28,-.4);
    return group;
  }
  const n=64, r=.54, ri=.435, h=2.7;
  const vertices=[], indices=[];
  const top=i=>h/2+Math.sin(i*2.31)*.14+Math.cos(i*.87)*.07;
  // Four rings: outside bottom/top, inside bottom/top, connected thick broken rim.
  for(let ring=0;ring<4;ring++) for(let i=0;i<=n;i++) {
    const a=i/n*Math.PI*2, rad=ring<2?r:ri;
    vertices.push(Math.cos(a)*rad,ring%2?top(i%n):-h/2,Math.sin(a)*rad);
  }
  const stride=n+1;
  for(const [a,b] of [[0,1],[3,2],[1,3],[2,0]]) for(let i=0;i<n;i++) {
    const p=a*stride+i,q=b*stride+i; indices.push(p,q,p+1,q,q+1,p+1);
  }
  const geo=new THREE.BufferGeometry(); geo.setAttribute('position',new THREE.Float32BufferAttribute(vertices,3));geo.setIndex(indices);geo.computeVertexNormals();
  const tube=mesh(geo,[bark,inner]);
  geo.clearGroups(); geo.addGroup(0,n*6,0);geo.addGroup(n*6,n*18,1);
  // Closed lower bamboo node, visible down the hollow interior.
  mesh(new THREE.CylinderGeometry(ri,ri,.07,48),inner,0,-h/2+.05);
  for(const y of [-.94,.35]) {
    const ring=mesh(new THREE.TorusGeometry(r+.006,.035,8,64),bark,0,y);ring.rotation.x=Math.PI/2;
    const seam=mesh(new THREE.TorusGeometry(r+.01,.009,5,64),dark,0,y+.04);seam.rotation.x=Math.PI/2;
  }
  // Fine longitudinal weathering, on the surface rather than painted texture.
  for(let i=0;i<52;i++) {
    const a=i/52*Math.PI*2, len=1.5+(Math.sin(i*17)+1)*.43;
    const line=mesh(new THREE.CylinderGeometry(.0025,.004,len,3),i%4?inner:dark,Math.cos(a)*(r+.002),-.07,Math.sin(a)*(r+.002));
  }
  for(let i=0;i<9;i++) {
    const a=i/9*Math.PI*2;
    const shard=mesh(new THREE.ConeGeometry(.035,.18+(i%3)*.07,3),fiber,Math.cos(a)*.49,top(Math.round(i/9*n))+.05,Math.sin(a)*.49);
    shard.rotation.z=Math.sin(a)*.2;
  }
  group.rotation.set(.33,.22,-.7);
  return group;
}
