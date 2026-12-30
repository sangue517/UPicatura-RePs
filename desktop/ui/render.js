'use strict';
const $=q=>document.querySelector(q);
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const svg=k=>k?'<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'+icons[k]+'</svg>':'';
const btn=(a,t,i='',cls='',id='',disabled=false)=>`<button data-a="${a}" data-id="${esc(id)}" class="${cls}" ${disabled?'disabled':''}>${svg(i)}${esc(t)}</button>`;
const icon=(a,t,i,id='')=>`<button data-a="${a}" data-id="${esc(id)}" class="icon flat ${a==="exit"?"exit":""}" title="${esc(t)}" aria-label="${esc(t)}">${svg(i)}</button>`;
const openDir=(id,t)=>btn('open',t,'FolderOpen','sm',id);
const run=(id,t,i='RefreshCw',style='sm')=>btn('run',t,i,style,id,!!busy);
const pill=(t,cls='')=>`<span class="pill ${cls}">${esc(t)}</span>`;
const head=(title,desc='')=>`<div class="pageHead"><h1>${title}</h1>${desc?'<p>'+desc+'</p>':''}</div>`;
const select=(key,obj,val,label)=>`<select aria-label="${label}" data-key="${key}">${Object.entries(obj).map(([v,n])=>`<option value="${esc(v)}" ${val===v?'selected':''}>${esc(n)}</option>`).join('')}</select>`;
const toggle=(id,title,desc)=>`<div class="field"><div><h3>${title}</h3><p>${desc}</p></div><button role="switch" aria-label="${title}" aria-checked="${!!state.cfg[id]}" data-a="toggle" data-id="${id}" class="toggle"></button></div>`;
const time=(s=0)=>[Math.floor(s/3600),Math.floor(s/60)%60,Math.floor(s)%60].map(n=>String(n).padStart(2,'0')).join(':');
const profiles={smooth4070:'RTX 4070 · Fluido',steady40:'Stabile · 40',start50:'Bilanciato',manual50:'Manuale',adaptive60:'Margine 60 · Test'};
const engines={base:'Standard',kerosene:'Kerosene',vise:'VISE'};
const pages={home:['Home','House'],mods:['Mod','Puzzle'],saves:['Salvataggi','Archive'],perf:['Prestazioni','Gauge'],notes:['Note di rilascio','FileText'],settings:['Impostazioni','Settings']};
function navigation(){
 const links=Object.entries(pages).map(([id,[t,i]],n)=>`<button data-a="nav" data-id="${id}" title="${t} (Alt+${n+1})" aria-label="${t}" ${view===id?'class="active" aria-current="page"':''}>${svg(i)}<span>${t}</span></button>`);
 $('#sideEnd').innerHTML=links.pop();
 $('#nav').innerHTML='<div class="label">Menu</div>'+links.join('');
 $('#collapse').innerHTML=svg(state.cfg.collapsed?'PanelLeft':'PanelLeftClose');
 $('#collapse').setAttribute('aria-expanded',!state.cfg.collapsed);
 $('#status').innerHTML=svg('Gamepad2')+esc(live?'Partita in corso':busy?tasks[busy]:state.ready?'Runner '+state.version+' pronto':'Runner da configurare');
}
function home(){
 const c=state.cfg;
 const stat=(i,t,v)=>`<div><small>${svg(i)}${t}</small><b class="num">${esc(v)}</b></div>`;
 return `<section class="hero"><div class="label">Modalità storia</div><h1>Grand Theft<br>Auto VI</h1>
 <div class="meta">${svg('Gauge')}${profiles[c.profile]}<i></i>${c.mods?engines[c.engine]+' · Mod attive':'Mod disattivate'}</div>
 <div class="actions">${run('Play',busy==='Play'?'Verifica in corso…':'Avvia gioco','Play','primary')}${btn('nav',state.ready?'Prestazioni':'Configura','SlidersHorizontal','glass',state.ready?'perf':'settings')}</div>
 <div class="summary">${stat('Clock','Tempo totale',time(state.total))}${stat('Archive','Salvataggi',state.saves.length)}${stat('Puzzle','Mod attive',state.installed.filter(x=>x.enabled).length)}${stat('Monitor','DirectX 12',c.dx)}</div></section>`;
}
function slot(s,edit=false){
 return `<div class="line"><span class="circle">${svg('Save')}</span><div><b>${esc(s.name)}</b><p>${esc(s.date)} · Storia ${s.percent==null?'N/D':esc(s.percent)+'%'}</p></div>${edit?icon('rename','Rinomina nel launcher','Pencil',s.key):''}</div>`;
}
function saves(){
 return head('Salvataggi','Rinomina gli slot nel launcher senza alterare i dati del gioco. La percentuale appare solo se indicata nel titolo del salvataggio.')+
 `<div class="actions">${btn('pick','Importa saves','Download','primary','import')}${openDir('saves','Apri saves')}${openDir('backup','Backup importazioni')}${openDir('game','Directory gioco')}${icon('init','Aggiorna elenco','RefreshCw')}</div>
 <div class="card"><small class="path">${esc(state.savesPath||'Seleziona il gioco e avvialo una volta.')}</small>${state.saves.map(s=>slot(s,true)).join('')||'<p>Nessun salvataggio riconosciuto.</p>'}</div>`;
}
const catalog={vise:['VISE','Loader richiesto da Modmee e da molti altri plugin.'],kerosene:['Kerosene','Profilo dedicato con ViceHook. Alternativo al profilo VISE.'],modmee:['Modmee','Editor del personaggio. Richiede il profilo VISE.']};
function modCard([id,[name,desc]]){
 const release=state.catalog?.items?.[id], blocked=id==='modmee'&&!state.vise;
 const tags=Object.fromEntries((release?.tags||[]).map(t=>[t,t]));
 return `<div class="card mod"><div class="row"><span class="circle">${svg(id==='vise'?'Layers':'Puzzle')}</span><h2>${name}</h2><div class="spacer"></div>${btn('repo','GitHub','ArrowUpRight','flat sm',id)}</div><p>${desc}</p>
 ${release?.error?'<small class="warn">'+esc(release.error)+'</small>':''}
 ${select('tag-'+id,{'':'Ultima compatibile '+(release?.latest||''),...tags},'','Release '+name)}
 <div class="actions">${btn('install',blocked?'Prima installa VISE':'Installa '+name,'Download','primary wide',blocked?'vise':id,!!busy)}</div></div>`;
}
function installed(x){
 const newTag=state.catalog?.items?.[x.id]?.latest;
 const update=newTag&&newTag!==x.version;
 return `<div class="row"><div class="text spacer"><b>${esc(catalog[x.id]?.[0]||x.name)}</b><p>${esc(x.version||'Versione N/D')}${x.local?' · Verifica manuale':''}</p></div>${pill(x.enabled?'Attiva':'Inattiva',x.enabled?'good':'')}${update?btn('install','Aggiorna a '+newTag,'Download','sm',x.id):''}
 ${x.local?icon('up','Anticipa caricamento','ArrowUp',x.id):''}
 ${btn('switchMod',(x.local?!x.off:x.enabled)?'Disattiva':'Attiva','Power','sm',x.id)}${btn('remove','Disinstalla','Trash2','sm',x.id)}</div>`;
}
function mods(){
 const c=state.cfg,cat=state.catalog;
 return head('Mod','Usa un solo profilo alla volta. I file DLL e ASI esterni eseguono codice sul PC. Usa solo fonti fidate.')+
 `<section class="card">${toggle('mods','Attiva mod',engines[c.engine]+' · '+esc(state.modsPath))}
 <div class="actions">${select('engine',engines,c.engine,'Profilo mod')}${openDir('mods','Cartella mod')}${openDir('modlog','Registro mod')}${openDir('archive','Backup salvataggi')}</div>
 <div class="tagRow">${pill(state.vise?'VISE installato':'VISE mancante',state.vise?'good':'warn')}${pill(state.kerosene?'Kerosene installato':'Kerosene assente')}
 ${state.dupes.length?pill('Duplicati · '+state.dupes.join(', '),'warn'):''}</div>
 ${state.installed.some(x=>x.id==='modmee')&&(!c.mods||c.engine!=='vise'||!state.vise)?'<p class="warn">Modmee richiede VISE attivo. Seleziona VISE e attiva le mod.</p>':''}</section>
 <div class="actions"><h2>Catalogo</h2><span class="spacer"></span><small>${cat?esc(cat.date)+(cat.offline?' · Cache o dati parziali':''):''}</small>${run('Catalog','Controlla aggiornamenti mod')}</div>
 <div class="grid">${Object.entries(catalog).map(modCard).join('')}</div>
 <h2>Mod installate</h2><div class="card"><p>La freccia sposta un plugin Standard prima del precedente. Il runner dà precedenza ai loader di sistema. Il filtro globale e il profilo determinano lo stato effettivo.</p>${state.installed.map(installed).join('')||'<small>Nessuna mod gestita o locale rilevata.</small>'}</div>`;
}
function perf(){
 const c=state.cfg;
 return head('Prestazioni','Confronta lo stesso tratto del prologo dopo un primo passaggio di riscaldamento. La frequenza impostata è un obiettivo, non una misura.')+
 '<div class="grid">'+Object.entries(profiles).map(([k,t],i)=>`<div class="card"><h2>${t}</h2><p>${['DLSS 50% · obiettivo 60 FPS. Riduce il carico di rendering sulla RTX 4070.','DLSS 50% · obiettivo 40 FPS. Provalo se la frequenza oscilla tra 38 e 50.','DLSS 58% · obiettivo 60 FPS. Più dettaglio a un costo GPU maggiore.','Usa le impostazioni del runner senza imporre un preset di risoluzione.','Sperimentale · 1080p e DLSS 50%. Reflex senza Boost, distanza al 60%, folla e traffico adattivi. Il carico GPU può comunque raggiungere il 100%.'][i]}</p><div class="spacer"></div>${btn('profile',c.profile===k?'Selezionato':'Seleziona',c.profile===k?'Check':'ArrowRight',c.profile===k?'primary':'',k)}</div>`).join('')+
 '</div><div class="card"><h2>Strumenti</h2><p>Frame generation disattivata nei profili. Prepara la cache prima della partita e confronta i tempi dei frame nei report.</p><div class="actions">'+run('Warm','Prepara cache','Cpu')+run('Test','Test DirectX','Monitor')+openDir('diagnostics','Diagnostica')+openDir('f9','Dati F9')+'</div></div>';
}
const notesData=[
 ['1.2.1','30 dicembre 2026','Fix','Aggiornamenti da sangue517/UPicatura-RePs. Le modifiche al launcher o al README non richiedono una nuova compilazione del runner.'],
 ['1.2.0','30 dicembre 2026','Performance','Margine 60 regola il carico della scena. I nuovi report distinguono i frame avviati dagli intervalli fra chiamate Present riuscite.'],
 ['1.1.1','30 dicembre 2026','Fix','Finestra Windows massimizzata e installazione VISE con verifica dei file e backup del profilo precedente.'],
 ['1.1.0','30 dicembre 2026','Nuovo','Interfaccia a schermo intero, salvataggi, catalogo e profili separati per VISE e Kerosene.'],
 ['1.1.0','30 dicembre 2026','Performance','Il video si ferma in partita. Il runner registra gli intervalli più lunghi per individuare gli scatti.'],
 ['1.1.0','30 dicembre 2026','Fix','Verifica dei pacchetti e avviso se manca VISE. Backup prima di modificare le installazioni.'],
 ['1.0.4','Anteprima','Performance','Profili RTX 4070 e 40 FPS, preparazione cache e arresto del gioco.'],
 ['1.0.3','30 dicembre 2026','Nuovo','Installazione di Kerosene e gestione di ViceHook.']];
