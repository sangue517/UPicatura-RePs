'use strict';
const host=window.chrome?.webview;
const tasks={Play:'Verifica e avvio',Test:'Test DirectX',Setup:'Installazione',Warm:'Preparazione cache',ModAction:'Gestione mod',Catalog:'Controllo mod',Audit:'Ricerca aggiornamenti',Checking:'Checking',Desktop:'Download launcher',Undo:'Ripristino',Update:'Aggiornamento runner'};
const views={home,mods,saves,perf,notes,settings};
const modal=$('#modal'),page=$('#page'),job=$('#job'),film=$('#film');
let viseRequest;
let state,view='home',busy='',live=false,report='',timeout,historyFPS=[],failure=false;
function toast(message){
 clearTimeout(timeout);
 $('#toast').textContent=message;
 $('#toast').classList.add('show');
 timeout=setTimeout(()=>$('#toast').classList.remove('show'),5500);
}
function send(op,id='',extra={}){
 if(host)host.postMessage({op,id,...extra});
 else toast('Anteprima web. Per questa funzione apri il launcher Windows.');
}
function dialog(title,body,actions=''){
 $('#modalBody').innerHTML='<div class="row"><h2 class="spacer">'+esc(title)+'</h2>'+icon('cancel','Chiudi','X')+'</div>'+body+'<div class="actions">'+actions+'</div>';
 if(!modal.open)modal.showModal();
}
const opt=(id,value)=>send('option',id,{value});
const reduced=matchMedia('(prefers-reduced-motion: reduce)');
let player,timer,muted=true;
function playerSend(msg){player?.contentWindow?.postMessage(JSON.stringify(msg),'https://www.youtube.com')}
function command(func,args=[]){playerSend({event:'command',func,args})}
function stopFilm(){
 clearInterval(timer);player?.remove();player=null;muted=true;film.classList.remove('on');
}
function videoControls(){
 $('#media').innerHTML=icon('toggle',state.cfg.video?'Disattiva video':'Attiva video',state.cfg.video?'Pause':'Wallpaper','video')+
 (film.classList.contains('on')?icon('audio',muted?'Attiva audio':'Silenzia',muted?'VolumeX':'Volume2'):'');
}
function background(){
 const enabled=state.cfg.video&&state.cfg.motion&&!reduced.matches&&view==='home'&&!live&&!busy&&!document.hidden&&navigator.onLine;
 if(!enabled)stopFilm();
 else if(!player&&!failure){
  player=document.createElement('iframe');
  player.allow='autoplay; encrypted-media';player.title='Video di sfondo';player.tabIndex=-1;
  player.referrerPolicy='strict-origin-when-cross-origin';
  player.src='https://www.youtube.com/embed/MvoFAhD6DQ0?enablejsapi=1&autoplay=1&mute=1&loop=1&playlist=MvoFAhD6DQ0&playsinline=1&controls=0&origin='+encodeURIComponent(location.origin);
  film.append(player);
  let tries=0;
  timer=setInterval(()=>{
   playerSend({event:'listening',id:'film'});
   command('addEventListener',['onStateChange']);command('addEventListener',['onError']);
   if(++tries>36){failure=true;stopFilm();videoControls()}
  },500);
 }
 videoControls();
}
window.addEventListener('message',e=>{
 if(e.origin!=='https://www.youtube.com'||!player||e.source!==player.contentWindow)return;
 let msg;try{msg=JSON.parse(e.data)}catch{return}
 const n=msg.event==='onStateChange'?msg.info:msg.info?.playerState;
 if(msg.event==='onError'){failure=true;stopFilm()}
 if(n===1){clearInterval(timer);film.classList.add('on')}
 if(n===0)command('playVideo');
 if(n!=null||msg.event==='onError')videoControls();
});
function network(){
 $('#net').innerHTML=navigator.onLine?svg('Wifi')+(state.catalog?.offline?'GitHub · dati parziali':'Online'):svg('WifiOff')+'Offline';
 background();
}
for(const t of ['online','offline','visibilitychange'])document.addEventListener(t,()=>{if(state)network()});
window.addEventListener('online',()=>{failure=false;if(state)network()});
window.addEventListener('offline',()=>{if(state)network()});
reduced.addEventListener('change',()=>{if(state)background()});
function draw(enter=false){
 const c=state.cfg;
 for(const [k,v] of Object.entries({inner:view!=='home'||live,compact:c.collapsed,reduced:!c.motion,contrast:c.contrast,inSession:live}))document.body.classList.toggle(k,!!v);
 navigation();network();
 if(live)return;
 const focus=document.activeElement,scroll=page.scrollTop;
 page.innerHTML='<div class="'+(view==='home'?'home':'stack')+(enter?' enter':'')+'">'+views[view]()+'</div>';
 if(view==='notes')filterNotes();
 if(enter){page.scrollTop=0;page.focus()}
 else{
  page.scrollTop=scroll;
  if(focus?.dataset.a||focus?.dataset.key)[...document.querySelectorAll('button,select')].find(x=>['a','id','key'].every(k=>x.dataset[k]===focus.dataset[k]))?.focus({preventScroll:true});
 }
}
function go(id){
 if(live)return toast('Chiudi la partita prima di cambiare schermata.');
 if(views[id]){view=id;draw(true)}
}
function session({snapshot:s,stop}){
 if(!live){
  live=true;modal.close();job.hidden=true;historyFPS=[];draw();
  page.innerHTML='<div class="stack enter">'+head('In partita')+
  '<div class="card"><div class="actions">'+pill('Sessione live','good')+'<span class="spacer"></span>'+openDir('diagnostics','Report')+btn('stop','Ferma gioco','CircleStop','danger heroStop')+'</div><div class="grid"><div><p>Tempo attuale</p><b class="big num" id="now">—</b></div><div><p>Totale</p><b class="big num" id="total">—</b></div></div></div>'+
  '<div class="grid">'+['cpu','gpu','ram'].map(k=>`<div class="card"><div class="row">${svg(k==='ram'?'Database':'Cpu')}<h2>${k.toUpperCase()}</h2><span class="spacer"></span><small id="${k}Temp">N/D</small></div><b class="big num" id="${k}">—</b><div class="track"><div id="${k}Bar"></div></div></div>`).join('')+'</div><div class="card"><div class="actions"><h2 id="fps">FPS runner</h2><span class="spacer"></span><small id="gap"></small></div><div class="plot"></div><small>CPU e RAM del processo · barra RAM su 16 GiB · GPU globale. Ultimi 60 campioni · arancione per eventi di carico o scatti. Present misura le consegne a DirectX. I frame avviati sono un conteggio separato. N/D indica un sensore o un dato non disponibile.</small></div></div>';
  page.scrollTop=0;
 }
 const stopBtn=$('[data-a=stop]');
 stopBtn.disabled=stop>=0&&stop<11;
 stopBtn.textContent=stop<0?'Ferma gioco':stop<11?'Chiusura in corso…':'Forza chiusura';
 if(!s)return;
 $('#now').textContent=time(s.seconds);$('#total').textContent=time(s.total);
 const val=(v,unit)=>v==null?'N/D':v+unit;
 for(const k of ['cpu','gpu','ram']){
  const pct=k==='cpu'?s.processCpuPct:k==='ram'?(s.workingMiB==null?null:Math.round(s.workingMiB/163.84)):s.hw?.[k];
  $('#'+k).textContent=k==='ram'?(s.workingMiB==null?'N/D':(s.workingMiB/1024).toFixed(1)+' GiB'):val(pct,'%');$('#'+k+'Temp').textContent=val(s.hw?.[k+'Temp'],' °C');
  $('#'+k+'Bar').style.width=Math.min(100,pct||0)+'%';
 }
 $('#fps').textContent=s.present?'FPS Present · '+val(s.present.fps,''):'FPS avviati · '+val(s.fps,'');
 $('#gap').textContent=s.present?'P95 '+s.present.p95+' ms · Picco '+s.present.max+' ms · Densità relativa '+s.present.ambient+'%':'Intervallo massimo · '+val(s.gap,' ms');
 if(historyFPS.at(-1)?.seconds!==s.seconds){
  historyFPS.push(s);if(historyFPS.length>60)historyFPS.shift();
  $('.plot').innerHTML=historyFPS.map(r=>`<i class="${r.events?.length?'lag':''}" title="${esc(time(r.seconds)+' · '+val(r.present?.fps??r.fps,' FPS')+' '+(r.events||[]).join(', '))}" style="height:${Math.min(100,(r.present?.fps??r.fps??0)*100/75)}%"></i>`).join('');
 }
}
function result(){
 const r=report==='Checking'?state.diag:state.report;
 report='';
 if(!r)return;
 dialog(r.summary||'Checking',(r.lines||[]).map(t=>'<p class="text">'+esc(t)+'</p>').join(''),
 (r.repair?run('Setup','Ripara'):'')+(r.update?run('Update','Aggiorna runner'):'')+(r.desktop?run('Desktop','Scarica launcher'):'')+btn('cancel','Chiudi'));
}
function receive({type,data:d}){
 switch(type){
  case 'state':{const first=!state;state=d;draw(first);if(report)result();break}
  case 'toast':toast(d);break;
  case 'busy':
   busy=d;draw();job.hidden=false;job.innerHTML='<b>'+esc(tasks[d])+'</b><progress aria-label="Operazione in corso"></progress><small class="path"></small>';break;
  case 'progress':{
   const pct=[...d.matchAll(/Download (\d+)%/g)].at(-1)?.[1];
   if(pct)$('#job progress').value=+pct/100;
   else $('#job progress').removeAttribute('value');
   }
   $('#job small').textContent=d;$('#job small').scrollTop=9999;break;
  case 'live':session(d);break;
  case 'end':
   busy='';live=false;job.hidden=true;
   if(d.code===4)toast('Sessione terminata forzatamente.');
   else if(d.code)dialog(d.code===2?'Componenti facoltativi mancanti':'Operazione non riuscita','<p class="path">'+esc(d.text||'Codice '+d.code)+'</p>',openDir('log','Apri log'));
   else if(['Audit','Checking'].includes(d.task))report=d.task;
   else toast(d.task==='Play'?'Partita terminata':tasks[d.task]+' · completato');
   draw();break;
  case 'confirmVise':
   viseRequest=d;
   dialog('Installa VISE','<p>Scaricare da GitHub la versione '+esc(d.tag||'più recente compatibile, anche in anteprima')+' e attivare il profilo VISE? Le mod di terzi eseguono codice sul PC quando avvii il gioco.</p><p>Il launcher verifica il pacchetto e conserva il profilo precedente.</p>',btn('cancel','Annulla')+btn('approveVise','Installa VISE','Download','primary'));break;
  case 'preview':dialog('Importa saves','<small class="path">'+esc(d.from)+' → '+esc(d.dest)+'</small><p>La cartella corrente verrà sostituita dopo il backup automatico. Gli slot assenti dalla sorgente resteranno solo nel backup.</p>'+d.slots.map(x=>slot(x)).join(''),btn('import','Conferma importazione','Download','primary')+btn('cancel','Annulla'));break;
 }
}
function rename(id){
 const s=state.saves.find(x=>x.key===id);
 dialog('Rinomina salvataggio','<input id="name" aria-label="Nuovo nome" maxlength="48" value="'+esc(s.name)+'"><small role="status" id="feedback"></small>',btn('save','Salva','Check','primary',id)+btn('cancel','Annulla'));
 const input=$('#name');
 function validate(){
  const v=input.value.trim();
  const reason=!v||/[\x00-\x1f<>:"/\\|?*]|\.$/.test(v)?'Nome non valido':state.saves.some(x=>x.key!==id&&x.name.toLowerCase()===v.toLowerCase())?'Nome già usato':'Il nome cambia solo nel launcher.';
  $('#feedback').textContent=reason;$('[data-a=save]').disabled=!reason.startsWith('Il nome');
 }
 input.oninput=validate;validate();input.select();
 input.onkeydown=e=>{if(e.key==='Enter')$('[data-a=save]').click()};
}
document.addEventListener('click',e=>{
 const button=e.target.closest('button');
 if(!button||!state)return;
 const {a,id}=button.dataset;
 if(modal.open)modal.close();
 if(a==='cancel'){viseRequest=null;return}
 if(a==='approveVise'&&viseRequest){
  const payload=viseRequest;viseRequest=null;
  return send('mod','vise',{action:'install',tag:payload.tag,token:payload.token});
 }
 if(a==='nav')return go(id);
 if(a==='rename')return rename(id);
 if(a==='save')return send('rename',id,{value:$('#name').value.trim()});
 if(a==='collapse')return opt('collapsed',!state.cfg.collapsed);
 if(a==='toggle'){failure=false;return opt(id,!state.cfg[id])}
 if(a==='cleanup')return send('cleanup');
 if(a==='audio'){muted=!muted;command(muted?'mute':'unMute');return videoControls()}
 if(['install','switchMod','up','remove'].includes(a)){
  if(a==='install'&&!state.ready){go('settings');return toast('Installa prima dipendenze e runner 2.0.1. I profili esistenti restano disponibili.')}
  if(a==='install'&&id==='modmee'&&!state.vise)return toast('Installa prima VISE.');
  const tag=a==='install'?(button.closest('.mod')?.querySelector('select')?.value||''):'';
  return send('mod',id,{action:a==='switchMod'?'toggle':a,tag});
 }
 if(a==='run'&&id==='Play'&&(!state.ready||!state.cfg.game||!state.cfg.folder)){
  go('settings');return toast(!state.ready?'Installa prima dipendenze e runner.':'Scegli cartella e file EXE del gioco.');
 }
 send(a,id);
});
document.addEventListener('input',e=>{if(e.target.id==='search')filterNotes()});
document.addEventListener('change',e=>{
 const id=e.target.dataset.key,v=e.target.value;
 if(id==='filter')return filterNotes();
 if(id==='engine'&&((v==='vise'&&!state.vise)||(v==='kerosene'&&!state.kerosene))){
  e.target.value=state.cfg.engine;return toast('Installa prima '+engines[v]+' dal catalogo.');
 }
 if(['engine','dx','fgStart','outputSize'].includes(id))opt(id,v);
});
window.addEventListener('keydown',e=>{
 if(!state||modal.open)return;
 if(e.key==='F11'){e.preventDefault();send('screen')}
 if(live)return;
 if(e.ctrlKey&&e.key.toLowerCase()==='b'){e.preventDefault();$('#collapse').click()}
 if(e.ctrlKey&&e.key===',')go('settings');
 if(e.altKey&&/^[1-6]$/.test(e.key)){e.preventDefault();go(Object.keys(pages)[+e.key-1])}
 if(e.key==='Escape')go('home');
});
if(host){
 host.addEventListener('message',e=>receive(e.data));send('init');
}else receive({type:'state',data:{cfg:{engine:'base',dx:'Auto',profile:'qhd60',motion:true,video:false},saves:[],installed:[],dupes:[],total:0,modsPath:'',runner:'Anteprima'}});
