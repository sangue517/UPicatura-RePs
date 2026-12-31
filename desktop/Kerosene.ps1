$profileDir=Join-Path (Join-Path $root 'Profili') 'Kerosene'
$modlog=Join-Path $root 'mod-sessione.log'
function ModNote([string]$line){
 [IO.File]::AppendAllText($modlog,"$line`r`n",$utf)
 Note $line
}
function FindKPackage($releases){
 foreach($rel in $releases){
  if($rel.draft -or $rel.tag_name -notmatch '^[A-Za-z0-9._-]+$'){continue}
  $zip=$rel.assets|Where-Object name -Match '^Kerosene-[a-zA-Z0-9._-]+-larp\.zip$'|Select-Object -First 1
  $list=$rel.assets|Where-Object name -Match '^Kerosene-[a-zA-Z0-9._-]+-SHA256SUMS\.txt$'|Select-Object -First 1
  if(!$zip -or !$list){continue}
  foreach($asset in $zip,$list){
   $allowed="https://github.com/ACDevkit/Kerosene/releases/download/$($rel.tag_name)/$($asset.name)"
   if($asset.browser_download_url -ne $allowed){throw 'URL Kerosene non riconosciuto.'}
  }
  return @{zip=$zip;list=$list;tag=$rel.tag_name}
 }
 throw 'Release LARP con elenco SHA-256 non disponibile su GitHub.'
}
function KHash($sums,$name){
 foreach($line in ($sums -split "`n")){
  $pair=$line.Trim() -split '\s+'
  if($pair.Count -eq 2 -and $pair[1].TrimStart('*') -ieq $name -and $pair[0] -match '^[a-f0-9]{64}$'){return $pair[0]}
 }
 throw 'Archivio LARP assente nella lista SHA-256.'
}
function MirrorFile($from,$to){
 if(![IO.File]::Exists($from)){throw "File runner mancante - $from"}
 if([IO.File]::Exists($to) -and (Get-FileHash -LiteralPath $to).Hash -eq (Get-FileHash -LiteralPath $from).Hash){return}
 [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to))
 $tmp=$to+'.'+[guid]::NewGuid().ToString('N')
 [IO.File]::Copy($from,$tmp)
 if([IO.File]::Exists($to)){[IO.File]::Replace($tmp,$to,[NullString]::Value)}
 else{[IO.File]::Move($tmp,$to)}
}
function StageProfile($mode){
 [void][IO.Directory]::CreateDirectory($profileDir)
 MirrorFile "$bin\picatura-$mode.exe" "$profileDir\vodka.exe"
 if($mode -eq 'Agility'){MirrorFile "$bin\D3D12\D3D12Core.dll" "$profileDir\D3D12\D3D12Core.dll"}
 if([IO.File]::Exists("$bin\SDL3.dll")){MirrorFile "$bin\SDL3.dll" "$profileDir\SDL3.dll"}
}
function CheckK {
 foreach($file in 'vodka.exe','mods\ViceHook.dll','mods\Kerosene.asi','xinput1_4.dll'){
  if(![IO.File]::Exists((Join-Path $profileDir $file))){throw "Profilo incompleto - $file. Premi Installa Kerosene."}
 }
 if(![IO.Directory]::Exists("$profileDir\mods\Kerosene")){throw 'Dati Kerosene mancanti. Ripeti installazione.'}
}
function InstallK {
 if(Get-Process -Name vodka -ErrorAction SilentlyContinue){throw 'Chiudi tutti i runner Vodka prima di installare Kerosene.'}
 if($profileDir -match '[%!"&|<>^]'){throw 'Percorso non compatibile con il programma di installazione Kerosene.'}
 if([IO.File]::Exists("$root\Profili\mods\ViceHook.dll")){throw 'Seconda copia ViceHook in Profili/mods. Correggi il conflitto prima di procedere.'}
 $mode='Agility'
 if(([IO.File]::Exists($pref) -and [IO.File]::ReadAllText($pref) -eq 'Windows') -or $cfg.dx -eq 'Windows'){$mode='Windows'}
 if(![IO.File]::Exists("$bin\picatura-$mode.exe")){throw 'Prepara e prova prima il runner con Test DirectX.'}
 $ProgressPreference='SilentlyContinue'
 [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
 $headers=@{'User-Agent'='UPicaturaDesktop'}
 Note 'Ricerca del pacchetto LARP sul repository ACDevkit/Kerosene...'
 $k=GetPackage 'kerosene' $job.tag
 $work=Join-Path $root ('KDownload-'+[guid]::NewGuid().ToString('N'))
 [void][IO.Directory]::CreateDirectory($work)
 $archive=Join-Path $work 'release.zip'
 $unpacked=Join-Path $work 'files'
 try{
  Note "Download $($k.zip.name)"
  Invoke-WebRequest -UseBasicParsing -Uri $k.list.browser_download_url -OutFile "$work\sums.txt" -Headers $headers -TimeoutSec 45
  $expected=KHash ([IO.File]::ReadAllText("$work\sums.txt")) $k.zip.name
  DownloadMod $k.zip.browser_download_url $archive
  if((Get-FileHash -LiteralPath $archive).Hash -ne $expected){throw 'SHA-256 errato. Installazione annullata.'}
  Note 'SHA-256 verificato. Preparazione del profilo separato...'
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  [IO.Compression.ZipFile]::ExtractToDirectory($archive,$unpacked)
  $bat=Get-ChildItem -LiteralPath $unpacked -Recurse -File -Filter install.bat|Sort-Object {$_.FullName.Length}|Select-Object -First 1
  if(!$bat){throw 'install.bat assente nel pacchetto ufficiale.'}
  StageProfile $mode
  Push-Location -LiteralPath $bat.DirectoryName
  try{
   Note "Esecuzione installatore ufficiale $($k.tag) per $profileDir"
   Must $bat.FullName @($profileDir,'/y','/nopause')
  }finally{Pop-Location}
  CheckK
  [IO.File]::WriteAllText("$profileDir\version.txt",$k.tag,$utf)
  Note "Kerosene $($k.tag) installato. Avvia la storia e premi F4."
 }finally{
  if([IO.Directory]::Exists($work)){Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue}
 }
}
function StartTitle([string]$mode){
 $special=($cfg.mods -eq $true -and $cfg.kerosene -eq $true)
 $dir=$bin
 $exe=Join-Path $bin "picatura-$mode.exe"
 $env:LARP_MODS_DIR=if($cfg.modsDir){$cfg.modsDir}else{Join-Path $root 'Mods'}
 $env:LARP_NO_MODS=if($cfg.mods -eq $true){'0'}else{'1'}
 $useVISE=$cfg.mods -and $cfg.engine -eq 'vise'
 if($special -and $useVISE){throw 'Seleziona un solo profilo mod'}
 if($useVISE){
  if(!(ViseReady)){throw 'Installa VISE prima di avviare questo profilo.'}
  if([IO.File]::Exists("$vp\mods\ViceHook.dll") -or [IO.File]::Exists("$vp\mods\Kerosene.asi")){throw 'Loader o plugin duplicato in VISE/mods. Usa plugins.'}
  $profileDir=$vp
  StageProfile $mode
  $dir=$vp
  $exe=Join-Path $dir 'vodka.exe'
  $env:LARP_MODS_DIR=Join-Path $dir 'mods'
  [void][IO.Directory]::CreateDirectory($env:LARP_MODS_DIR)
  if([IO.File]::Exists("$bin\dlss\nvngx_dlss.dll")){$env:LARP_DLSS_PATH="$bin\dlss\nvngx_dlss.dll"}
  if([IO.File]::Exists("$bin\streamline\sl.interposer.dll")){$env:LARP_STREAMLINE_DIR="$bin\streamline"}
  ModNote 'Profilo VISE attivo'
 }
 if($special){
  CheckK
  StageProfile $mode
  $dir=$profileDir
  $exe=Join-Path $dir 'vodka.exe'
  $env:LARP_MODS_DIR=Join-Path $dir 'mods'
  if([IO.File]::Exists("$bin\dlss\nvngx_dlss.dll")){$env:LARP_DLSS_PATH="$bin\dlss\nvngx_dlss.dll"}
  if([IO.File]::Exists("$bin\streamline\sl.interposer.dll")){$env:LARP_STREAMLINE_DIR="$bin\streamline"}
  ModNote 'Profilo Kerosene attivo. Menu F4 in modalita storia.'
 }
 ModNote "Avvio $exe - cartella mod $env:LARP_MODS_DIR"
 if($cfg.mods -eq $true){
  $items=@(Get-ChildItem -LiteralPath $env:LARP_MODS_DIR -File|Where-Object Extension -in '.dll','.asi')
  foreach($item in $items){ModNote "Presente - $($item.Name)"}
  if(!$items.Count){ModNote 'Nessuna DLL o ASI nella cartella attiva. Controlla se hai estratto una sottocartella.'}
  if(!$special -and ($items.Name -contains 'Kerosene.asi')){ModNote 'Per Kerosene usa il profilo dedicato e il pulsante Installa Kerosene.'}
 }else{ModNote 'Mod disattivate. Uso il runner standard.'}
 Set-Location -LiteralPath $dir
 GameSession $exe $dir $cfg.game
}
# The worker keeps the original process object. The UI can request a stop only
# for its own worker, never for a process name or a PID supplied by a file.
function GameSession($exe,$dir,$game){
 $tag=Join-Path $root "play-$PID"
 $p=[Diagnostics.Process]::new()
 $p.StartInfo.FileName=$exe
 $p.StartInfo.WorkingDirectory=$dir
 $p.StartInfo.UseShellExecute=$false
 $p.StartInfo.CreateNoWindow=$true
 $p.StartInfo.Arguments='run "'+$game+'" --execute --console series-s'
 $p.StartInfo.RedirectStandardOutput=$true
 $p.StartInfo.RedirectStandardError=$true
 $script:badSDK=$false
 $script:rc=-1
 $env:PICATURA_METRICS=$tag+'.fps'
 if(!$logDir){$logDir=$root}
 $stdout=Join-Path $logDir 'gioco-out.log'
 $stderr=Join-Path $logDir 'gioco-err.log'
 $outStream=$null
 $errStream=$null
 $closing=$false
 $forced=$false
 try{
  foreach($suffix in '.ready','.stop','.force','.fps','.gpu','.sensors','.info','.live'){[IO.File]::Delete($tag+$suffix)}
  $outStream=[IO.FileStream]::new($stdout,[IO.FileMode]::Create,[IO.FileAccess]::Write,[IO.FileShare]::ReadWrite,65536,$true)
  $errStream=[IO.FileStream]::new($stderr,[IO.FileMode]::Create,[IO.FileAccess]::Write,[IO.FileShare]::ReadWrite,8192,$true)
  if(!$p.Start()){throw 'Avvio runner non riuscito.'}
  $copyOut=$p.StandardOutput.BaseStream.CopyToAsync($outStream)
  $copyErr=$p.StandardError.BaseStream.CopyToAsync($errStream)
  [IO.File]::WriteAllText($tag+'.ready','1')
  if(Get-Command InitSession -ErrorAction SilentlyContinue){try{InitSession}catch{Note "Telemetria: $_"}}
  while(!$p.WaitForExit(450)){
   if($elapsed){try{Snapshot}catch{if(!$sampleWarning){Note "Sensori: $_";$sampleWarning=$true}}}
   if(!$closing -and [IO.File]::Exists($tag+'.stop')){
    $closing=$true
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $p.Refresh()
    [void]$p.CloseMainWindow()
    Note 'Richiesta chiusura del gioco. Attendo il salvataggio e la chiusura.'
   }
   if($closing -and !$forced -and $clock.Elapsed.TotalSeconds -ge 10 -and [IO.File]::Exists($tag+'.force')){
    if(!$p.HasExited){$p.Kill();$forced=$true}
   }
  }
  $script:rc=$p.ExitCode
  if($elapsed){try{Snapshot $true}catch{Note "Fine telemetria: $_"}}
  [void]$copyOut.Wait(3000)
  [void]$copyErr.Wait(3000)
 }finally{
  if($outStream){$outStream.Dispose()}
  if($errStream){$errStream.Dispose()}
  $p.Dispose()
  foreach($suffix in '.ready','.stop','.force','.fps','.gpu','.sensors','.info','.live'){[IO.File]::Delete($tag+$suffix)}
 }
 foreach($path in $stdout,$stderr){
  $last=Get-Content -LiteralPath $path -Encoding UTF8 -Tail 80
  if($last){Note ($last -join [Environment]::NewLine)}
  if(!$closing -and ($last -match '887[Ee]0003')){$script:badSDK=$true}
  $events=Get-Content -LiteralPath $path -Encoding UTF8 -TotalCount 2000 | Where-Object {$_ -match 'Mod |ViceHook|Kerosene'}
  if($events){[IO.File]::AppendAllLines($modlog,[string[]]$events,$utf)}
 }
 if($forced){Note 'Gioco terminato forzatamente.';exit 4}
 if($closing){Note 'Sessione chiusa su richiesta.';exit 0}
}
