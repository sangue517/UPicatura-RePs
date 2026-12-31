function ReadState($p,$fallback){
 try{if([IO.File]::Exists($p)){return ([IO.File]::ReadAllText($p)|ConvertFrom-Json)}}catch{}
 return $fallback
}
function WriteState($p,$v){
 $tmp=$p+'.'+[guid]::NewGuid().ToString('N')
 [IO.File]::WriteAllText($tmp,($v|ConvertTo-Json -Depth 10 -Compress),$utf)
 if([IO.File]::Exists($p)){[IO.File]::Replace($tmp,$p,[NullString]::Value)}else{[IO.File]::Move($tmp,$p)}
}
function Paths {
 $script:settings=Join-Path $root 'settings.json'
 $script:cfg=ReadState $settings ([pscustomobject]@{})
 $defaults=@{folder='';game='';dx='Auto';profile='qhd60';fgStart='menu';outputSize='1440';mods=$false;kerosene=$false;engine='base';data="$root\Dati";modsDir="$root\Mods";logs="$root\Logs";motion=$true;contrast=$false;video=$true;collapsed=$false}
 foreach($key in $defaults.Keys){if($null -eq $cfg.$key){$cfg|Add-Member -NotePropertyName $key -NotePropertyValue $defaults[$key] -Force}}
 $cfg.profile='qhd60'
 if($cfg.kerosene){$cfg.engine='kerosene'}
 $script:dataRoot=$cfg.data
 $script:logDir=$cfg.logs
 foreach($dir in $cfg.data,$cfg.modsDir,$cfg.logs){try{[void][IO.Directory]::CreateDirectory($dir)}catch{}}
 $script:runner=(ReadState "$root\runners201.json" $null).current
 if(!$runner){$script:runner='runner-201-r1'}
 if($runner -cnotmatch '^(runner-201-r1|github-[0-9a-f]{16}-[0-9a-f]{8})$'){throw 'Runner non riconosciuto'}
 $script:release="$root\$runner\target\release"
 $script:kp="$root\Profili\Kerosene"
 $script:vp="$root\Profili\VISE"
 $script:orderFile="$root\ordine.txt"
 $script:log=Join-Path $cfg.logs 'ultima-sessione.log'
 if(![IO.Directory]::Exists($cfg.logs)){$script:log="$root\ultima-sessione.log"}
}
function SafeDirs($path){
 if([IO.Directory]::Exists($path)){
  Get-ChildItem -LiteralPath $path -Directory -Force | Where-Object {!($_.Attributes -band [IO.FileAttributes]::ReparsePoint)}
 }
}
function SlotInfo($slot){
 $decoder=[Text.UTF8Encoding]::new($false,$true)
 if($slot.Name -notmatch '~[a-f0-9]{16}$'){
  if($slot.Name -notmatch '^(?:[a-z0-9_-]|%[a-f0-9]{2})+$'){return}
  $blob=Get-ChildItem -LiteralPath $slot.FullName -File -Force|Where-Object {$_.Name -match '^(?:[a-z0-9_-]|%[a-f0-9]{2})+$' -and !($_.Attributes -band [IO.FileAttributes]::ReparsePoint)}|Select-Object -First 1
  if(!$blob){return}
  $label=$slot.Name
  $display=Join-Path $slot.FullName '.display'
  if([IO.File]::Exists($display) -and (Get-Item -LiteralPath $display -Force).Length -lt 8192 -and !([IO.File]::GetAttributes($display) -band [IO.FileAttributes]::ReparsePoint)){
   $label=[IO.File]::ReadAllText($display,$decoder)
  }
  return @{name=$label;date=$slot.LastWriteTime}
 }
 $versions=SafeDirs $slot.FullName|Where-Object Name -Match '^v[1-9][0-9]{0,17}$'|Sort-Object {[long]$_.Name.Substring(1)} -Descending
 foreach($ver in $versions){
  $r=$null
  try{
   $path=Join-Path $ver.FullName 'manifest'
   if(![IO.File]::Exists($path) -or ([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint)){continue}
   $r=[IO.BinaryReader]::new([IO.File]::OpenRead($path))
   if($r.BaseStream.Length -gt 1MB){continue}
   $count=0;$title=''
   while($r.BaseStream.Position -lt $r.BaseStream.Length){
    $n=$r.ReadUInt32()
    if($n -gt 8192 -or $n -gt $r.BaseStream.Length-$r.BaseStream.Position){throw 'manifest'}
    $field=$decoder.GetString($r.ReadBytes($n)).Trim()
    if($count -lt 2){if($field){$title=$field}}
    else{
     $blob=Join-Path $ver.FullName ([string]($count-2))
     if(![IO.File]::Exists($blob) -or ([IO.File]::GetAttributes($blob) -band [IO.FileAttributes]::ReparsePoint)){throw 'blob'}
    }
    $count++
   }
   if($count -lt 2 -or !$title){continue}
   $meta=Join-Path $ver.FullName 'blobs'
   if([IO.File]::Exists($meta)){
    if(([IO.File]::GetAttributes($meta) -band [IO.FileAttributes]::ReparsePoint) -or (Get-Item -LiteralPath $meta).Length -ne 4 -or [BitConverter]::ToUInt32([IO.File]::ReadAllBytes($meta),0) -ne ($count-2)){continue}
   }
   return @{name=$title;date=$ver.LastWriteTime}
  }catch{}finally{if($r){$r.Dispose()}}
 }
}
function SaveList($dir){
 if(!$dir){return}
 $aliases=ReadState "$root\nomi.json" ([pscustomobject]@{})
 foreach($user in SafeDirs $dir){
  if($user.Name -notmatch '^[a-f0-9]{16}$'){continue}
  foreach($service in SafeDirs $user.FullName){
   foreach($slot in SafeDirs $service.FullName){
    if($slot.Name -match '\.(gone|new|bak)$'){continue}
    $info=SlotInfo $slot
    if(!$info){continue}
    $title=$info.name
    $when=$info.date
    $key=(Split-Path (Split-Path $dir) -Leaf)+'/'+$user.Name+'/'+$service.Name+'/'+$slot.Name
    $pct=$null
    if($title -match '(?i)(?:story|storia|completion|progresso)\D{0,8}(\d{1,3}(?:[.,]\d+)?)\s*%'){
     $val=[double]::Parse($Matches[1].Replace(',','.'),[cultureinfo]::InvariantCulture)
     if($val -le 100){$pct=$val}
    }
    $alias=$aliases.PSObject.Properties[$key]
    $label=if($alias){$alias.Value}else{$title}
    [pscustomobject]@{key=$key;name=$label;original=$title;percent=$pct;date=$when.ToString('dd/MM/yyyy HH:mm');stamp=$when.Ticks}
   }
  }
 }
}
function RenameSlot($key,$name){
 $name=$name.Trim()
 if(!$name -or $name.Length -gt 48 -or $name -match '[\x00-\x1f<>:"/\\|?*]' -or $name -match '\.$'){throw 'Nome non valido. Usa da 1 a 48 caratteri.'}
 $items=@(SaveList (SavePath $cfg.game))
 if(!($items.key -contains $key)){throw 'Salvataggio non trovato'}
 if($items|Where-Object {$_.key -ne $key -and $_.name -eq $name}){throw 'Nome gia utilizzato'}
 $aliases=ReadState "$root\nomi.json" ([pscustomobject]@{})
 $aliases|Add-Member -NotePropertyName $key -NotePropertyValue $name -Force
 WriteState "$root\nomi.json" $aliases
}
function BackupBeforeMod {
 $dir=SavePath $cfg.game
 if(!$dir){
  $ids=@(SafeDirs $cfg.data | Where-Object { $_.Name -match '^[a-f0-9]{8}$' -and [IO.Directory]::Exists((Join-Path $_.FullName 'saves')) })
  if($ids.Count){throw 'Seleziona il gioco per identificare la cartella saves da proteggere.'}
  return
 }
 if(![IO.Directory]::Exists($dir) -or !(Get-ChildItem -LiteralPath $dir -Force|Select-Object -First 1)){return}
 $dest=Join-Path "$root\Backup" ((Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N').Substring(0,6))
 if($dest.StartsWith($dir.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Percorso di backup interno ai dati.'}
 CopySaveTree $dir (Join-Path $dest (Split-Path $dir -Leaf))
 Note "Backup completato - $dest"
}
function ActiveMods {
 if($cfg.engine -eq 'kerosene'){return "$kp\mods"}
 if($cfg.engine -eq 'vise'){return "$vp\plugins"}
 return $cfg.modsDir
}
function LocalIssues {
 if(![IO.Directory]::Exists($cfg.folder)){'Cartella del gioco mancante'}
 if(![IO.File]::Exists($cfg.game)){'Eseguibile del gioco mancante'}
 elseif(!$cfg.game.StartsWith($cfg.folder.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)){'EXE esterno alla cartella selezionata'}
 if(![IO.File]::Exists("$release\picatura-Agility.exe")){'Runner assente. Installa dipendenze e runner.'}
 if(![IO.File]::Exists("$release\D3D12\D3D12Core.dll") -and ![IO.File]::Exists("$release\picatura-Windows.exe")){'D3D12Core.dll mancante'}
 if(![IO.Directory]::Exists("$release\shader-replace") -and ![IO.Directory]::Exists("$root\$runner\target\shader-replace")){'Shader mancanti'}
 foreach($part in 'dlss\nvngx_dlss.dll','streamline\sl.interposer.dll','SDL3.dll'){
  if(![IO.File]::Exists((Join-Path $release $part))){"Componente facoltativo assente - $part"}
 }
 if($cfg.dx -eq 'Agility' -and ![IO.File]::Exists("$release\D3D12\D3D12Core.dll")){'Profilo Agility incompleto. Ripara o usa Automatico.'}
 if($cfg.mods -and $cfg.engine -eq 'base'){
  $files=@(Installed|Where-Object local)
  foreach($group in ($files|Group-Object name|Where-Object Count -gt 1)){"Duplicato - $($group.Name)"}
  if(($files|Where-Object enabled).name -contains 'Kerosene.asi'){'Kerosene nella cartella Standard. Usa il profilo dedicato.'}
 }
 foreach($d in $cfg.data,$cfg.modsDir,$cfg.logs){
  try{$probe=Join-Path $d ([guid]::NewGuid().ToString('N'));[IO.File]::Create($probe).Dispose();[IO.File]::Delete($probe)}
  catch{"Scrittura non disponibile - $d"}
 }
 if($cfg.mods -and $cfg.engine -eq 'vise' -and !(ViseReady)){'VISE assente o incompleto'}
 if($cfg.mods -and $cfg.engine -eq 'kerosene' -and !(KReady)){'Kerosene assente o incompleto'}
 if([IO.File]::Exists("$vp\plugins\modmee.asi") -and !(ViseReady)){'Modmee richiede VISE'}
 if([IO.File]::Exists("$kp\vise_core.dll") -or [IO.File]::Exists("$vp\mods\ViceHook.dll")){'Conflitto tra profili VISE e Kerosene'}
 if($cfg.folder -and [IO.Directory]::Exists($cfg.folder)){
  try{[void][IO.Directory]::CreateDirectory("$($cfg.folder)\logs\diagnostics");$probe=Join-Path "$($cfg.folder)\logs\diagnostics" ([guid]::NewGuid().ToString('N'));[IO.File]::Create($probe).Dispose();[IO.File]::Delete($probe)}catch{'Diagnostica in cartella di riserva. Gioco non scrivibile.'}
 }
}

function OldTargets {
 foreach($name in 'runner-100-r1','runner-104-r1','runner-120-r1'){
  $base=Join-Path $root $name
  $target=Join-Path $base 'target'
  if(![IO.File]::Exists((Join-Path $base 'apps/larp/Cargo.toml')) -or ![IO.File]::Exists((Join-Path $target 'release/picatura-Agility.exe'))){continue}
  $safe=$true
  foreach($path in $cfg.data,$cfg.folder,$cfg.game,$cfg.modsDir,$cfg.logs,$release){
   if($path -and ([IO.Path]::GetFullPath($path)+[IO.Path]::DirectorySeparatorChar).StartsWith(($target+[IO.Path]::DirectorySeparatorChar),[StringComparison]::OrdinalIgnoreCase)){$safe=$false}
  }
  foreach($dir in $root,$base,$target){
   if([IO.File]::GetAttributes($dir) -band [IO.FileAttributes]::ReparsePoint){$safe=$false}
  }
  if($safe){$target}
 }
}
