$repos=@{vise='letilav0/VISE';kerosene='ACDevkit/Kerosene';modmee='Modmee/modmee-character-editor';launcher='sangue517/UPicatura-RePs'}
function ViseReady {return ([IO.File]::Exists("$vp\vise_core.dll") -and [IO.File]::Exists("$vp\xinput1_4.dll"))}
function KReady {return ([IO.File]::Exists("$kp\mods\Kerosene.asi") -and [IO.File]::Exists("$kp\mods\ViceHook.dll") -and [IO.File]::Exists("$kp\xinput1_4.dll"))}
function Versions($id,[bool]$fresh=$false){
 if(!$repos.ContainsKey($id)){throw 'Repository non abilitata'}
 $cache=if($id -eq 'launcher'){"$root\release-upicatura-reps.json"}else{"$root\release-$id.json"}
 $stored=ReadState $cache $null
 if(!$fresh -and $stored -and (Get-Date).ToUniversalTime().Ticks-[long]$stored.ticks -lt 6000000000){return $stored.items}
 $uri='https://api.github.com/repos/'+$repos[$id]+'/releases?per_page=50'
 [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
 for($tryNo=0;$tryNo -lt 2;$tryNo++){
  try{
   $items=Invoke-RestMethod -Uri $uri -Headers @{'User-Agent'='UPicaturaDesktop';'Accept'='application/vnd.github+json'} -TimeoutSec 15
   $clean=@(foreach($item in $items){
    if(!$item.draft -and $item.tag_name -match '^[a-z0-9._-]+$'){
     @{tag_name=$item.tag_name;draft=$false;prerelease=$item.prerelease;assets=@($item.assets|Select-Object name,browser_download_url,digest)}
    }
   })
   WriteState $cache @{ticks=[datetime]::UtcNow.Ticks;items=$clean}
   return $clean
  }catch{
   $why=$_.Exception.Message
   if($why -match '403|429|rate limit'){$why='Limite richieste GitHub. Riprova piu tardi.';break}
   if(!$tryNo){Start-Sleep -Milliseconds 650}
  }
 }
 $script:offline=$true
 Note "GitHub $id - $why"
 if($stored){Note "Uso la cache locale per $id";return $stored.items}
 throw "Release $id non disponibili. $why"
}
function GetPackage($id,$tag){
 foreach($ver in (Versions $id)){
  if($tag -and $ver.tag_name -cne $tag){continue}
  if($id -eq 'kerosene'){try{$k=FindKPackage @($ver);return $k}catch{continue}}
  $pattern=if($id -eq 'vise'){'^VISE-Runner-Bundle-[a-zA-Z0-9._-]+-windows-x64\.zip$'}else{'^[a-zA-Z0-9._-]+\.zip$'}
  $asset=$ver.assets|Where-Object name -Match $pattern|Select-Object -First 1
  if(!$asset){continue}
  $url='https://github.com/'+$repos[$id]+'/releases/download/'+$ver.tag_name+'/'+$asset.name
  if($asset.browser_download_url -ne $url){throw 'URL release non riconosciuto'}
  return @{tag=$ver.tag_name;zip=$asset}
 }
 throw "Nessun pacchetto compatibile per $id"
}
function CatalogCheck {
 $script:offline=$false
 $result=@{}
 foreach($id in 'vise','kerosene','modmee'){
  try{
   Note "Verifica release $id"
   $all=@(Versions $id $true)
   $pkg=GetPackage $id ''
   $result[$id]=@{latest=$pkg.tag;tags=@($all|ForEach-Object {$_.tag_name}|Select-Object -First 10)}
  }catch{$result[$id]=@{error=$_.Exception.Message};$script:offline=$true}
 }
 WriteState "$root\catalog.json" @{date=(Get-Date -Format 'dd/MM HH:mm');offline=$script:offline;items=$result}
 Note 'Controllo mod completato. I plugin locali senza repository richiedono verifica manuale.'
}
function Installed {
 $plugin="$vp\plugins\Kerosene.asi"
 if([IO.File]::Exists($plugin) -or [IO.File]::Exists("$plugin.off")){
  $v=if([IO.File]::Exists("$vp\version.txt")){'Bundle VISE '+[IO.File]::ReadAllText("$vp\version.txt").Trim()}else{'Locale'}
  [pscustomobject]@{id='viseK';name='Kerosene (plugin VISE)';version=$v;enabled=($cfg.mods -and $cfg.engine -eq 'vise' -and [IO.File]::Exists($plugin));local=$false}
 }
 foreach($pair in @(@('kerosene',$kp),@('vise',$vp),@('modmee',"$vp\plugins"))){
  $id=$pair[0];$base=$pair[1]
  $has=switch($id){'vise'{[IO.File]::Exists("$vp\vise_core.dll")}'kerosene'{[IO.File]::Exists("$kp\mods\Kerosene.asi")}'modmee'{[IO.File]::Exists("$vp\plugins\modmee.asi") -or [IO.File]::Exists("$vp\plugins\modmee.asi.off")}}
  if(!$has){continue}
  $v=if([IO.File]::Exists("$base\version.txt")){[IO.File]::ReadAllText("$base\version.txt").Trim()}else{'n/d'}
  $on=$cfg.mods -and ($cfg.engine -eq $id -or ($id -eq 'modmee' -and $cfg.engine -eq 'vise' -and [IO.File]::Exists("$vp\plugins\modmee.asi")))
  [pscustomobject]@{id=$id;name=$id;version=$v;enabled=$on;local=$false}
 }
 $order=if([IO.File]::Exists($orderFile)){[IO.File]::ReadAllLines($orderFile)}
 $locals=@(Get-ChildItem -LiteralPath $cfg.modsDir -File -ErrorAction SilentlyContinue|Where-Object {$_.Name -match '\.(dll|asi)(\.off)?$' -and !($_.Attributes -band [IO.FileAttributes]::ReparsePoint)}|Sort-Object @{Expression={$i=[array]::IndexOf(@($order),($_.Name -replace '\.off$',''));if($i -lt 0){99999}else{$i}}},Name)
 foreach($f in $locals){
  $n=$f.Name -replace '\.off$',''
  [pscustomobject]@{id=$f.Name;name=$n;version=$f.VersionInfo.FileVersion;enabled=($cfg.mods -and $cfg.engine -eq 'base' -and $n -eq $f.Name);local=$true;off=($n -ne $f.Name)}
 }
}
function ArchiveItem($p){
 if(![IO.Directory]::Exists($p) -and ![IO.File]::Exists($p)){return}
 $backup=Join-Path ([IO.Path]::GetDirectoryName($p)) ('.rimossi\'+[guid]::NewGuid().ToString('N'))
 [void][IO.Directory]::CreateDirectory($backup)
 Move-Item -LiteralPath $p -Destination $backup -ErrorAction Stop
 Note "Spostato in $backup"
}
function ModAction($job){
 $id=[string]$job.id
 $op=$job.op
 $items=@(Installed)
 $item=$items|Where-Object id -eq $id|Select-Object -First 1
 if($op -ne 'install' -and !$item){throw 'Mod non trovata'}
 if($id -eq 'modmee' -and $op -eq 'install' -and !(ViseReady)){throw 'Installa prima VISE'}
 if($op -eq 'remove' -and $id -eq 'vise' -and ($items.id -contains 'modmee' -or $items.id -contains 'viseK')){throw 'Rimuovi prima i plugin Modmee e Kerosene di VISE.'}
 if($op -in 'remove','install'){BackupBeforeMod}
 if($id -eq 'viseK' -and $op -eq 'remove'){
  foreach($file in 'Kerosene.asi','Kerosene.asi.off','Kerosene'){ArchiveItem "$vp\plugins\$file"}
  return
 }
 if($item.local){
  $p=Join-Path $cfg.modsDir $item.id
  switch($op){
   'remove'{ArchiveItem $p}
   'toggle'{
    $to=if($item.off){$item.name}else{$item.name+'.off'}
    [IO.File]::Move($p,(Join-Path $cfg.modsDir $to))
   }
   'up'{
    $names=@($items|Where-Object local|ForEach-Object name)
    $i=[array]::IndexOf($names,$item.name)
    if($i -gt 0){$names[$i-1],$names[$i]=$names[$i],$names[$i-1]}
    [IO.File]::WriteAllLines($orderFile,[string[]]$names,$utf)
   }
  }
  return
 }
 if($op -eq 'remove'){
  switch($id){
   'vise'{ArchiveItem $vp}
   'kerosene'{ArchiveItem $kp}
   'modmee'{foreach($file in 'modmee.asi','modmee.asi.off','modmee_core','version.txt'){ArchiveItem "$vp\plugins\$file"}}
  }
  if($cfg.engine -eq $id){$cfg.engine='base';$cfg.kerosene=$false;$cfg.mods=$false}
 }elseif($op -eq 'toggle'){
  if($id -in 'modmee','viseK'){
   if(!(ViseReady)){throw 'Dipendenza VISE assente'}
   $leaf=if($id -eq 'viseK'){'Kerosene'}else{'modmee'}
   $p="$vp\plugins\$leaf.asi"
   if([IO.File]::Exists($p) -and [IO.File]::Exists("$p.off")){throw 'Plugin duplicato'}
   if([IO.File]::Exists("$p.off")){[IO.File]::Move("$p.off",$p)}
   elseif($cfg.mods -and $cfg.engine -eq 'vise'){[IO.File]::Move($p,"$p.off");return}
   $id='vise';$cfg.mods=$false
  }
  if($cfg.engine -eq $id -and $cfg.mods){$cfg.mods=$false}
  else{$cfg.engine=$id;$cfg.mods=$true}
  $cfg.kerosene=$cfg.engine -eq 'kerosene'
 }elseif($op -eq 'install'){
  if($id -notin 'kerosene','vise','modmee'){throw 'Catalogo non valido'}
  if(![IO.File]::Exists("$bin\picatura-Agility.exe")){throw 'Prepara prima il runner'}
  if($id -eq 'kerosene'){InstallK}else{InstallBundle $id $job.tag}
  $cfg.engine=if($id -eq 'kerosene'){'kerosene'}else{'vise'}
  $cfg.kerosene=$id -eq 'kerosene';$cfg.mods=$true
 }
 WriteState $settings $cfg
}
function InstallBundle($id,$tag){
 $ProgressPreference='SilentlyContinue'
 $pkg=GetPackage $id $tag
 if($pkg.zip.digest -notmatch '^sha256:([a-f0-9]{64})$'){throw 'La release non pubblica un digest SHA-256. Installazione bloccata.'}
 $expected=$Matches[1]
 $temp=Join-Path $root ('package-'+[guid]::NewGuid().ToString('N'))
 [void][IO.Directory]::CreateDirectory($temp)
 try{
  Note "Download $($pkg.zip.name)"
  DownloadMod $pkg.zip.browser_download_url "$temp\mod.zip"
  if((Get-FileHash -LiteralPath "$temp\mod.zip").Hash -ne $expected){throw 'Digest non corrispondente.'}
  Note 'Verifica completata. Estrazione...'
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  [IO.Compression.ZipFile]::ExtractToDirectory("$temp\mod.zip","$temp\files")
  if($id -eq 'vise'){
   . (Join-Path $root 'modules/Vise.ps1')
   InstallViseProfile (Join-Path $temp 'files') $pkg.tag
   Note "VISE $($pkg.tag) installato. Profilo attivo."
   return
  }else{
   $asi=Get-ChildItem "$temp\files" -Recurse -Filter modmee.asi -File|Select-Object -First 1
   if(!$asi){throw 'Modmee.asi assente'}
   $place="$vp\plugins";[void][IO.Directory]::CreateDirectory($place)
   if([IO.File]::Exists("$place\modmee.asi.off")){ArchiveItem "$place\modmee.asi.off"}
   Copy-Item -LiteralPath $asi.FullName -Destination "$place\modmee.asi" -Force
   $core=Join-Path $asi.DirectoryName 'modmee_core'
   if([IO.Directory]::Exists($core)){Copy-Item -LiteralPath $core -Destination $place -Force -Recurse}
  }
  [IO.File]::WriteAllText("$place\version.txt",$pkg.tag)
  Note "Installato $id $($pkg.tag)"
 }finally{if([IO.Directory]::Exists($temp)){Remove-Item -LiteralPath $temp -Force -Recurse -ErrorAction SilentlyContinue}}
}
function DownloadMod($url,$path){
 if(([uri]$url).Scheme -ne 'https' -or ([uri]$url).Host -ne 'github.com'){throw 'Indirizzo pacchetto non valido.'}
 for($attempt=0;$attempt -lt 2;$attempt++){
  $res=$null;$stream=$null;$file=$null
  try{
   $req=[Net.HttpWebRequest]::Create($url)
   $req.UserAgent='UPicaturaDesktop'
   $req.Timeout=30000
   $req.ReadWriteTimeout=30000
   $res=$req.GetResponse()
   if($res.ResponseUri.Scheme -ne 'https'){throw 'Trasferimento non sicuro.'}
   $stream=$res.GetResponseStream()
   $file=[IO.File]::Create($path)
   $buf=[byte[]]::new(131072)
   $previous=-5
   while(($n=$stream.Read($buf,0,$buf.Length)) -gt 0){
    $file.Write($buf,0,$n)
    if($res.ContentLength -gt 0){
     $pct=[math]::Floor(100*$file.Position/$res.ContentLength)
     if($pct -ge $previous+5){Note "Download $pct%";$previous=$pct}
    }
   }
   if($res.ContentLength -gt 0 -and $file.Position -ne $res.ContentLength){throw 'File incompleto.'}
   Note 'Download 100%'
   return
  }catch{
   if($attempt -or $_.Exception.Message -match '403|429'){throw "Download interrotto. $($_.Exception.Message)"}
   Note 'Connessione interrotta. Nuovo tentativo...'
   Start-Sleep -Seconds 1
  }finally{
   if($file){$file.Dispose()}
   if($stream){$stream.Dispose()}
   if($res){$res.Dispose()}
  }
 }
}
