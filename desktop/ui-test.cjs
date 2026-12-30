const {chromium}=require('playwright'),assert=require('assert');
(async()=>{
 const b=await chromium.launch({executablePath:process.env.CHROME||'/usr/bin/chromium',args:['--no-sandbox','--disable-gpu']});
 try{
 const p=await b.newPage({viewport:{width:1440,height:900}});
 let errs=[];
 p.on('pageerror',e=>errs.push(e.message));
 await p.goto('file://'+process.cwd()+'/ui/index.html');
 await p.waitForTimeout(650);
 await p.screenshot({path:'preview-test.png'});
 await p.evaluate(()=>{state.saves=[{name:'<test>',key:'slot',percent:0}];state.vise=true;state.installed=[{id:'vise',name:'vise',version:'1.0',enabled:true}];state.cfg.game='Game.exe';state.cfg.folder='game';state.ready=true});
 for(const width of [1440,940]){
 await p.setViewportSize({width,height:width===940?600:900});
 for(const id of ['mods','saves','notes','perf','settings','home']){
 await p.click('[data-a=nav][data-id='+id+']',{timeout:2000});
 await p.waitForTimeout(420);
 if(await p.evaluate(()=>page.scrollWidth>page.clientWidth+1))errs.push([id,width,'overflow']);
 if(id==='saves'){await p.click('[data-a=rename]');await p.fill('#name','?');assert(await p.isDisabled('[data-a=save]'));await p.keyboard.press('Escape')}
 if(id==='notes'){await p.fill('#search','cache');assert.equal(await p.locator('#results .card').count(),1)}
 }}
 await p.evaluate(()=>{window.sent=[];window.send=(op,id,data)=>window.sent.push({op,id,...data});go('mods')});
 await p.click('[data-a=install][data-id=vise]');
 assert.equal(await p.evaluate(()=>sent.at(-1).id),'vise');
 await p.evaluate(()=>receive({type:'confirmVise',data:{tag:'v1.2.2',token:'test'}}));
 await p.click('[data-a=approveVise]');
 assert.equal(await p.evaluate(()=>sent.at(-1).token),'test');
 await p.evaluate(()=>{receive({type:'busy',data:'Play'});receive({type:'live',data:{stop:-1,snapshot:{seconds:4,total:60,fps:39,gap:20,hw:{gpu:79}}}})});
 assert.equal(await p.innerText('#now'),'00:00:04');assert.equal(await p.innerText('#gpu'),'79%');
 assert.deepStrictEqual(errs,[]);console.log('UI OK');
 } finally{await b.close()}
})()
