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

test('generated room followers start on the component containing its own entrance', () => {
  const free = (x,y) => x>=272 && x<=412 && y>=284 && y<=380;
  const nav = window.createRoom202Navigation(free,[304,322]);
  const nearest = nav.nearest(504,402);
  assert.ok(free(nearest.x,nearest.y));
  assert.ok(nav.route(nav.nearest(304,322),nearest).length>0);
});

test('stage marks keep space, reserve separate slots and withdraw on the same side', () => {
  const nav = window.createRoom202Navigation((x,y)=>x>=180&&x<=850&&y>=170&&y<=450);
  const actor = nav.nearest(250,320), target = nav.nearest(520,320);
  const gap = (a,b) => Math.hypot(a.x-b.x,(a.y-b.y)*1.6);
  const mark = nav.stageGoal(actor,target,'approach');
  assert.ok(gap(mark,target)>=58 && gap(mark,target)<80);
  assert.ok(nav.route(actor,mark).length);
  const next = nav.stageGoal(actor,target,'approach',p=>gap(p,mark)<58);
  assert.ok(gap(next,mark)>=58);
  const retreat = nav.stageGoal(mark,target,'withdraw');
  assert.ok(retreat.x<mark.x);
  assert.equal(nav.stageGoal(mark,target,'approach'),undefined);
  assert.equal(nav.stageGoal(actor,null,'approach'),undefined);
  assert.equal(nav.stageGoal(actor,target,'face'),undefined);
  assert.equal(nav.stageGoal(actor,target,'approach',()=>true),undefined);
});

test('stage marks follow visible floor, use separate reachable cells and fall back safely', () => {
  const nav = window.createRoom202Navigation((x,y)=>x>=280&&x<=750&&y>=160&&y<=440&&x!==600);
  const anchor = [.5,.4];
  const left = nav.stageSlot([.32,.6],anchor);
  assert.ok(Math.abs(left.x-328)<8);
  const other = nav.stageSlot([.32,.6],anchor,p=>Math.hypot(left.x-p.x,left.y-p.y)<30);
  assert.ok(Math.hypot(other.x-left.x,other.y-left.y)>=30);
  for(const bad of [[.73,.6],[NaN,.2],null]){
    const fallback=nav.stageSlot(bad,anchor);
    assert.ok(Math.abs(fallback.x-512)<8);
    assert.ok(nav.route(left,fallback).length);
  }
});

test('stage takes over an occupied route and releases without replaying old steps', () => {
  const nav = window.createRoom202Navigation((x,y)=>x>=180&&x<=850&&y>=170&&y<=450);
  const cell = nav.nearest(320,320), target = nav.nearest(620,320);
  const actor = {cell,x:cell.x+2,y:cell.y,path:[nav.nearest(220,320)],goal:cell};
  const spec = {controlled:true,following:true};
  assert.equal(nav.direct(actor,spec,true,target),true);
  assert.equal(actor.path.length,0);
  assert.equal(actor.goal,null);
  Object.assign(spec,{cue:'step1',action:'approach'});
  nav.direct(actor,spec,true,target);
  assert.ok(actor.goal.x>actor.x);
  assert.ok(actor.path.length>2);
  const path=actor.path;
  nav.direct(actor,spec,true,target);
  assert.equal(actor.path,path);
  nav.direct(actor,{},false,target);
  assert.equal(actor.path.length,0);
  assert.equal(actor.goal,null);
  assert.equal(actor.x,cell.x+2);
  assert.equal(actor.plan,0);
  actor.path.push(cell);
  nav.direct(actor,{},false,target);
  assert.equal(actor.path.length,1);
});

test('losing a partner, resting or a silent beat cancels an unfinished stage walk', () => {
  const nav = window.createRoom202Navigation((x,y)=>x>=180&&x<=850&&y>=170&&y<=450);
  const cell = nav.nearest(320,320), target = nav.nearest(620,320);
  const spec = {controlled:true,cue:'walk',action:'approach'};
  for(const change of [{resting:true},{cue:null},{lost:true}]){
    const actor={cell,x:cell.x,y:cell.y,path:[]};
    nav.direct(actor,spec,true,target);
    assert.ok(actor.path.length);
    nav.direct(actor,{...spec,...change},true,change.lost?null:target);
    assert.equal(actor.path.length,0);
    assert.equal(actor.goal,null);
  }
});

test('ordinary orders reserve a reachable room slot and reject distant blocked goals',()=>{
  const nav=window.createRoom202Navigation((x,y)=>x>=400&&x<=700&&y>=300&&y<=450);
  const cell=nav.nearest(504,402);
  const actor={cell,x:cell.x,y:cell.y,path:[]};
  nav.order(actor,['first',600/1024,400/512,false],480,380,p=>Math.abs(p.x-600)<24);
  assert.ok(actor.path.length);
  assert.ok(Math.abs(actor.goal.x-600)>=24);
  nav.order(actor,['second',.95,.1,false],480,380,()=>false);
  assert.equal(actor.goal,undefined);
  assert.equal(actor.path.length,0);
});
