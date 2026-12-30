$ErrorActionPreference='Stop'
$root=$PSScriptRoot
try{
 . "$root\SaveFunctions.ps1"
 Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase,System.Windows.Forms
 $w=[Windows.Markup.XamlReader]::Parse([IO.File]::ReadAllText("$root\Window.xaml"))
 $ui=@{}
 foreach($k in 'StopGame','QuickCheck','HeroInfo','Profile','ProfileInfo','Warm','Bench','HomeTab','PerfTab','ModsTab','NewsTab','HomePanel','PerfPanel','ModsPanel','NewsPanel','InstallK','UseK','ModLog','Report','Results','ResultsScroll','ReportTitle','Question','Dismiss','Accept','Hero','Screen','Minimize','Quit','Version','Audit','HealthLabel','Desktop','Mark','Saves','Import','Mods','EnabledMods','Check','Update','Undo','Folder','Game','FolderBtn','GameBtn','Dx','Controls','Actions','Play','Test','Setup','OpenLog','Data','Status','Tail','Bar'){$ui[$k]=$w.FindName($k)}
 $img=[Windows.Media.Imaging.BitmapImage]::new()
 $img.BeginInit()
 $img.CacheOption='OnLoad'
 $img.UriSource=[Uri]::new("$root\mark.png")
 $img.EndInit()
 $ui.Mark.Source=$img
 $w.Icon=$img
 $art=[Windows.Media.Imaging.BitmapImage]::new()
 $art.BeginInit()
 $art.CacheOption='OnLoad'
 $art.DecodePixelWidth=640
 $art.UriSource=[Uri]::new("$root\Hero.png")
 $art.EndInit()
 $ui.Hero.Source=$art
 function ScreenMode {
  if($w.WindowState -eq 'Maximized'){$w.WindowState='Normal'}else{$w.WindowState='Maximized'}
 }
 $ui.Screen.Add_Click({ScreenMode})
 $ui.Minimize.Add_Click({$w.WindowState='Minimized'})
 $ui.Quit.Add_Click({$w.Close()})
 $w.Add_PreviewKeyDown({param($sender,$eventArgs)
  if($eventArgs.Key -eq 'Escape' -and $ui.Report.Visibility -eq 'Visible'){$eventArgs.Handled=$true;HideReport;return}
  if(!$eventArgs.IsRepeat -and ($eventArgs.Key -eq 'F11')){$eventArgs.Handled=$true;ScreenMode}
 })
 $reportFile=Join-Path $root 'controllo.json'
 $script:intent='Audit'
 function RefreshVersion {
  try{
   $name='runner-120-r1'
   if([IO.File]::Exists("$root\runners120.json")){$name=([IO.File]::ReadAllText("$root\runners120.json")|ConvertFrom-Json).current}
   $ui.Undo.IsEnabled=[IO.File]::Exists("$root\runners120.json")
   $ui.Version.Text='RUNNER    /    DA INSTALLARE'
   if([IO.File]::Exists("$root\$name\target\release\picatura-Agility.exe")){
    $cargo=[IO.File]::ReadAllText("$root\$name\apps\larp\Cargo.toml")
    $ver=[regex]::Match($cargo,'(?m)^version\s*=\s*"([^"]+)"').Groups[1].Value
    $srcLabel=if($name -eq 'runner-120-r1'){'LOCALE'}else{'GITHUB    /    '+$name.Substring(7,8)}
    $ui.Version.Text="RUNNER    $ver    /    $srcLabel"
   }
  }catch{$ui.Version.Text='RUNNER    /    DA VERIFICARE'}
 }
 function Confirm([string]$msg,[string]$title){
  return ([Windows.MessageBox]::Show($w,$msg,$title,'YesNo','Question','No') -eq 'Yes')
 }
 function HideReport {
  $ui.Report.Visibility='Collapsed'
  $ui.Controls.IsEnabled=$true
  $script:decision=''
 }
 $ui.Dismiss.Add_Click({HideReport})
 $ui.Accept.Add_Click({
  $decisionNow=$script:decision
  HideReport
  if($decisionNow -in 'Setup','Update','Desktop'){Launch $decisionNow $true}
 })
 function ShowReport([string]$why){
  try{
   if(![IO.File]::Exists($reportFile)){Launch 'Audit';return}
   $r=[IO.File]::ReadAllText($reportFile)|ConvertFrom-Json
   $ui.HealthLabel.Text=$r.summary
   $ui.Tail.Text=$r.lines -join "`n"
   $ui.Tail.ScrollToHome()
   $ui.ReportTitle.Text=$r.summary
   $ui.Results.Children.Clear()
   foreach($row in $r.lines){
    $label=[Windows.Controls.TextBlock]::new()
    $label.Text=$row
    $label.FontFamily='Consolas'
    $label.TextWrapping='Wrap'
    $label.Margin='0,4'
    $label.Foreground=switch(($row -split '\s+')[0]){
     'OK' {'#78E3CC'}
     'NUOVO' {'#7DC9FF'}
     'MANCA' {'#FFCB77'}
     'RIPARA' {'#FFB885'}
     default {'#BACEE7'}
    }
    [void]$ui.Results.Children.Add($label)
   }
   $script:decision=''
   $q=''
   $terms="WinGet puo' installare Git, Rust, Visual Studio e Windows SDK accettandone le licenze. Servono Internet e diversi GB liberi."
   if($why -eq 'Update' -and $r.commit -eq '3e6897c01731f317fd1b4500128cc38a664eb86f6c307a299297192434389920' -and $ui.Version.Text -notmatch 'GITHUB'){
    $q='Il runner incluso e piu recente del ramo main. Installa la versione inclusa.'
   }elseif($why -eq 'History'){
    $stamp=(Get-Item -LiteralPath $reportFile).LastWriteTime.ToString('dd/MM/yyyy HH:mm')
    $q="Risultati del $stamp. Ripeti il controllo per aggiornarli."
   }elseif($why -eq 'Desktop'){
    if($r.desktop){$script:decision='Desktop'}else{$q=$r.lines[-1]}
   }elseif($why -eq 'Update' -and !$r.commit){
    $q='GitHub non verificabile. Verifica la connessione e la presenza di Git.'
   }elseif($r.update -or ($why -eq 'Update' -and $ui.Version.Text -notmatch 'GITHUB')){
    $q="Vuoi compilare ed eseguire il runner da GitHub? Il cambio avviene dopo il test DirectX.`ncasperfiveoneseven-debug/demotest-launcer-brow   /   $($r.commit.Substring(0,12))`n$terms"
    $script:decision='Update'
   }elseif($r.repair){
    $q="Vuoi installare o riparare i componenti mancanti e compilare il runner?`n$terms"
    $script:decision='Setup'
   }elseif($r.desktop){$script:decision='Desktop'}
   if($script:decision -eq 'Desktop'){$q="Scaricare e verificare il launcher $($r.desktop.version)? Dopo il download chiudi questa versione e apri il nuovo EXE."}
   $ui.Question.Text=$q
   $ui.Dismiss.Content=if($script:decision){'Non ora'}else{'Chiudi'}
   $ui.Accept.Visibility=if($script:decision){'Visible'}else{'Collapsed'}
   $ui.Accept.Content=@{Setup='Installa e ripara';Update='Aggiorna runner';Desktop='Scarica launcher'}[$script:decision]
   $ui.Controls.IsEnabled=$false
   $ui.Report.Visibility='Visible'
   $ui.ResultsScroll.ScrollToTop()
   $fade=[Windows.Media.Animation.DoubleAnimation]::new(0.0,1.0,[Windows.Duration]::new([timespan]::FromMilliseconds(205)))
   $ui.Report.BeginAnimation([Windows.UIElement]::OpacityProperty,$fade)
   [void]$ui.Dismiss.Focus()
  }catch{HideReport;$ui.Status.Text=$_.Exception.Message}
 }
 $file="$root\settings.json"
 . "$root\modules\Store.ps1"
 $utf=[Text.UTF8Encoding]::new($false)
 Paths
 $profiles=@('smooth4070','steady40','start50','manual50','adaptive60')
 $modes=@('Auto','Agility','Windows')
 if(Test-Path -LiteralPath $file){
  try{
   $s=Get-Content -LiteralPath $file -Encoding UTF8 -Raw|ConvertFrom-Json
   $ui.Folder.Text=$s.folder
   $ui.Game.Text=$s.game
   $ui.EnabledMods.IsChecked=($s.mods -eq $true)
   $ui.UseK.IsChecked=($s.kerosene -eq $true)
   $ui.Profile.SelectedIndex=[Math]::Max(0,[array]::IndexOf($profiles,$s.profile))
   $ui.Dx.SelectedIndex=[Math]::Max(0,[array]::IndexOf($modes,$s.dx))
  }catch{$ui.Status.Text='Seleziona di nuovo i percorsi.'}
 }
 function Save {
  $values=@{profile=$profiles[$ui.Profile.SelectedIndex];kerosene=[bool]$ui.UseK.IsChecked;mods=[bool]$ui.EnabledMods.IsChecked;folder=$ui.Folder.Text;game=$ui.Game.Text;dx=$modes[$ui.Dx.SelectedIndex]}
  foreach($k in $values.Keys){$cfg.$k=$values[$k]}
  if($cfg.kerosene){$cfg.engine='kerosene'}elseif($cfg.engine -eq 'kerosene'){$cfg.engine='base'}
  WriteState $file $cfg
 }
 $ui.FolderBtn.Add_Click({
  $d=[Windows.Forms.FolderBrowserDialog]::new()
  $d.Description='Scegli la cartella principale del gioco'
  $d.ShowNewFolderButton=$false
  if($ui.Folder.Text){$d.SelectedPath=$ui.Folder.Text}
  if($d.ShowDialog() -eq 'OK'){
   $ui.Folder.Text=$d.SelectedPath
   $ui.Game.Text=''
   $candidate=Join-Path $d.SelectedPath 'game_scarlett_master.exe'
   if([IO.File]::Exists($candidate)){$ui.Game.Text=$candidate}
   Save
  }
  $d.Dispose()
 })
 $ui.GameBtn.Add_Click({
  $d=[Microsoft.Win32.OpenFileDialog]::new()
  $d.Title='Seleziona il file EXE del gioco'
  $d.Filter='Gioco (*.exe)|*.exe'
  if($ui.Folder.Text){$d.InitialDirectory=$ui.Folder.Text}
  if($d.ShowDialog($w)){
   $ui.Game.Text=$d.FileName
   if(!$ui.Folder.Text){$ui.Folder.Text=[IO.Path]::GetDirectoryName($d.FileName)}
   Save
  }
 })
 $ui.Dx.Add_SelectionChanged({Save})
 $ui.OpenLog.Add_Click({if([IO.File]::Exists($log)){Start-Process notepad.exe -ArgumentList ('"'+$log+'"')}else{$ui.Tail.Text='Nessuna sessione registrata.'}})
 $ui.Data.Add_Click({Start-Process explorer.exe -ArgumentList ('"'+$root+'"')})
 $modsDir=$cfg.modsDir
 [void][IO.Directory]::CreateDirectory($modsDir)
 function OpenFolder($dir){
  [void][IO.Directory]::CreateDirectory($dir)
  Start-Process explorer.exe -ArgumentList ('"'+$dir+'"')
 }
 $ui.Saves.Add_Click({
  try{
   $dir=SavePath $ui.Game.Text
   if(!$dir){$ui.Tail.Text='ID non trovato. Avvia il gioco una volta o apri la cartella del titolo in Dati.';$dir=$cfg.data}
   OpenFolder $dir
  }catch{$ui.Tail.Text=$_.Exception.Message}
 })
 $kDir="$root\Profili\Kerosene\mods"
 $ui.Mods.Add_Click({if($ui.UseK.IsChecked){OpenFolder $kDir}else{OpenFolder $modsDir}})
 $ui.ModLog.Add_Click({
  if([IO.File]::Exists("$root\mod-sessione.log")){Start-Process notepad.exe -ArgumentList ('"'+$root+'\mod-sessione.log"')}else{$ui.Status.Text='Avvia il gioco per creare il log delle mod.'}
  if($ui.UseK.IsChecked -and [IO.Directory]::Exists($kDir)){OpenFolder $kDir}
 })
 $ui.UseK.Add_Click({
  if($ui.UseK.IsChecked){
   if(![IO.File]::Exists("$kDir\Kerosene.asi")){$ui.UseK.IsChecked=$false;$ui.Status.Text='Premi prima Installa Kerosene.'}
   else{$ui.EnabledMods.IsChecked=$true;$ui.Status.Text='Profilo Kerosene selezionato. F4 nella storia.'}
  }else{$ui.Status.Text='Cartella Mods standard selezionata.'}
  Save
 })
 $ui.InstallK.Add_Click({
  $msg="Chiudi tutti i giochi. Scaricare la versione LARP di ACDevkit/Kerosene da GitHub (anche prerelease), verificare SHA-256 ed eseguire il suo installatore in Profili/Kerosene? Il programma aggiorna anche il proprio elenco in AppData. Il profilo separato verra attivato. Solo per la storia offline."
  if(Confirm $msg 'Installa o aggiorna Kerosene'){Launch 'Kerosene'}
 })
 $ui.EnabledMods.Add_Click({
  Save
  $ui.Status.Text=if($ui.EnabledMods.IsChecked){'Mod attive al prossimo avvio. Usa solo DLL e ASI affidabili.'}else{'Mod disattivate al prossimo avvio.'}
 })
 $ui.Import.Add_Click({
  try{
   $to=SavePath $ui.Game.Text
   if(!$to){throw 'Seleziona il gioco e avvialo una volta prima di importare.'}
   $dialog=[Windows.Forms.FolderBrowserDialog]::new()
   $dialog.Description='Seleziona la cartella saves completa del vecchio runner'
   $dialog.ShowNewFolderButton=$false
   if($dialog.ShowDialog() -ne 'OK'){return}
   $from=$dialog.SelectedPath
   $dialog.Dispose()
   $q="Chiudi tutti i giochi prima di procedere.`n`nCopia da $from`nIn $to`n`nI salvataggi locali saranno spostati in Backup e sostituiti dalla copia. Continuare?"
   if([Windows.MessageBox]::Show($w,$q,'Importa salvataggi','YesNo','Question') -ne 'Yes'){return}
   $old=ImportSaves $from $to
   $ui.Tail.Text="Salvataggi importati in $to"
   if($old){$ui.Tail.Text+="`nCopia precedente in $old"}
  }catch{$ui.Tail.Text=$_.Exception.Message}
 })
 $profiles=@('smooth4070','steady40','start50','manual50','adaptive60')
 function ProfileText {
  $ui.ProfileInfo.Text=@(
   'DLSS Performance a 1080p, distanza 70%, folla 65% e traffico 75%. Compilazione in background ridotta durante il gioco.',
   'Stessi dettagli del profilo Fluido con limite a 40 FPS. Provalo con VRR oppure a 120 Hz se il prologo resta sotto i 60 FPS.',
   'DLSS Balanced a 1080p, distanza 80%, folla 75% e traffico 85%. Utile per confrontare la stessa scena con il profilo Fluido.',
   'Impostazioni del gioco e del menu F10. Frame Generation rimane disattivata.',
   'Profilo sperimentale 60 FPS con densita adattiva e Reflex senza Boost.'
  )[$ui.Profile.SelectedIndex]
  $ui.HeroInfo.Text='Series S    /    '+@('Fluido  60','Stabile  40','Bilanciato  60','Manuale','Margine 60')[$ui.Profile.SelectedIndex]+'    /    FG off'
 }
 function Page([string]$name){
  foreach($page in 'Home','Perf','Mods','News'){
   $current=$page -eq $name
   $panel=$ui[$page+'Panel']
   $panel.Visibility=if($current){'Visible'}else{'Collapsed'}
   $ui[$page+'Tab'].Background=if($current){'#1463BC'}else{'#132641'}
   if($current){
    $d=[Windows.Duration]::new([timespan]::FromMilliseconds(170))
    $panel.BeginAnimation([Windows.UIElement]::OpacityProperty,[Windows.Media.Animation.DoubleAnimation]::new(0.25,1.0,$d))
    $move=[Windows.Media.TranslateTransform]::new()
    $panel.RenderTransform=$move
    $move.BeginAnimation([Windows.Media.TranslateTransform]::YProperty,[Windows.Media.Animation.DoubleAnimation]::new(-8.0,0.0,$d))
   }
  }
 }
 $ui.HomeTab.Add_Click({Page 'Home'})
 $ui.PerfTab.Add_Click({Page 'Perf'})
 $ui.ModsTab.Add_Click({Page 'Mods'})
 $ui.NewsTab.Add_Click({Page 'News'})
 $ui.QuickCheck.Add_Click({Page 'News';$script:intent='Audit';Launch 'Audit'})
 $ui.Profile.Add_SelectionChanged({ProfileText;Save})
 $ui.Warm.Add_Click({
  if(Confirm 'Preparare la cache con quattro processi di lavoro? La scansione puo richiedere diversi minuti e spazio su disco. Non avviare il gioco nel frattempo.' 'Prepara shader'){Launch 'Warm'}
 })
 $ui.Bench.Add_Click({OpenFolder (Join-Path $env:LOCALAPPDATA 'U-picatura')})
 $script:asked=$null
 $ui.StopGame.Add_Click({
  if(!$script:proc -or $script:proc.HasExited -or $script:actionName -ne 'Play'){return}
  $tag=Join-Path $root "play-$($script:proc.Id)"
  if(![IO.File]::Exists($tag+'.ready')){return}
  if(!$script:asked){
   [IO.File]::WriteAllText($tag+'.stop','stop')
   $script:asked=[Diagnostics.Stopwatch]::StartNew()
   $ui.Status.Text='Chiusura richiesta. Attendo il gioco...'
   $ui.StopGame.IsEnabled=$false
   $ui.StopGame.Content='Chiusura...'
  }elseif($script:asked.Elapsed.TotalSeconds -ge 11){
   if(Confirm 'Il gioco non si e ancora chiuso. Forzare la chiusura puo perdere i progressi non salvati o interrompere un salvataggio. Continuare?' 'Forza chiusura'){
    if([IO.File]::Exists($tag+'.ready')){[IO.File]::WriteAllText($tag+'.force','force')}
   }
  }
 })
 ProfileText
 Page 'Home'
 $script:proc=$null
 $timer=[Windows.Threading.DispatcherTimer]::new()
 $timer.Interval=[TimeSpan]::FromMilliseconds(800)
 function Busy([bool]$b){
  $script:asked=$null
  $playing=$b -and $script:actionName -eq 'Play'
  $ui.StopGame.Visibility=if($playing){'Visible'}else{'Collapsed'}
  $ui.Play.Visibility=if($playing){'Collapsed'}else{'Visible'}
  $ui.StopGame.Content='Ferma gioco'
  $ui.StopGame.IsEnabled=$false
  foreach($button in 'Profile','QuickCheck','Warm','InstallK','UseK','Setup','Test','Play','Audit','Desktop','Update','Undo','Check','EnabledMods','Import','GameBtn','FolderBtn','Dx'){$ui[$button].IsEnabled=!$b}
  if(!$b){RefreshVersion}
  $ui.Bar.IsIndeterminate=$b
 }
 $timer.Add_Tick({
  if($script:actionName -eq 'Play' -and !$script:proc.HasExited){
   $tag=Join-Path $root "play-$($script:proc.Id)"
   if([IO.File]::Exists($tag+'.ready')){
    if(!$script:asked){
     $ui.StopGame.IsEnabled=$true
     $ui.Status.Text='Gioco in esecuzione'
    }elseif($script:asked.Elapsed.TotalSeconds -ge 11){
     $ui.StopGame.Content='Forza chiusura'
     $ui.StopGame.IsEnabled=$true
    }
    return
   }
  }
  try{
   $last=Get-Content -LiteralPath $log -Tail 6 -Encoding UTF8
   $ui.Tail.Text=($last -join [Environment]::NewLine)
   $ui.Tail.ScrollToEnd()
  }catch{}
  if($script:proc.HasExited){
   $timer.Stop()
   Busy $false
   $result=$script:proc.ExitCode
   $ui.Status.Text=switch($result){
    0 {if($script:actionName -eq 'Warm'){'Cache shader preparata'}elseif($script:actionName -eq 'Kerosene'){'Kerosene installato. Avvia la storia e premi F4.'}elseif($script:actionName -eq 'Audit'){'Controllo completato'}elseif($script:actionName -eq 'Desktop'){'Download verificato. Chiudi il launcher e apri il nuovo EXE.'}elseif($script:actionName -in 'Check','Undo','Update'){'Operazione completata. Vedi registro.'}elseif($script:actionName -eq 'Play'){'Sessione conclusa'}else{'Test DirectX superato. Vedi registro.'}}
    4 {'Sessione terminata forzatamente'}
    2 {'Pronto con avvisi. Apri il registro.'}
    default {'Operazione non riuscita. Apri il registro.'}
   }
   $script:proc.Dispose()
   $script:proc=$null
   if($result -eq 0 -and $script:actionName -eq 'Kerosene'){$ui.UseK.IsChecked=$true;$ui.EnabledMods.IsChecked=$true;Save}
   elseif($result -eq 0 -and $script:actionName -eq 'Audit'){ShowReport $script:intent}
   elseif($result -eq 0 -and $script:actionName -eq 'Desktop'){OpenFolder "$root\Aggiornamenti"}
   elseif($script:actionName -in 'Setup','Update','Undo'){$ui.HealthLabel.Text='Ripeti il controllo per verificare lo stato attuale.'}
  }
 })
 function Launch([string]$a,[bool]$approved=$false){
  try{
   if($a -eq 'Setup' -and !$approved){
    $msg="Compilazione locale del runner e verifica dei runtime. Se mancano strumenti, WinGet potra' installare Git, Rust, Visual Studio Build Tools e Windows SDK accettando le relative licenze. Servono Internet e diversi GB liberi. Continuare?"
    if([Windows.MessageBox]::Show($w,$msg,'Preparazione','YesNo','Question') -ne 'Yes'){return}
   }
   Save
   if([IO.File]::Exists($log)){[IO.File]::Copy($log,"$root\precedente.log",$true)}
   [IO.File]::WriteAllText($log,'')
   $script:actionName=$a
   $ui.Status.Text=@{Warm='Preparazione shader Series S...';Kerosene='Verifica e installazione Kerosene...';Audit='Controllo dipendenze, runner e release...';Desktop='Download del launcher...';Check='Controllo GitHub...';Update='Aggiornamento in corso...';Undo='Ripristino...';Setup='Preparazione del runner in corso...';Play='Test DirectX e sessione di gioco';Test='Controllo DirectX in corso...'}[$a]
   Busy $true
   $p=[Diagnostics.ProcessStartInfo]::new()
   $p.FileName="$PSHOME\powershell.exe"
   $p.Arguments='-NoLogo -NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "'+$root+'\Worker.ps1" -Action '+$a
   $p.WorkingDirectory=$root
   $p.UseShellExecute=$false
   $p.CreateNoWindow=$true
   $script:proc=[Diagnostics.Process]::Start($p)
   $timer.Start()
  }catch{Busy $false;$ui.Status.Text='Avvio non riuscito';$ui.Tail.Text=$_.Exception.Message}
 }
 $ui.Check.Add_Click({$script:intent='Audit';ShowReport 'History'})
 $ui.Audit.Add_Click({$script:intent='Audit';Launch 'Audit'})
 $ui.Desktop.Add_Click({$script:intent='Desktop';Launch 'Audit'})
 $ui.Update.Add_Click({$script:intent='Update';Launch 'Audit'})
 $ui.Undo.Add_Click({if(Confirm 'Riattivare il runner precedente? I salvataggi restano invariati.' 'Ripristina runner'){Launch 'Undo'}})
 $ui.Setup.Add_Click({Launch 'Setup'})
 $ui.Test.Add_Click({Launch 'Test'})
 $ui.Play.Add_Click({Launch 'Play'})
 $w.Add_Closing({param($sender,$eventArgs)
  if($script:proc -and !$script:proc.HasExited){$eventArgs.Cancel=$true;$ui.Status.Text='Attendi la fine o chiudi il gioco.'}
 })
 if(Test-Path -LiteralPath "$root\runner-120-r1\target\release\picatura-Agility.exe"){$ui.Status.Text='Runner installato';$ui.Tail.Text='Puoi verificare DirectX o avviare il gioco.'}
 RefreshVersion
 [void]$w.ShowDialog()
 exit 0
}catch{
 [IO.File]::WriteAllText("$root\startup.log",($_|Out-String))
 [Windows.MessageBox]::Show($_.Exception.Message,'U picatura')
 exit 1
}
