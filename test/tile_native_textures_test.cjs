const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const bridge = fs.readFileSync(require.resolve('../assets/tile/bridge.js'), 'utf8');

function loader(protocol) {
  const requests = [];
  const context = {
    window: {location: {protocol}},
    send: ({texture}) => requests.push(texture),
    clearTimeout, setTimeout,
  };
  vm.runInNewContext(bridge.slice(bridge.indexOf('  const bundled='),
    bridge.indexOf('  let current,')), context);
  return {...context, requests};
}

test('native WebView reassembles concurrent texture chunks by name and reuses each image', async () => {
  const {textureUrl, texture, requests} = loader('file:');
  const facade = textureUrl('asagaya-facade.jpg');
  const room = textureUrl('room202-depth.png');
  assert.equal(textureUrl('asagaya-facade.jpg'), facade);
  texture('asagaya-facade.jpg', 'jpeg', 'YWJj', false);
  texture('room202-depth.png', 'png', 'eHl6', true);
  texture('asagaya-facade.jpg', 'jpeg', 'ZA==', true);
  assert.equal(await room, 'data:image/png;base64,eHl6');
  assert.equal(await facade, 'data:image/jpeg;base64,YWJjZA==');
  assert.equal(textureUrl('room202-depth.png'), room);
  assert.deepEqual(requests, ['asagaya-facade.jpg', 'room202-depth.png']);
});

test('browser loads relative texture URLs without the native channel', async () => {
  const {textureUrl, requests} = loader('https:');
  assert.equal(await textureUrl('pedestrians.webp'), 'pedestrians.webp');
  assert.deepEqual(requests, []);
});

test('sleep swap keeps both NPCs visible and ignores late loads after waking',()=>{
  const images=[];
  const npcSprites=new Map(['42','44'].map(id=>[id,{
    ready:true,url:'stand',img:{style:{},replaceWith(){}},spec:{id,url:'stand'}
  }]));
  const context={npcSprites,document:{createElement(){
    const img={style:{},replaceWith(){}};
    images.push(img);
    return img;
  }},drawNpcs(){},removeNpcShadow(){},readyNpcs(){}};
  vm.runInNewContext(bridge.slice(bridge.indexOf('  function syncNpcs('),
    bridge.indexOf("  // Match Flutter's tile_portrait_height")),context);
  const list=pose=>['42','44'].map(id=>({id,url:pose,pose}));
  context.syncNpcs(list('sleep'));
  context.syncNpcs(list('sleep'));
  assert.equal(images.length,2);
  assert.equal(npcSprites.get('42').url,'stand');
  images[0].onload();
  assert.equal(npcSprites.get('42').url,'sleep');
  context.syncNpcs(list('stand'));
  images[1].onload();
  assert.equal(npcSprites.get('44').url,'stand');
  images[2].onload();
  assert.equal(npcSprites.get('42').url,'stand');
});
