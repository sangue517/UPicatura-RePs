$desktopVersion='2.0.0'
$slug='sangue517/UPicatura-RePs'
$reportFile=Join-Path $root 'controllo.json'
function RunnerUpdateAvailable([string]$sha){
 if($sha -cnotmatch '^[a-f0-9]{40}([a-f0-9]{24})?$'){throw 'Commit remoto non valido'}
 if($active -eq 'runner-200-r1'){
  $toml=Invoke-RestMethod -Uri "https://raw.githubusercontent.com/$slug/$sha/apps/larp/Cargo.toml" -Headers @{'User-Agent'='UPicaturaDesktop'} -TimeoutSec 15
  if($toml -notmatch '(?m)^version\s*=\s*"([0-9]+\.[0-9]+\.[0-9]+)"'){throw 'Versione runner remota assente'}
  return ([version]$Matches[1] -gt [version]'2.0.0')
 }
 if($active -ne 'runner-200-r1'){
  $base=& git.exe -C $src rev-parse HEAD
  if($LASTEXITCODE -ne 0 -or $base -cnotmatch '^[a-f0-9]{40}([a-f0-9]{24})?$'){throw 'Commit locale non disponibile'}
 }
 if($base -ceq $sha){return $false}
 [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
 $url="https://api.github.com/repos/$slug/compare/$base...$sha"
 $diff=Invoke-RestMethod -Uri $url -Headers @{'User-Agent'='UPicaturaDesktop';'Accept'='application/vnd.github+json'} -TimeoutSec 15
 if($diff.status -eq 'identical'){return $false}
 if($diff.status -ne 'ahead'){throw 'Il ramo remoto non avanza rispetto al runner attivo. Mantengo la copia locale.'}
 if($null -eq $diff.files -or $diff.files.Count -ge 300){throw 'Confronto incompleto. Verifica main su GitHub.'}
 foreach($entry in $diff.files){
  foreach($name in $entry.filename,$entry.previous_filename){
   if($name -and $name -notmatch '^(desktop/|docs/|\.github/|README\.md$|CREDITI\.txt$)'){return $true}
  }
 }
 return $false
}
function LauncherRelease {
 [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
 $releases=Versions 'launcher' $true
 if($script:offline){throw 'Release launcher non verificate in rete'}
 $best=$null
 foreach($r in $releases){
  if($r.draft -or $r.prerelease -or $r.tag_name -cnotmatch '^launcher-v([0-9]{1,5}\.[0-9]{1,5}\.[0-9]{1,5})$'){continue}
  $v=$Matches[1]
  if([version]$v -le [version]$desktopVersion -or ($best -and [version]$best.version -ge [version]$v)){continue}
  $name="UPicatura-$v.exe"
  $expected="https://github.com/$slug/releases/download/launcher-v$v/$name"
  $asset=$r.assets | Where-Object { $_.name -ceq $name -and $_.browser_download_url -ceq $expected } | Select-Object -First 1
  if(!$asset){continue}
  if($asset.digest -notmatch '^sha256:([a-f0-9]{64})$'){throw 'Release priva di SHA-256 verificabile.'}
  $best=@{version=$v;url=$expected;digest=$Matches[1];name=$name}
 }
 return $best
}
function DownloadDesktop {
 $prev=([IO.File]::ReadAllText($reportFile)|ConvertFrom-Json).desktop
 $release=LauncherRelease
 if(!$release -or !$prev -or $release.digest -ne $prev.digest -or $release.version -ne $prev.version){throw 'Release cambiata. Ripeti il controllo.'}
 $place=Join-Path $root 'Aggiornamenti'
 [void][IO.Directory]::CreateDirectory($place)
 $dest=Join-Path $place $release.name
 $part=Join-Path $place ([guid]::NewGuid().ToString()+'.part')
 try{
  Note "Scarico $($release.name)..."
  Invoke-WebRequest -UseBasicParsing -Uri $release.url -OutFile $part -TimeoutSec 300
  if((Get-FileHash -LiteralPath $part -Algorithm SHA256).Hash -ne $release.digest){throw 'Pacchetto scartato. SHA-256 non corrispondente.'}
  if([IO.File]::Exists($dest)){
   if((Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -ne $release.digest){throw 'Esiste un altro file con lo stesso nome. Controlla Aggiornamenti.'}
  }else{[IO.File]::Move($part,$dest)}
  Note "Verifica completata. Chiudi il launcher e apri $dest"
 }finally{if([IO.File]::Exists($part)){[IO.File]::Delete($part)}}
}
function Audit {
 $rows=[Collections.Generic.List[string]]::new()
 $fix=$false
 $next=$false
 $partial=$false
 $desktop=$null
 $sha=''
 $vswhere="${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
 $vs=$null
 if([IO.File]::Exists($vswhere)){$vs=& $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath}
 $dx=Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\dxc.exe" -ErrorAction SilentlyContinue|Select-Object -First 1
 $rust=Get-Command rustup.exe -ErrorAction SilentlyContinue
 $chain=$false
 if($rust){$chain=[bool](& rustup.exe toolchain list | Where-Object {$_ -match '^1\.98\.1-x86_64-pc-windows-msvc( |$)'})}
 $git=Get-Command git.exe -ErrorAction SilentlyContinue
 $ready=[IO.File]::Exists("$bin\picatura-Agility.exe")
 $shaders=$false
 foreach($dir in "$bin\shader-replace","$src\target\shader-replace"){
  if([IO.Directory]::Exists($dir) -and (Get-ChildItem -LiteralPath $dir -Filter '*.dxil' -File|Select-Object -First 1)){$shaders=$true}
 }
 $items=[ordered]@{'Git'=[bool]$git;'Visual Studio C++ x64'=[bool]$vs;'Windows SDK / DXC'=[bool]($dx -or (Get-Command dxc.exe -ErrorAction SilentlyContinue));'Rust 1.98.1 e Cargo'=($chain -and (Get-Command cargo.exe -ErrorAction SilentlyContinue));'Runner x64'=$ready;'Shader compilati'=$shaders}
 foreach($key in $items.Keys){
  if($items[$key]){$rows.Add("OK      $key")}
  else{$rows.Add("MANCA   $key");$fix=$true}
 }
 $manifest="$src\scripts\get-runtimes.ps1"
 foreach($part in 'D3D12','DLSS','Streamline','SDL3'){
  Note "Controllo $part..."
  if(![IO.File]::Exists($manifest)){$rows.Add("MANCA   $part - prepara i sorgenti");$fix=$true;continue}
  try{
   $test=& $manifest -Destination $bin -Components $part -WhatIf *>&1 | Out-String
   if($test -match 'is already verified'){$rows.Add("OK      $part - file verificati")}
   else{$rows.Add("RIPARA  $part - file mancanti o diversi");$fix=$true}
  }catch{$partial=$true;$rows.Add("N/D     $part - verifica non riuscita");Note $_.Exception.Message}
 }
 if(!(Get-Command winget.exe -ErrorAction SilentlyContinue)){$rows.Add('INFO    WinGet assente. Serve per installare strumenti mancanti.')}
 Note 'Verifica del ramo main...'
 try{
  if(!$git){throw 'Git assente'}
  $sha=CheckRemote
  if(RunnerUpdateAvailable $sha){
   [IO.File]::WriteAllText($pending,$sha)
   $next=$true
   $rows.Add("NUOVO   Runner su main - $($sha.Substring(0,10))")
  }elseif($ready){$rows.Add('OK      Runner allineato a GitHub')}
  else{$rows.Add('INFO    Installa il runner incluso da Impostazioni')}
 }catch{$partial=$true;$rows.Add('N/D     GitHub main non verificabile');Note $_.Exception.Message}
 Note 'Controllo delle release del launcher...'
 try{
  $desktop=LauncherRelease
  if($desktop){$rows.Add("NUOVO   Launcher $($desktop.version)")}
  else{$rows.Add("OK      Launcher $desktopVersion - nessuna nuova release")}
 }catch{$partial=$true;$rows.Add('N/D     Release del launcher non verificabili');Note $_.Exception.Message}
 $summary=if($fix){'Installazione o riparazione necessaria'}elseif($next -or $desktop){'Aggiornamenti disponibili'}elseif($partial){'Controllo parziale'}else{'Tutti i controlli superati'}
 foreach($line in $rows){Note $line}
 Note $summary
 $result=@{lines=$rows.ToArray();repair=$fix;update=$next;desktop=$desktop;summary=$summary;commit=$sha;partial=$partial}
 [IO.File]::WriteAllText($reportFile,($result|ConvertTo-Json -Depth 5),$utf)
}
