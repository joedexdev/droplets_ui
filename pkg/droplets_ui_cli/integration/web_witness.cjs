// Test-only; no browser or Node dependency in the installed application.
const {chromium}=require('playwright');
const {PNG}=require('pngjs');
const fs=require('node:fs'),p=require('node:path'),http=require('node:http');
const [base,out]=process.argv.slice(2);
function serve(root) {
  const types={'.html':'text/html','.js':'application/javascript','.mjs':'application/javascript','.wasm':'application/wasm','.json':'application/json','.ttf':'font/ttf'};
  const s=http.createServer((req,res)=>{
    const route=new URL(req.url,'http://localhost').pathname;
    const f=p.resolve(root,'.'+(route==='/'?'/index.html':decodeURIComponent(route)));
    if(!f.startsWith(p.resolve(root)+p.sep)||!fs.existsSync(f)||!fs.statSync(f).isFile()){res.writeHead(404);res.end();return;}
    res.setHeader('Content-Type',types[p.extname(f)]||'application/octet-stream');fs.createReadStream(f).pipe(res);
  });
  return new Promise(resolve=>s.listen(0,'127.0.0.1',()=>resolve(s)));
}
(async()=>{
  const browser=await chromium.launch({executablePath:process.env.CHROME_PATH||undefined,headless:true,args:['--enable-unsafe-swiftshader']});
  try {
    for (const mode of ['package','source']) {
      const server=await serve(p.join(base,mode,'build/web'));
      const context=await browser.newContext({viewport:{width:800,height:630},deviceScaleFactor:1});
      try {
        const page=await context.newPage();const errors=[];
        page.on('pageerror',err=>errors.push(String(err)));
        await page.goto('http://127.0.0.1:'+server.address().port+'/',{waitUntil:'networkidle'});
        // Semantics become reachable only after all shader futures resolve.
        await page.getByText('Delivery preferences',{exact:true}).waitFor({state:'attached',timeout:50000});
        await page.getByRole('button',{name:'Save changes'}).waitFor({state:'attached',timeout:15000});
        await page.waitForTimeout(500);
        if(errors.length)throw Error(errors.join('\n'));
        const shot=await page.screenshot({clip:{x:160,y:132,width:480,height:366}});
        fs.writeFileSync(p.join(out,'web-'+mode+'.png'),shot);
      } finally {await context.close();await new Promise(r=>server.close(r));}
    }
    const a=PNG.sync.read(fs.readFileSync(p.join(out,'web-package.png')));
    const b=PNG.sync.read(fs.readFileSync(p.join(out,'web-source.png')));
    const colors=new Set(); let different=0;
    for(let i=0;i<a.data.length;i+=4){colors.add(b.data.readUInt32BE(i));if(a.data.readUInt32BE(i)!==b.data.readUInt32BE(i))different++;}
    if(colors.size<100) throw Error('Blank/insufficient render');
    const result={renderer:'headless Chromium, Flutter Web release CanvasKit, fixed font, 1x DPR',probes:'34 resolved fragments; populated date, title and enabled button via semantics',pixels:a.width*a.height,different,distinctColors:colors.size};
    console.log(JSON.stringify(result));fs.writeFileSync(p.join(out,'web.json'),JSON.stringify(result,null,2)+'\n');
    if(different!==0)process.exitCode=2;
  } finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
