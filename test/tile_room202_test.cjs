const test = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const window = {};
vm.runInNewContext(fs.readFileSync(require.resolve('../assets/tile/room202.js'), 'utf8'), {window});

test('room followers route around furniture and avoid disconnected floor', () => {
  const free = (x,y) => x>=448 && x<=600 && y>=300 && y<=438 &&
    !(x>=520 && x<=540 && y>350) && x!==584;
  const nav = window.createRoom202Navigation(free);
  const start = nav.nearest(504,402);
  const end = nav.nearest(600,402);
  assert.ok(end.x<584);
  const path = nav.route(start,end);
  assert.ok(path.some(p=>p.y<=350));
  let prev = start;
  while (path.length) {
    const p = path.pop();
    assert.ok(free(p.x,p.y));
    assert.ok(Math.hypot(p.x-prev.x,p.y-prev.y)<=8);
    prev = p;
  }
  assert.equal(prev,end);
});

test('room followers reserve separate standing positions', () => {
  const nav = window.createRoom202Navigation((x,y)=>x>=440&&x<=600&&y>=330&&y<=432);
  const first = nav.nearest(504,402);
  const next = nav.nearest(504,402,p=>Math.hypot(p.x-first.x,p.y-first.y)<58);
  assert.ok(Math.hypot(first.x-next.x,first.y-next.y)>=58);
  assert.equal(nav.route(first,first).length,0);
  assert.equal(nav.nearest(504,402,()=>true),undefined);
});
