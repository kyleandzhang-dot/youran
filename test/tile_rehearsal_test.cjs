const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const read = name => fs.readFileSync(require.resolve('../assets/tile/'+name),'utf8');

function rehearse() {
  const nodes = new Map();
  const element = () => ({
    children: [], style: {},
    append(child) { this.children.push(child); },
    replaceChildren() { this.children.length = 0; },
  });
  const get = key => {
    if (!nodes.has(key)) nodes.set(key,element());
    return nodes.get(key);
  };
  let next, stage;
  const env = {
    innerWidth:1120, innerHeight:710, devicePixelRatio:1,
    console:{warn(){}}, document:{createElement:element,querySelector:get},
    addEventListener(){}, requestAnimationFrame(callback){next=callback;},
  };
  env.window=env;
  vm.createContext(env);
  vm.runInContext(read('three.min.js'),env);
  env.THREE.Clock=class {
    elapsedTime=0;
    getDelta(){this.elapsedTime+=.05;return .05;}
  };
  env.THREE.WebGLRenderer=class {
    shadowMap={}; domElement=element();
    setPixelRatio(){} setSize(){}
    render(scene){stage=scene;}
  };
  vm.runInContext(read('rehearsal.js'),env);
  function tick(seconds){for(let i=0;i<seconds*20;i++)next();}
  return {get,tick,stage};
}

test('nine actors, auto stops at player decision, both endings replay locally',()=>{
  const {get,tick,stage}=rehearse();
  const actors=stage.children.slice(-9);
  assert.ok(actors.every(a=>a.isGroup));
  get('#auto').onclick({target:get('#auto')});
  for (const [index,title] of ['春潮之约','并舟夜航'].entries()) {
    assert.ok(actors.at(-1).position.z>2.8);
    tick(40);
    assert.equal(get('#count').textContent,'轮到你了');
    assert.equal(get('nav').children.length,2);
    assert.equal(get('nav').children[index].disabled,false);
    get('nav').children[index].onclick();
    tick(40);
    assert.equal(get('#count').textContent,'终幕 · '+title);
    assert.equal(actors.at(-1).position.z,index===0?1:3.7);
    get('#reset').onclick();
  }
});
