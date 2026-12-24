import assert from 'node:assert/strict';
import test from 'node:test';
import {stageError} from './stage_error.mjs';
const image=(w,h)=>({width:w,height:h,data:new Uint8Array(w*h*4)});
test('identical rasters have zero distortion; channel alpha is not RGB',()=>{
  const a=image(17,17),b=image(17,17);b.data[3]=255;
  assert.deepEqual(stageError(a,b),{mean:0,worst:0,worstAt:null});
});
test('right bottom partial tile retains true weighting and CSS coordinates at 2x',()=>{
  const a=image(33,35),b=image(33,35);
  for(let y=32;y<35;y++) b.data[(y*33+32)*4]=255;
  assert.deepEqual(stageError(a,b,2),{mean:(3*255)/(33*35*3),worst:85,worstAt:[16,16]});
  assert.throws(()=>stageError(a,image(33,34)));
});
