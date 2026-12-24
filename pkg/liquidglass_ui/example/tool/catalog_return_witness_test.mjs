import assert from 'node:assert/strict';
import test from 'node:test';
import { returnedTileContainsOriginalPoint } from './catalog_interactions.mjs';

const viewport={width:1200,height:900};

test('source30 Link and Slider Colors original trusted points remain inside expanded returned rows',()=>{
  assert.equal(returnedTileContainsOriginalPoint(
    {left:344.5,top:788,right:1104.5,bottom:860},
    {x:474.2578125,y:796.5},viewport),true);
  assert.equal(returnedTileContainsOriginalPoint(
    {left:344.5,top:789,right:1104.5,bottom:861},
    {x:532.015625,y:797.5},viewport),true);
});

test('does not accept a displaced tile, obstructed point or missing geometry',()=>{
  const rect={left:344.5,top:788,right:1104.5,bottom:860};
  assert.equal(returnedTileContainsOriginalPoint(rect,{x:474,y:824},viewport),false);
  assert.equal(returnedTileContainsOriginalPoint(rect,{x:474,y:787},viewport),false);
  assert.equal(returnedTileContainsOriginalPoint(rect,{x:300,y:796},viewport),false);
  assert.equal(returnedTileContainsOriginalPoint(rect,{x:474,y:NaN},viewport),false);
  assert.equal(returnedTileContainsOriginalPoint(null,{x:474,y:796},viewport),false);
});

test('source30 mobile returns retain the actual trusted visible navigation point',()=>{
  const mobile={width:393,height:852};
  for(const [top,bottom,x,y] of [
    [735.25,807.25,162.7578125,743.75], // Link
    [724,818,175.203125,741.5], // Action Reset
    [718.5,812.5,187.5234375,736], // Tabs Custom
    [729,823,178.3125,746.5], // Badge Colors
  ]){
    const rect={left:33,top,right:360,bottom};
    assert.equal(returnedTileContainsOriginalPoint(rect,{x,y},mobile),true);
    assert.equal(returnedTileContainsOriginalPoint(rect,{x,y:800},mobile),false);
  }
});
