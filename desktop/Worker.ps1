param([ValidateSet('Setup','Play','Test','Check','Update','Undo','Audit','Desktop','Kerosene','Warm','ModAction','Catalog','Checking')][string]$Action)
$ErrorActionPreference='Stop'
$root=$PSScriptRoot
$log=Join-Path $root 'ultima-sessione.log'
$src=Join-Path $root 'runner-120-r1'
$bin=Join-Path $src 'target\release'
$pref=Join-Path $root 'modalita.txt'
$utf=[Text.UTF8Encoding]::new($false)
$repo='https://github.com/casperfiveoneseven-debug/demotest-launcer-brow.git'
$stateFile=Join-Path $root 'runners120.json'
$pending=Join-Path $root 'commit.txt'
function SaveState($current,$previous){
 $tmp=$stateFile+'.new'
 $json=@{current=$current;previous=$previous}|ConvertTo-Json
 [IO.File]::WriteAllText($tmp,$json,$utf)
 if([IO.File]::Exists($stateFile)){[IO.File]::Replace($tmp,$stateFile,[NullString]::Value)}
 else{[IO.File]::Move($tmp,$stateFile)}
}
function SelectRunner($name){
 if($name -cnotmatch '^(runner-120-r1|github-[0-9a-f]{16}-[0-9a-f]{8})$'){throw 'Nome runner non valido.'}
 $script:src=Join-Path $root $name
 $script:bin=Join-Path $script:src 'target\release'
}
function CheckRemote {
 $env:GIT_TERMINAL_PROMPT='0'
 $env:GCM_INTERACTIVE='Never'
 $ref=& git.exe -c http.lowSpeedLimit=1 -c http.lowSpeedTime=15 ls-remote --exit-code $repo refs/heads/main
 if($LASTEXITCODE -ne 0 -or $ref -cnotmatch '^([a-f0-9]{40}(?:[a-f0-9]{24})?)\s+refs/heads/main$'){throw 'Impossibile leggere main su GitHub. Verifica rete e installazione Git.'}
 return $Matches[1]
}
function PrepareUpdate($sha){
 $env:GIT_TERMINAL_PROMPT='0'
 $env:GCM_INTERACTIVE='Never'
 Note "Download del commit $sha"
 Must git.exe @('clone','--depth','1','--branch','main','--single-branch','--',$repo,$src)
 $actual=& git.exe -C $src rev-parse HEAD
 if($LASTEXITCODE -ne 0 -or $actual -cne $sha){throw 'Il commit e cambiato. Ripeti Controlla GitHub.'}
 Must git.exe @('-C',$src,'log','-1','--format=%h %s')
 foreach($item in 'apps/larp/src/picatura.rs','apps/larp/src/mods.rs','scripts/get-runtimes.ps1','Cargo.lock'){
  if(![IO.File]::Exists((Join-Path $src $item))){throw "Struttura runner non compatibile. Manca $item"}
 }
 if(![IO.File]::Exists((Join-Path $src 'apps/larp/src/picatura/budget.rs'))){throw 'Il runner GitHub non include Margine 60. Mantieni la build inclusa 1.2.0.'}
 $build=Join-Path $src 'apps/larp/build.rs'
 $raw=[IO.File]::ReadAllText($build)
 if(!$raw.Contains('PICATURA_SYSTEM_DX')){
  $fragment='if std::env::var("CARGO_CFG_TARGET_ENV")'
  if(!$raw.Contains($fragment)){throw 'Build DirectX non riconosciuta. Runner precedente conservato.'}
  $patch='println!("cargo:rerun-if-env-changed=PICATURA_SYSTEM_DX"); if std::env::var_os("PICATURA_SYSTEM_DX").is_none() && '
  [IO.File]::WriteAllText($build,$raw.Replace($fragment,$patch+$fragment),$utf)
 }
}
function Note([string]$s) {
 [IO.File]::AppendAllText($log,"$s`r`n",$utf)
}
function Native($program,[string[]]$params) {
 $ErrorActionPreference='Continue'
 $script:badSDK=$false
 $global:LASTEXITCODE=$null
 if(!(Get-Command $program -CommandType Application -ErrorAction SilentlyContinue)){throw "Eseguibile non trovato - $program"}
 & $program @params 2>&1 | ForEach-Object {
  $line=$_.ToString()
  if($line -match '887[eE]0003'){ $script:badSDK=$true }
  if($script:watchMods -and ($line.Contains('Mod ') -or $line.Contains('ViceHook') -or $line.Contains('Kerosene'))){[IO.File]::AppendAllText($modlog,$line+[Environment]::NewLine,$utf)}
  Note $line
 }
 $script:rc=$LASTEXITCODE
 if($null -eq $script:rc){throw "Non riesco ad avviare $program"}
}
function Must($program,[string[]]$params) {
 Native $program $params
 if($script:rc -ne 0){throw "$program ha restituito $script:rc. Controlla il registro."}
}
function Package([string]$id,[string]$options=''){
 if(!(Get-Command winget.exe -ErrorAction SilentlyContinue)){throw 'Installa App Installer di Microsoft (WinGet) e riprova.'}
 Note "Installazione di $id. Se richiesto, conferma nella finestra di Windows."
 $a=@('install','--exact','--id',$id,'--source','winget','--disable-interactivity','--accept-source-agreements','--accept-package-agreements')
 if($options){$a+=@('--override',$options)}
 Must winget.exe $a
}
function Tools {
 $vswhere="${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
 $vs=$null
 if(Test-Path -LiteralPath $vswhere){$vs=& $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath}
 if(!$vs){Package 'Microsoft.VisualStudio.2022.BuildTools' '--wait --passive --norestart --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended'}
 $env:PATH="$env:USERPROFILE\.cargo\bin;$env:PATH"
 if(!(Get-Command rustup.exe -ErrorAction SilentlyContinue)){Package 'Rustlang.Rustup'}
 if(!(Get-Command git.exe -ErrorAction SilentlyContinue)){Package 'Git.Git'}
 $env:PATH="$env:ProgramFiles\Git\cmd;$env:PATH"
 $dxc=Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\dxc.exe" -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | Select-Object -First 1
 if(!$dxc -and !(Get-Command dxc.exe -ErrorAction SilentlyContinue)){
  Package 'Microsoft.WindowsSDK.10.0.26100'
 }
 if($dxc){$env:DXC=$dxc.FullName}
 Note 'Controllo della toolchain Rust x64...'
 Must rustup.exe @('toolchain','install','1.98.1-x86_64-pc-windows-msvc','--profile','minimal')
}
function BuildRunner([string]$mode) {
 $env:RUSTFLAGS='-C target-cpu=x86-64-v3'
 $env:CARGO_ENCODED_RUSTFLAGS=$null
 $env:CARGO_TARGET_DIR=Join-Path $src 'target'
 $env:PICATURA_SYSTEM_DX=$null
 if($mode -eq 'Windows'){$env:PICATURA_SYSTEM_DX='1'}
 Note "Compilazione $mode in corso. Il primo avvio richiede diversi minuti."
 Must cargo.exe @('+1.98.1-x86_64-pc-windows-msvc','build','--release','--locked','-p','larp','-j','4')
 $path=Join-Path $bin "picatura-$mode.exe"
 Copy-Item -LiteralPath "$bin\vodka.exe" -Destination $path -Force
}
function Install {
 if(!(Test-Path -LiteralPath $src)){
  Note 'Estrazione di U picatura 1.2.0...'
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $stage=Join-Path $root ([guid]::NewGuid().ToString())
  [IO.Compression.ZipFile]::ExtractToDirectory("$root\Runner.zip",$stage)
  [IO.Directory]::Move($stage,$src)
 }
 Set-Location -LiteralPath $src
 Tools
 BuildRunner Agility
 foreach($part in 'D3D12','DLSS','Streamline','SDL3'){
  Note "Verifica e installazione $part..."
  try { & "$src\scripts\get-runtimes.ps1" -Destination $bin -Components $part *>&1 | ForEach-Object {Note $_.ToString()} }
  catch {
   Note "Avviso $part - $($_.Exception.Message)"
   if($part -eq 'D3D12'){Note 'Provo la versione DirectX di Windows.';BuildRunner Windows; [IO.File]::WriteAllText($pref,'Windows')}
   else {$script:optional=$true}
  }
 }
}
function ValidateGame($c){
 if(![IO.Directory]::Exists($c.folder)){throw 'Seleziona la cartella del gioco.'}
 $folder=[IO.Path]::GetFullPath($c.folder).TrimEnd([IO.Path]::DirectorySeparatorChar)+[IO.Path]::DirectorySeparatorChar
 if(![IO.File]::Exists($c.game) -or [IO.Path]::GetExtension($c.game) -ine '.exe' -or ![IO.Path]::GetFullPath($c.game).StartsWith($folder,[StringComparison]::OrdinalIgnoreCase)){throw 'Scegli un file EXE nella cartella del gioco.'}
 if([IO.Path]::GetFileName($c.game) -match '^(vodka|picatura-.*|AmericasLauncher|UPicatura.*|larp)\.exe$'){throw 'Scegli il gioco, non il launcher o il runner.'}
 $r=[IO.BinaryReader]::new([IO.File]::OpenRead($c.game))
 try {
  if($r.ReadUInt16() -ne 0x5a4d){throw 'File EXE non valido.'}
  $r.BaseStream.Position=60
  $r.BaseStream.Position=$r.ReadUInt32()
  if($r.ReadUInt32() -ne 17744 -or $r.ReadUInt16() -ne 34404){throw 'Serve un eseguibile x64 del gioco.'}
 }finally{$r.Dispose()}
}
function Probe([string]$mode) {
 Note "Test D3D12 - $mode"
 Native "$bin\picatura-$mode.exe" @('translate','--pipelines','--jobs','1',"$src\Cargo.toml")
}
try{
 $cfg=Get-Content -Raw -Encoding UTF8 -LiteralPath "$root\settings.json" | ConvertFrom-Json
 if([IO.File]::Exists("$root\modules\Store.ps1")){
  . "$root\modules\Store.ps1"
  . "$root\modules\Catalog.ps1"
  . "$root\SaveFunctions.ps1"
  Paths
 }
 $win=Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
 Note "U picatura Desktop 1.2.0   $Action   Windows $($win.CurrentBuild).$($win.UBR)"
 if($Action -in 'Play','Warm'){ValidateGame $cfg}
 Get-ChildItem Env: | Where-Object Name -like 'LARP_*' | ForEach-Object {[Environment]::SetEnvironmentVariable($_.Name,$null,'Process')}
 $env:PATH="$env:USERPROFILE\.cargo\bin;$env:PATH"
 $script:optional=$false
 $env:PATH="$env:ProgramFiles\Git\cmd;$env:PATH"
 $active='runner-120-r1'
 $previous=''
 if([IO.File]::Exists($stateFile)){
  $state=[IO.File]::ReadAllText($stateFile)|ConvertFrom-Json
  $active=$state.current
  $previous=$state.previous
 }
 SelectRunner $active
 if($Action -eq 'Checking'){
  $issues=@(LocalIssues)
  if(!$issues.Count){$issues=@('Tutto a posto')}
  WriteState "$root\checking.json" @{lines=$issues}
  Note ($issues -join [Environment]::NewLine)
  exit 0
 }
 if($Action -in 'Play','Kerosene','ModAction','Catalog'){
  if([IO.File]::Exists("$root\modules\Session.ps1")){. "$root\modules\Session.ps1"}
  . "$root\Kerosene.ps1"
  if($Action -eq 'Catalog'){CatalogCheck;exit 0}
  if($Action -eq 'ModAction'){$job=ReadState "$root\job.json" $null;ModAction $job;exit 0}
  if($Action -eq 'Kerosene'){
   BackupBeforeMod
   if($active -ne 'runner-120-r1'){$pref=Join-Path $src 'modalita.txt'}
   InstallK
   exit 0
  }
  [IO.File]::WriteAllText($modlog,"Test DirectX prima del caricamento delle mod."+[Environment]::NewLine,$utf)
 }
 if($Action -in 'Audit','Desktop'){
  . "$root\Health.ps1"
  if($Action -eq 'Audit'){Audit}else{DownloadDesktop}
  exit 0
 }
 if($Action -eq 'Undo'){
  if(!$previous){throw 'Nessuna versione precedente disponibile.'}
  SelectRunner $previous
  if(![IO.File]::Exists("$bin\picatura-Agility.exe")){throw 'Versione precedente non installata.'}
  SaveState $previous $active
  Note "Runner ripristinato - $previous"
  exit 0
 }
 if($Action -in 'Check','Update'){
  $sha=CheckRemote
  Note "Runner locale - $active"
  Note "GitHub main - $sha"
  if($sha -eq '3e6897c01731f317fd1b4500128cc38a664eb86f6c307a299297192434389920' -and $active -eq 'runner-120-r1'){Note 'GitHub e ancora alla 1.0.0. Conservata la versione inclusa.';exit 0}
  if($active.StartsWith("github-$($sha.Substring(0,16))-") -and [IO.File]::Exists("$bin\picatura-Agility.exe") -and (& git.exe -C $src rev-parse HEAD) -ceq $sha){Note 'Runner gia aggiornato.';exit 0}
  if($Action -eq 'Check'){
   [IO.File]::WriteAllText($pending,$sha)
   Note 'Versione GitHub diversa dalla copia locale. Premi Aggiorna runner per installarla.'
   exit 0
  }
  if(![IO.File]::Exists($pending) -or [IO.File]::ReadAllText($pending) -cne $sha){throw 'Premi Controlla GitHub e verifica il commit prima di aggiornare.'}
  $candidate="github-$($sha.Substring(0,16))-"+[guid]::NewGuid().ToString('N').Substring(0,8)
  SelectRunner $candidate
  $pref=Join-Path $src 'modalita.txt'
  PrepareUpdate $sha
 }elseif($active -ne 'runner-120-r1'){$pref=Join-Path $src 'modalita.txt'}
 if($Action -in 'Setup','Update'){
  [IO.File]::WriteAllText($pref,'Agility')
  Install
 }
 if(!(Test-Path -LiteralPath "$bin\picatura-Agility.exe")){throw 'Premi prima Installa dipendenze e runner.'}
 Set-Location -LiteralPath $src
 $env:LARP_CACHE_DIR="$root\Cache"
 $env:LARP_DATA_DIR=if($cfg.data){$cfg.data}else{"$root\Dati"}
 $env:LARP_GAME_DIR=$cfg.folder
 $env:LARP_SHADER_REPLACE="$bin\shader-replace"
 if(![IO.Directory]::Exists($env:LARP_SHADER_REPLACE)){$env:LARP_SHADER_REPLACE="$src\target\shader-replace"}
 if(![IO.Directory]::Exists($env:LARP_SHADER_REPLACE)){throw 'Shader mancanti. Ripeti la preparazione.'}
 foreach($dir in "$root\Cache\shaders","$root\Dati"){[void][IO.Directory]::CreateDirectory($dir)}
 $env:LARP_FRAME_GENERATION='off'
 $env:LARP_MODS_DIR=if($cfg.modsDir){$cfg.modsDir}else{Join-Path $root 'Mods'}
 [void][IO.Directory]::CreateDirectory($env:LARP_MODS_DIR)
 $env:LARP_NO_MODS='1'
 $env:LARP_LOG='info'
 $env:PICATURA_PROFILE='smooth4070'
 if($cfg.profile -in 'smooth4070','steady40','start50','manual50','adaptive60'){$env:PICATURA_PROFILE=$cfg.profile}
 [void][IO.Directory]::CreateDirectory((Join-Path $env:LOCALAPPDATA 'U-picatura'))
 Note "Profilo $env:PICATURA_PROFILE - Series S - FG off"
 $env:NO_COLOR='1'
 $mode='Agility'
 if(([IO.File]::Exists($pref)) -and [IO.File]::ReadAllText($pref) -eq 'Windows'){$mode='Windows'}
 if($cfg.dx -eq 'Windows'){$mode='Windows'}
 if($cfg.dx -eq 'Agility'){$mode='Agility'}
 if($mode -eq 'Windows' -and ![IO.File]::Exists("$bin\picatura-Windows.exe")){BuildRunner Windows}
 Probe $mode
 if($script:rc -ne 0 -and $script:badSDK -and $mode -eq 'Agility' -and $cfg.dx -eq 'Auto'){
  Note 'Errore 0x887E0003. Provo DirectX di Windows senza gli export Agility.'
  $mode='Windows'
  if(![IO.File]::Exists("$bin\picatura-Windows.exe")){BuildRunner Windows}
  Probe $mode
 }
 if($script:rc -ne 0){throw "Test D3D12 fallito ($mode). Leggi il registro prima di avviare il gioco."}
 [IO.File]::WriteAllText($pref,$mode)
 Note "Test D3D12 superato con $mode."
 if($Action -eq 'Update'){
  SaveState $candidate $active
  Note "Runner attivo - $sha"
 }
 if($Action -eq 'Warm'){
  Note 'Preparazione shader Series S in corso. Il primo passaggio puo richiedere diversi minuti.'
  Must "$bin\picatura-$mode.exe" @('prepare-shaders','--console','series-s','--prepare-mode','balanced','--jobs','4')
  Note 'Preparazione shader completata.'
  exit 0
 }
 if($Action -eq 'Play'){
  Set-Location -LiteralPath $bin
  Note "Avvio gioco in corso - Series S - FG disattivata - $mode"
  $env:PICATURA_ORDER=Join-Path $root 'ordine.txt'
  StartTitle $mode
  if($script:rc -ne 0 -and $script:badSDK -and $mode -eq 'Agility' -and $cfg.dx -eq 'Auto'){
   Note 'Avvio fallito con 0x887E0003. Secondo tentativo con DirectX di Windows.'
   Set-Location -LiteralPath $src
   $mode='Windows'
   if(![IO.File]::Exists("$bin\picatura-Windows.exe")){BuildRunner Windows}
   Probe $mode
   if($script:rc -ne 0){throw 'Anche il test DirectX di Windows non e riuscito.'}
   Set-Location -LiteralPath $bin
   StartTitle $mode
   if($script:rc -eq 0){[IO.File]::WriteAllText($pref,$mode)}
  }
  if($script:rc -ne 0){throw "Il gioco si e' chiuso con codice $script:rc."}
  Note 'Sessione conclusa.'
 }
 if($script:optional){Note 'Runner pronto. Alcuni componenti facoltativi non sono installati. Vedi registro.';exit 2}
 exit 0
}catch{Note "ERRORE - $($_.Exception.Message) (riga $($_.InvocationInfo.ScriptLineNumber))";exit 1}
