// Full-stage mean and worst 16-CSS-pixel tile, never a parity score.
export function stageError(ref, frame, dpr = 1) {
  if (ref.width !== frame.width || ref.height !== frame.height ||
      !Number.isInteger(dpr) || dpr < 1) throw Error('Incompatible capture geometry');
  let total = 0, worst = 0, worstAt;
  for (let y=0; y<ref.height; y+=16*dpr) {
    for (let x=0; x<ref.width; x+=16*dpr) {
      let error=0, count=0;
      for (let j=y;j<Math.min(y+16*dpr,ref.height);j++) {
        for (let i=x;i<Math.min(x+16*dpr,ref.width);i++) {
          const p=(j*ref.width+i)*4;
          for (let k=p;k<p+3;k++) error+=Math.abs(ref.data[k]-frame.data[k]);
          count+=3;
        }
      }
      total+=error;
      if (error/count>worst) { worst=error/count; worstAt=[x/dpr,y/dpr]; }
    }
  }
  return {mean: total / (ref.width * ref.height * 3), worst, worstAt: worstAt ?? null};
}
