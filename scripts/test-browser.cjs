const fs=require('node:fs');
const vm=require('node:vm');
const assert=require('node:assert/strict');
const path=require('node:path');
const {chromium}=require(process.env.ACCOUNT_PLAYWRIGHT || 'playwright');
(async()=>{
 const browser=await chromium.launch({headless:true,executablePath:process.env.ACCOUNT_CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',args:['--no-first-run','--disable-background-networking']});
 const page=await browser.newPage();
 let html='';
 await page.route('https://login.example.test/**',route=>route.fulfill({status:200,contentType:'text/html',body:html}));
 let listener, scenario={};
 const nativeRequests=[];
 const chrome={runtime:{id:'test',onMessage:{addListener:fn=>listener=fn},sendNativeMessage:async(name,req)=>{nativeRequests.push(req);return scenario.nativeError?{error:'locked'}:{url:scenario.badUrl?'https://evil.example.test':req.url,nonce:scenario.badNonce?'bad':req.nonce,username:'demo-user',password:'demo-password'};}},tabs:{query:async()=>[{id:1,url:page.url()}],get:async()=>({url:scenario.navigated?'https://login.example.test/other':page.url(),active:scenario.inactive?false:true})},scripting:{executeScript:async({func,args})=>[{result:await page.evaluate(({code,args})=>(0,eval)('('+code+')')(...args),{code:func.toString(),args})}]}};
 vm.runInNewContext(fs.readFileSync(path.join(__dirname,'../browser-extension/background.js'),'utf8'),{chrome,URL,crypto:require('node:crypto').webcrypto,Date,Error});
 async function run(markup,flags={}){scenario=flags;html=markup;await page.goto('https://login.example.test/login');return new Promise(resolve=>listener({type:'fill'},{id:'test'},resolve));}
 let result=await run('<form><input autocomplete="username"><input type="password"><button>Login</button></form>');
 assert.match(result.message,/已填充/);assert.equal(await page.locator('input[type=password]').inputValue(),'demo-password');assert.equal(await page.locator('[autocomplete=username]').inputValue(),'demo-user');console.log('PASS standard login, no submit');
 result=await run('<input type="email">');assert.match(result.message,/已填账号/);console.log('PASS split-step username');
 result=await run('<input type="password"><input type="password">');assert.ok(result.error);assert.equal(await page.locator('input').first().inputValue(),'');console.log('PASS ambiguous password fields rejected');
 result=await run('<input type="password" style="display:none">');assert.ok(result.error);console.log('PASS hidden fields rejected');
 result=await run('<div style="opacity:0"><input type="password"></div>');assert.ok(result.error);console.log('PASS transparent ancestor rejected');
 result=await run('<input type="password">',{badNonce:true});assert.match(result.error,/验证失败/);console.log('PASS nonce mismatch rejected');
 result=await run('<input type="password">',{navigated:true});assert.match(result.error,/跳转/);console.log('PASS navigation invalidates request');
 result=await run('<input type="password">',{inactive:true});assert.match(result.error,/跳转/);console.log('PASS inactive tab rejected');
 result=await run('<input type="password">',{badUrl:true});assert.match(result.error,/验证失败/);console.log('PASS url mismatch rejected');
 result=await run('<input type="password">',{nativeError:true});assert.equal(result.error,'locked');console.log('PASS locked host rejected');
 assert.ok(nativeRequests.every(r=>Object.keys(r).sort().join(',')==='nonce,time,url'));
 await browser.close(); console.log('All browser DOM integration tests passed (native host mocked).');
})().catch(e=>{console.error(e);process.exit(1)});
