$ErrorActionPreference='Stop'
$root=$PSScriptRoot
$utf=[Text.UTF8Encoding]::new($false)
$script:proc=$null
$script:busy=''
$script:playing=$false
$script:closing=$null
$script:workerTag=''
$script:pendingVise=$null
$script:pendingImport=$null
$script:requests=[Collections.Generic.Queue[string]]::new()
function Send($type,$data){
 $msg=@{type=$type;data=$data}|ConvertTo-Json -Compress -Depth 12
 $web.CoreWebView2.PostWebMessageAsJson($msg)
}
function Toast([string]$text){Send 'toast' $text}
function ViewState{
 Paths
 $saves=$null;$slots=@()
 try{$saves=SavePath $cfg.game;$slots=@(SaveList $saves|Sort-Object stamp -Descending)}catch{Toast "Salvataggi non leggibili. Controlla il percorso dati."}
 $local=@()
 try{$local=@(Installed)}catch{Toast 'Inventario mod non leggibile. Controlla cartelle e permessi.'}
 $stamp=ReadState "$root\tempo.json" $null
 $ready=[IO.File]::Exists("$release\picatura-Agility.exe")
 $version='2.0.1'
 if([IO.File]::Exists("$root\$runner\apps\larp\Cargo.toml")){
  $version=[regex]::Match([IO.File]::ReadAllText("$root\$runner\apps\larp\Cargo.toml"),'(?m)^version\s*=\s*"([^"]+)"').Groups[1].Value
 }
 $dupes=@($local|Where-Object local|Group-Object name|Where-Object Count -gt 1|ForEach-Object Name)
 Send 'state' @{cfg=$cfg;runner=$runner;version=$version;ready=$ready;saves=$slots;installed=$local;total=[long]$stamp.seconds;modsPath=(ActiveMods);savesPath=$saves;vise=(ViseReady);kerosene=(KReady);catalog=(ReadState "$root\catalog.json" $null);dupes=$dupes;report=(ReadState "$root\controllo.json" $null);diag=(ReadState "$root\checking.json" $null)}
}
function OpenDir($d){
 if(!$d -or ![IO.Directory]::Exists($d)){throw 'Cartella non disponibile. Controlla Impostazioni.'}
 Start-Process explorer.exe -ArgumentList ('"'+$d+'"')
}
function Warn($question){
 return [Windows.Forms.MessageBox]::Show($form,$question,'U picatura','YesNo','Question','Button2') -eq 'Yes'
}
function ToggleScreen {
 if($form.WindowState -eq 'Maximized'){$form.WindowState='Normal'}else{$form.WindowState='Maximized'}
}
function SelectPath($id){
 if($id -eq 'game'){
  $d=[Windows.Forms.OpenFileDialog]::new()
  $d.Filter='Gioco (*.exe)|*.exe';$d.InitialDirectory=$cfg.folder
  if($d.ShowDialog($form) -eq 'OK'){
   $cfg.game=$d.FileName
   if(!$cfg.folder -or !$cfg.game.StartsWith($cfg.folder.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)){$cfg.folder=[IO.Path]::GetDirectoryName($cfg.game)}
  }
 }elseif($id -in 'folder','data','logs','modsDir','import'){
  $d=[Windows.Forms.FolderBrowserDialog]::new()
  $d.Description=if($id -eq 'import'){'Seleziona la cartella saves completa'}elseif($id -eq 'data'){'Cartella dati che contiene le sottocartelle ID del gioco'}else{'Scegli una cartella'}
  if($id -ne 'import'){$d.SelectedPath=$cfg.$id}
  if($d.ShowDialog($form) -eq 'OK'){
   $dir=$d.SelectedPath
   if($id -eq 'import'){
    $dest=SavePath $cfg.game
    if(!$dest){throw 'Seleziona prima il gioco e avvialo almeno una volta.'}
    if((Split-Path $dir -Leaf) -ine 'saves'){throw 'Seleziona la cartella chiamata saves.'}
    $list=@(SaveList $dir)
    if(!$list.Count){throw 'Nessuno slot riconoscibile. Importazione annullata.'}
    $script:pendingImport=@{from=$dir;dest=$dest;keys=($list.key -join '|')}
    Send 'preview' @{from=$dir;dest=$dest;slots=$list}
    return
   }
   if($id -eq 'modsDir' -and !(Warn 'Le DLL e gli ASI in questa cartella saranno eseguiti quando attivi il profilo Standard. Confermi di fidarti di questi file?')){return}
   if($id -eq 'data' -and (Split-Path $dir -Leaf) -eq 'saves'){throw 'Seleziona il percorso dati sopra la cartella ID, oppure usa Importa saves.'}
   $cfg.$id=$dir
   if($id -eq 'folder'){
    $cfg.game=''
    if([IO.File]::Exists("$dir\game_scarlett_master.exe")){$cfg.game="$dir\game_scarlett_master.exe"}
   }
  }
 }else{throw 'Scelta non valida'}
 $d.Dispose()
 WriteState $settings $cfg
 ViewState
}
function Launch($action){
 if($script:proc){throw 'Attendi la fine dell operazione.'}
 if($action -notin 'Play','Warm','Test','Setup','Undo','Audit','Update','Desktop','Checking','Catalog','ModAction'){throw 'Comando non riconosciuto'}
 if($action -in 'Play','Warm'){
  if(![IO.File]::Exists($cfg.game) -or ![IO.Directory]::Exists($cfg.folder)){throw 'Scegli cartella ed EXE del gioco in Impostazioni.'}
  if(![IO.File]::Exists("$release\picatura-Agility.exe")){throw 'Installa il runner dalle Impostazioni.'}
 }
 if($action -eq 'Play' -and $cfg.mods -and $cfg.engine -eq 'base'){
  $list=@(Installed|Where-Object local)
  if($list|Group-Object name|Where-Object Count -gt 1){throw 'Mod duplicata. Rimuovi la copia inattiva prima di giocare.'}
  if(($list|Where-Object enabled).name -contains 'Kerosene.asi'){throw 'Usa il profilo Kerosene dedicato o disattiva Kerosene.asi nella cartella Standard.'}
 }
 if($action -eq 'Setup' -and !(Warn 'Installare o riparare il runner? WinGet potra installare Git, Rust, Visual Studio e Windows SDK accettandone le licenze. Servono Internet e spazio su disco.')){return}
 if($action -eq 'Update' -and !(Warn 'Scaricare, compilare ed eseguire il commit controllato di sangue517/UPicatura-RePs? WinGet potra installare dipendenze accettandone le licenze.')){return}
 if($action -eq 'Undo' -and !(Warn 'Tornare alla versione precedente del runner?')){return}
 if($action -eq 'Desktop' -and !(Warn 'Scaricare e verificare il launcher aggiornato? Dovrai aprire il nuovo EXE dopo aver chiuso questo.')){return}
 WriteState $settings $cfg
 if([IO.File]::Exists($log)){[IO.File]::Copy($log,"$root\precedente.log",$true)}
 [IO.File]::WriteAllText($log,'')
 $p=[Diagnostics.ProcessStartInfo]::new()
 $p.FileName="$PSHOME\powershell.exe"
 $p.Arguments='-NoLogo -NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "'+$root+'\Worker.ps1" -Action '+$action
 $p.WorkingDirectory=$root;$p.UseShellExecute=$false;$p.CreateNoWindow=$true
 $script:proc=[Diagnostics.Process]::Start($p)
 $script:workerTag=Join-Path $root "play-$($script:proc.Id)"
 $script:busy=$action
 $script:closing=$null
 Send 'busy' $action
}
function Route($m){
 switch($m.op){
  'init'{ViewState;if($script:proc){Send 'busy' $busy};return}
  'screen'{ToggleScreen;return}
  'min'{ $form.WindowState='Minimized';return }
  'exit'{$form.Close();return}
  'open'{
   $dir=switch($m.id){
    'game'{$cfg.folder}
    'mods'{ActiveMods}
    'standard'{$cfg.modsDir}
    'data'{$cfg.data}
    'saves'{SavePath $cfg.game}
    'logs'{$cfg.logs}
    'f9'{"$env:LOCALAPPDATA\U-picatura"}
    'diagnostics'{if([IO.Directory]::Exists("$($cfg.folder)\logs\diagnostics")){"$($cfg.folder)\logs\diagnostics"}else{"$($cfg.logs)\diagnostics"}}
    'backup'{$sv=SavePath $cfg.game;if($sv){"$(Split-Path $sv)\.backup"}}
    'archive'{"$root\Backup"}
    'download'{"$root\Aggiornamenti"}
   }
   if($m.id -in 'modlog','log'){
    $path=if($m.id -eq 'modlog'){"$root\mod-sessione.log"}else{$log}
    if([IO.File]::Exists($path)){Start-Process "$env:SystemRoot\system32\notepad.exe" -ArgumentList ('"'+$path+'"')}else{Toast 'Registro non ancora disponibile'}
   }else{OpenDir $dir}
   return
  }
  'repo'{if($repos.ContainsKey($m.id)){Start-Process ('https://github.com/'+$repos[$m.id])};return}
  'stop'{
   if(!$script:proc -or $busy -ne 'Play' -or ![IO.File]::Exists("$workerTag.ready")){return}
   if(!$script:closing){
    if(Warn 'Chiedere al gioco di chiudersi? Salva i progressi prima di continuare.'){
     [IO.File]::WriteAllText("$workerTag.stop",'stop')
     $script:closing=[Diagnostics.Stopwatch]::StartNew()
    }
   }elseif($closing.Elapsed.TotalSeconds -ge 11 -and (Warn 'Forzare la chiusura? I progressi non salvati potrebbero andare persi.')){
    if([IO.File]::Exists("$workerTag.ready")){[IO.File]::WriteAllText("$workerTag.force",'force')}
   }
   return
  }
 }
 if($script:proc){throw 'Operazione in corso. Attendi prima di modificare le impostazioni.'}
 switch($m.op){
  'cleanup'{
   if(![IO.File]::Exists("$release\picatura-Agility.exe")){throw 'Installa prima il nuovo runner.'}
   $paths=@(OldTargets)
   if(!$paths.Count){Toast 'Nessuna build precedente riconosciuta.';return}
   if(!(Warn ("Spostare nel Cestino queste cartelle di compilazione? Chiudi prima i vecchi runner. Verifica che non contengano file personali."+[Environment]::NewLine+($paths -join [Environment]::NewLine)))){return}
   Add-Type -AssemblyName Microsoft.VisualBasic
   foreach($path in $paths){
    if(@(OldTargets) -contains $path){[Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($path,'OnlyErrorDialogs','SendToRecycleBin','ThrowException')}
   }
   Toast 'Pulizia completata.'
  }
  'run'{if($m.id -ne 'ModAction'){Launch $m.id}}
  'pick'{SelectPath $m.id}
  'import'{
   if(!$pendingImport -or $pendingImport.dest -ne (SavePath $cfg.game)){throw 'Ripeti la selezione'}
   $selection=$pendingImport
   $script:pendingImport=$null
   $slots=@(SaveList $selection.from)
   if(!$slots.Count -or ($slots.key -join '|') -ne $selection.keys){throw 'Contenuto cambiato. Ripeti la selezione.'}
   $old=ImportSaves $selection.from $selection.dest
   ViewState
   if($old){Toast "Importazione riuscita. Backup in $old"}else{Toast 'Salvataggi importati'}
  }
  'rename'{RenameSlot $m.id $m.value;ViewState;Toast 'Nome salvato nel launcher'}
  'option'{
   $id=$m.id;$value=$m.value
   switch($id){
    'engine'{
     if($value -notin 'base','vise','kerosene'){return}
     if($value -eq 'vise' -and !(ViseReady)){throw 'Prima installa VISE.'}
     if($value -eq 'kerosene' -and !(KReady)){throw 'Prima installa Kerosene.'}
     $cfg.kerosene=$value -eq 'kerosene'
    }
    'dx'{if($value -notin 'Auto','Agility','Windows'){return}}
    'fgStart'{if($value -notin 'menu','off','2x'){return}}
    'outputSize'{if($value -notin '1440','1080'){return}}
    'profile'{if($value -ne 'qhd60'){return}}
    default{if($id -notin 'mods','motion','contrast','collapsed','video' -or $value -isnot [bool]){return}}
   }
   $cfg.$id=$value
   WriteState $settings $cfg
   ViewState
  }
  'mod'{
   if($m.action -notin 'install','remove','up','toggle'){return}
   if($m.action -eq 'install'){
    if($m.id -notin 'vise','kerosene','modmee'){return}
    if($m.id -eq 'modmee' -and !(ViseReady)){throw 'Attiva VISE prima di Modmee'}
    if($m.id -eq 'vise'){
     if(!$m.token -or $m.token -cne $pendingVise.token -or $m.tag -cne $pendingVise.tag){
      $script:pendingVise=@{tag=$m.tag;token=[guid]::NewGuid().ToString('N')}
      Send 'confirmVise' $pendingVise
      return
     }
     $script:pendingVise=$null
    }elseif(!(Warn "Scaricare e installare $($m.id) da GitHub, anche in prerelease? Il programma verifica il pacchetto, salva un backup e puo eseguire l installatore di terzi nel profilo dedicato.")){return}
   }
   if($m.action -eq 'remove' -and !(Warn "Disinstallare $($m.id)? Verranno salvati i progressi e archiviati i file della mod.")){return}
   WriteState "$root\job.json" @{id=$m.id;op=$m.action;tag=$m.tag}
   Launch 'ModAction'
  }
 }
}
function Poll {
 if(!$script:proc){return}
 if($busy -eq 'Play' -and [IO.File]::Exists("$workerTag.ready")){
  $script:playing=$true
  $wait=if($closing){[int]$closing.Elapsed.TotalSeconds}else{-1}
  Send 'live' @{snapshot=(ReadState "$workerTag.live" $null);stop=$wait}
 }else{
  $lines=@(Get-Content -LiteralPath $log -Tail 4 -Encoding UTF8 -ErrorAction SilentlyContinue)
  Send 'progress' ($lines -join "`n")
 }
 if(!$script:proc.HasExited){return}
 $result=$script:proc.ExitCode
 $task=$busy
 $script:proc.Dispose()
 $script:proc=$null
 $script:busy=''
 $script:playing=$false
 $last=[string](Get-Content -LiteralPath $log -Tail 1 -Encoding UTF8 -ErrorAction SilentlyContinue)
 if($last.Length -gt 1500){$last=$last.Substring(0,1500)}
 Send 'end' @{task=$task;code=$result;text=$last}
 ViewState
 if($task -eq 'Desktop' -and !$result){OpenDir "$root\Aggiornamenti"}
}
try{
 . "$root\modules\Store.ps1"
 . "$root\modules\Catalog.ps1"
 . "$root\SaveFunctions.ps1"
 Paths
 Add-Type -AssemblyName System.Windows.Forms,System.Drawing
 [Windows.Forms.Application]::EnableVisualStyles()
 $env:PATH="$root\wv;$env:PATH"
 foreach($dll in 'Core','WinForms'){[void][Reflection.Assembly]::LoadFrom("$root\wv\Microsoft.Web.WebView2.$dll.dll")}
 $form=[Windows.Forms.Form]::new()
 $form.Text='U picatura 2.0.1'
 $form.MinimumSize=[Drawing.Size]::new(940,600)
 $form.StartPosition='CenterScreen'
 $form.BackColor=[Drawing.Color]::FromArgb(7,12,23)
 $form.Icon=[Drawing.Icon]::new("$root\ui\mark.ico")
 $form.FormBorderStyle='Sizable'
 $form.Size=[Drawing.Size]::new(1170,770)
 $form.WindowState='Maximized'
 $web=[Microsoft.Web.WebView2.WinForms.WebView2]::new()
 $web.CreationProperties=[Microsoft.Web.WebView2.WinForms.CoreWebView2CreationProperties]::new()
 $web.CreationProperties.UserDataFolder="$root\EdgeData"
 $web.Dock='Fill'
 $web.DefaultBackgroundColor=$form.BackColor
 $form.Controls.Add($web)
 $form.Show()
 $init=$web.EnsureCoreWebView2Async($null)
 $timeout=[Diagnostics.Stopwatch]::StartNew()
 while(!$init.IsCompleted -and $timeout.Elapsed.TotalSeconds -lt 25){[Windows.Forms.Application]::DoEvents();Start-Sleep -Milliseconds 20}
 if(!$init.IsCompleted -or $init.IsFaulted -or !$web.CoreWebView2){throw 'Runtime WebView2 non disponibile'}
 $core=$web.CoreWebView2
 $core.SetVirtualHostNameToFolderMapping('upicatura.local',"$root\ui",[Microsoft.Web.WebView2.Core.CoreWebView2HostResourceAccessKind]::DenyCors)
 $core.Settings.AreDevToolsEnabled=$false
 $core.Settings.AreDefaultContextMenusEnabled=$false
 $core.Settings.AreHostObjectsAllowed=$false
 $core.add_ProcessFailed({param($sender,$eventArgs)
  try{
   $kind=[string]$eventArgs.ProcessFailedKind
   [IO.File]::AppendAllText("$root\interfaccia.log",((Get-Date -Format o)+' WebView2 '+$kind+[Environment]::NewLine),$utf)
   if($kind -eq 'RenderProcessExited'){$sender.Reload()}
  }catch{}
 })
 $core.add_NewWindowRequested({param($sender,$eventArgs);$eventArgs.Handled=$true})
 $core.add_NavigationStarting({param($sender,$eventArgs);if($eventArgs.Uri -ne 'https://upicatura.local/index.html'){$eventArgs.Cancel=$true}})
 $core.add_WebMessageReceived({param($sender,$eventArgs)
  if($eventArgs.Source -eq 'https://upicatura.local/index.html' -and $requests.Count -lt 64){$requests.Enqueue($eventArgs.WebMessageAsJson)}
 })
 $form.add_FormClosing({param($sender,$eventArgs);if($script:proc){$eventArgs.Cancel=$true;Toast 'Termina prima il gioco o attendi il processo attivo.'}})
 $clock=[Diagnostics.Stopwatch]::StartNew()
 $timer=[Windows.Forms.Timer]::new()
 $timer.Interval=75
 $timer.add_Tick({
  $timer.Stop()
  try{
   while($requests.Count -gt 0){Route ($requests.Dequeue()|ConvertFrom-Json)}
   if($clock.ElapsedMilliseconds -gt 850){Poll;$clock.Restart()}
  }catch{
   $reason=$_.Exception.Message
   try{[IO.File]::AppendAllText("$root\interfaccia.log",((Get-Date -Format o)+' '+$reason+' '+$_.ScriptStackTrace+[Environment]::NewLine),$utf)}catch{}
   try{Toast $reason}catch{}
  }
  finally{if(!$form.IsDisposed){$timer.Start()}}
 })
 $timer.Start()
 $core.Navigate('https://upicatura.local/index.html')
 [Windows.Forms.Application]::Run($form)
 exit 0
}catch{
 [IO.File]::WriteAllText("$root\startup.log",($_|Out-String))
 if($form){$form.Dispose()}
 & "$root\Start.ps1"
}