function notes(){
 return head('Note di rilascio')+'<div class="actions">'+svg('Search')+'<input class="spacer" aria-label="Cerca nelle note" placeholder="Cerca versione o modifica" id="search">'+select('filter',{'':'Tutte le categorie',Nuovo:'Nuovo',Fix:'Fix',Performance:'Performance'},'','Categoria')+'</div><div class="stack" id="results"></div>';
}
function filterNotes(){
 const str=$('#search').value.toLowerCase(), tag=$('[data-key=filter]').value;
 $('#results').innerHTML=notesData.filter(row=>(!tag||tag===row[2])&&row.join(' ').toLowerCase().includes(str)).map(([v,d,t,s])=>`<div class="card"><div class="row"><h2>v${v}</h2>${pill(t)}<small>${d}</small></div><p>${s}</p></div>`).join('')||'<p>Nessuna corrispondenza.</p>';
}
function settings(){
 const c=state.cfg;
 return head('Impostazioni')+`<div class="card"><div class="row"><h2>Runner e launcher</h2>${pill(state.ready?'Installato · '+state.version:'Da installare',state.ready?'good':'warn')}<small>${esc(state.runner)}</small></div>
 <div class="actions">${run('Checking','Checking','ShieldCheck','primary')}${run('Audit','Controlla aggiornamenti')}${run('Setup','Installa dipendenze e runner','Wrench')}${run('Undo','Ripristina runner','RotateCcw')}${btn('nav','Aggiorna VISE e Kerosene','Puzzle','sm','mods')}${btn('repo','GitHub','GitBranch','sm','launcher')}</div>
 <div class="actions"><b>DirectX 12</b>${select('dx',{Auto:'Automatico',Windows:'Windows',Agility:'Agility SDK'},c.dx,'DirectX 12')}${openDir('log','Ultimo log')}${openDir('download','Download')}</div></div>
 <section class="card"><h2>Percorsi</h2>${Object.entries({folder:'Cartella gioco',game:'Eseguibile del gioco',data:'Dati e salvataggi · sopra la cartella ID',modsDir:'Mod standard',logs:'Log del launcher'}).map(([k,t])=>`<div class="field"><div><h3>${t}</h3><small class="path">${esc(c[k]||'Da selezionare')}</small></div>${btn('pick','Scegli','Folder','sm',k)}${k==='game'?'':icon('open','Apri '+t,'FolderOpen',k==='folder'?'game':k==='modsDir'?'standard':k)}</div>`).join('')}<small>La selezione di un percorso diverso non trasferisce i file esistenti.</small></section>
 <div class="card"><h2>Interfaccia</h2>${toggle('video','Video in Home','YouTube · avvio senza audio. Immagine locale se il video non è disponibile.')}${toggle('motion','Animazioni','Disattiva per ridurre i movimenti e usare lo sfondo statico.')}${toggle('contrast','Contrasto elevato','Aumenta la leggibilità dei pannelli.')}<p>Alt + 1–6 per navigare · Ctrl + B per il menu · F11 per massimizzare o ripristinare la finestra · Esc per tornare alla Home.</p></div>`;
}
