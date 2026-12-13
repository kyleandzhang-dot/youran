// npm install --prefix /tmp/yoran-item-render three@0.160.0 playwright@1.57.0
// NODE_PATH=/tmp/yoran-item-render/node_modules node tool/item_models/render.cjs
// Uses an isolated headless browser solely to render local model assets.
const {chromium}=require('playwright');
const http=require('node:http'),fs=require('node:fs'),path=require('node:path');
const root=path.resolve(__dirname,'../../web/item-models');
(async()=>{
 const server=http.createServer((req,res)=>{
  const name=new URL(req.url,'http://localhost').pathname;
  const file=path.resolve(root,'.'+name);
  if(!file.startsWith(root+path.sep)||!fs.existsSync(file)){res.writeHead(404);return res.end();}
  res.setHeader('Content-Type',file.endsWith('.js')?'text/javascript':'text/html');res.end(fs.readFileSync(file));
 }).listen(0,'127.0.0.1');
 await new Promise(r=>server.once('listening',r));
 const browser=await chromium.launch({executablePath:'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',headless:true});
 try{
  const page=await browser.newPage({viewport:{width:512,height:512},deviceScaleFactor:1});
  const specPath=process.argv[2];
  const spec=specPath?JSON.parse(fs.readFileSync(specPath,'utf8')):null;
  for(const model of spec?['llm_generated']:['broken_bamboo_tube','broken_bamboo_slip']){
   await page.goto(`http://127.0.0.1:${server.address().port}/viewer.html?export=1&model=${model}${spec?'&spec='+encodeURIComponent(JSON.stringify(spec)):''}`);
   await page.waitForFunction(()=>window.modelReady===true);
   const result=await page.locator('canvas').evaluate(c=>c.toDataURL('image/png').split(',')[1]);
   fs.writeFileSync(spec?'/tmp/tavern-item-model-three-preview.png':path.resolve(__dirname,`../../assets/images/item_models/${model}.png`),Buffer.from(result,'base64'));
   // Ensure actual 3D input rotates the model instead of a static preview.
   const before=await page.locator('canvas').evaluate(c=>c.toDataURL());
   await page.mouse.move(220,220);await page.mouse.down();await page.mouse.move(290,240);await page.mouse.up();
   const after=await page.locator('canvas').evaluate(c=>c.toDataURL());
   if(before===after) throw new Error('Model rotation failed: '+model);
   console.log(model+': rendered, rotation verified');
  }
 }finally{await browser.close();server.close();}
})().catch(e=>{console.error(e);process.exitCode=1});
