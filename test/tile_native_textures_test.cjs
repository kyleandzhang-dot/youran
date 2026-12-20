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
