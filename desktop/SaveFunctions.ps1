function SavePath([string]$game){
 $base=if($dataRoot){$dataRoot}else{Join-Path $root 'Dati'}
 [void][IO.Directory]::CreateDirectory($base)
 if($game -and [IO.File]::Exists($game)){
  $config=Join-Path ([IO.Path]::GetDirectoryName($game)) 'MicrosoftGame.config'
  if([IO.File]::Exists($config) -and (Get-Item -LiteralPath $config).Length -lt 1MB){
   $text=[IO.File]::ReadAllText($config) -replace '(?s)<!--.*?-->',''
   $ids=[regex]::Matches($text,'<TitleId>\s*(?:0x)?([0-9A-Fa-f]{1,8})\s*</TitleId>')
   if($ids.Count -eq 1){
    $id=[Convert]::ToUInt32($ids[0].Groups[1].Value,16)
    if($id -gt 0){return Join-Path (Join-Path $base $id.ToString('X8')) 'saves'}
   }
  }
 }
 $found=@(Get-ChildItem -LiteralPath $base -Directory | Where-Object Name -Match '^[A-Fa-f0-9]{8}$')
 if($found.Count -eq 1){return Join-Path $found[0].FullName 'saves'}
 return $null
}
function CopySaveTree($from,$to){
 if(([IO.File]::GetAttributes($from) -band [IO.FileAttributes]::ReparsePoint)){throw 'Collegamento non ammesso nei salvataggi.'}
 [void][IO.Directory]::CreateDirectory($to)
 foreach($f in Get-ChildItem -LiteralPath $from -Force){
  if($f.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Collegamento non ammesso nei salvataggi.'}
  $dest=Join-Path $to $f.Name
  if($f.PSIsContainer){CopySaveTree $f.FullName $dest}
  else{[IO.File]::Copy($f.FullName,$dest,$false)}
 }
}
function ImportSaves($from,$to){
 $srcDir=Get-Item -LiteralPath $from
 if($srcDir.Name -ine 'saves' -or !$srcDir.PSIsContainer){throw 'Seleziona la cartella chiamata saves, non una sottocartella.'}
 if($srcDir.Parent.Name -match '^[0-9a-f]{8}$' -and $srcDir.Parent.Name -ine (Split-Path (Split-Path $to) -Leaf)){throw 'ID del gioco diverso. Importazione annullata.'}
 if(!(Get-ChildItem -LiteralPath $from -Directory -Force | Select-Object -First 1)){throw 'Cartella saves vuota o non riconosciuta.'}
 $sep=[IO.Path]::DirectorySeparatorChar
 $a=$srcDir.FullName+$sep
 $b=[IO.Path]::GetFullPath($to)+$sep
 if($a.StartsWith($b,[StringComparison]::OrdinalIgnoreCase) -or $b.StartsWith($a,[StringComparison]::OrdinalIgnoreCase)){throw 'Le cartelle devono essere separate.'}
 $key=(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N').Substring(0,6)
 $stage=Join-Path (Split-Path $to) ('import-'+$key)
 $backup=Join-Path (Join-Path (Join-Path (Split-Path $to) '.backup') $key) 'saves'
 if(($stage+$sep).StartsWith($a,[StringComparison]::OrdinalIgnoreCase)){throw 'Origine e destinazione sovrapposte'}
 try{
  CopySaveTree $from $stage
  if((Get-Command SaveList -ErrorAction SilentlyContinue) -and !(@(SaveList $stage).Count)){throw 'Nessuno slot valido nella copia. Dati precedenti conservati.'}
 }catch{
  if([IO.Directory]::Exists($stage)){Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue}
  throw
 }
 [void][IO.Directory]::CreateDirectory((Split-Path $to))
 if([IO.Directory]::Exists($to)){
  [void][IO.Directory]::CreateDirectory((Split-Path $backup))
  [IO.Directory]::Move($to,$backup)
 }
 try{[IO.Directory]::Move($stage,$to)}catch{
  if([IO.Directory]::Exists($backup) -and ![IO.Directory]::Exists($to)){[IO.Directory]::Move($backup,$to)}
  throw
 }
 if([IO.Directory]::Exists($backup)){return $backup}
}
