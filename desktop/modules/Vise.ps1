# Stage a Windows runner bundle beside the live profile. Never run bundle scripts.
function InstallViseProfile($extracted,$version){
 $manifests=@(Get-ChildItem -LiteralPath $extracted -Recurse -Filter 'vise-bundle.json' -File)
 if($manifests.Count -ne 1){throw 'Il pacchetto VISE non contiene un manifesto univoco.'}
 $bundle=$manifests[0].DirectoryName
 $manifest=ReadState $manifests[0].FullName $null
 if($manifest.schema -ne 'vise.bundle_manifest.v1' -or $manifest.platform -ne 'windows-x64' -or
    $manifest.entry_proxy -ne 'xinput1_4.dll' -or $manifest.core_library -ne 'vise_core.dll' -or
    $manifest.version -ne ($version -replace '^v','')){throw 'Formato o versione del bundle VISE non compatibile.'}
 $parent=Split-Path $vp
 [void][IO.Directory]::CreateDirectory($parent)
 $nonce=[guid]::NewGuid().ToString('N')
 $stage=Join-Path $parent "VISE-new-$nonce"
 $old=Join-Path $parent "VISE-backup-$nonce"
 $mode='Agility'
 if($cfg.dx -eq 'Windows' -or ($cfg.dx -eq 'Auto' -and [IO.File]::Exists($pref) -and [IO.File]::ReadAllText($pref).Trim() -eq 'Windows')){$mode='Windows'}
 Note "Preparazione VISE $version - DirectX $mode"
 try{
  if([IO.Directory]::Exists($vp)){
   CopySaveTree $vp $stage
  }else{[void][IO.Directory]::CreateDirectory($stage)}
  $profileDir=$stage
  StageProfile $mode
  $seen=@{}
  $sumFile=Join-Path $bundle 'SHA256SUMS.txt'
  foreach($line in [IO.File]::ReadAllLines($sumFile)){
   if($line -notmatch '^([a-fA-F0-9]{64})\s+\*?(.+)$'){continue}
   $hash=$Matches[1];$rel=$Matches[2]
   if($rel -eq 'optional/kerosene.zip'){
    $archive=Join-Path $bundle $rel
    if((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne $hash){throw 'Verifica VISE fallita - Kerosene'}
    $plugin=Join-Path $stage 'plugins/Kerosene.asi'
    if([IO.File]::Exists($plugin) -and [IO.File]::Exists("$plugin.off")){throw 'Kerosene duplicato nei plugin VISE'}
    $zip=[IO.Compression.ZipFile]::OpenRead($archive)
    $found=$false
    try{
     foreach($part in $zip.Entries){
      $name=$part.FullName
      if($name -match '[:\\]|(^|/)(\.data|updater)(/|$)|[. ](/|$)|//|/$'){continue}
      if($name -eq 'mods/Kerosene.asi'){
       $found=$true
       $out=if([IO.File]::Exists($plugin)){$plugin}else{"$plugin.off"}
      }elseif($name -eq 'licenses/Kerosene-LICENSE.txt'){
       $out=Join-Path $stage 'plugins/Kerosene/licenses/Kerosene-LICENSE.txt'
      }elseif($name -match '^mods/Kerosene/(.+\.(png|ini|txt|json|ttf|otf|wav|xml))$'){
       $out=Join-Path $stage ('plugins/Kerosene/'+$Matches[1])
       if($out -match '\.(ini|json)$' -and [IO.File]::Exists($out)){continue}
      }else{continue}
      [void][IO.Directory]::CreateDirectory((Split-Path $out))
      [IO.Compression.ZipFileExtensions]::ExtractToFile($part,$out,$true)
     }
     if(!$found){throw 'Plugin Kerosene assente'}
    }finally{$zip.Dispose()}
    continue
   }
   if($rel -notmatch '^(xinput1_4\.dll|vise_core\.dll|ViceHook\.dll|vise\.ini|vise-bundle\.json|(plugins|profiles|mods|scripts|licenses)/.+)$'){continue}
   if($rel.Contains('\') -or $rel.Contains(':') -or $rel.Split('/') -contains '..' -or $seen.ContainsKey($rel)){throw 'Percorso non valido nel bundle VISE.'}
   $source=Join-Path $bundle $rel
   $dest=Join-Path $stage $rel
   if((Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash -ne $hash){throw "Verifica VISE fallita - $rel"}
   $seen[$rel]=$true
   if([IO.File]::Exists($dest) -and $rel -match '^(vise\.ini|plugins/(vise-menu-settings\.json|vise-mnk\.ini|locales/.*)|mods/.*|scripts/.*)$'){continue}
   [void][IO.Directory]::CreateDirectory((Split-Path $dest))
   [IO.File]::Copy($source,$dest,$true)
  }
  foreach($rel in (@('vise-bundle.json','xinput1_4.dll','vise_core.dll','ViceHook.dll','vise.ini','plugins/vise-menu.asi')+@($manifest.bundled_plugins))){
   if(!$seen[$rel] -or ![IO.File]::Exists((Join-Path $stage $rel))){throw "File VISE mancante - $rel"}
  }
  $ini=Join-Path $stage 'ViceHook.ini'
  if(![IO.File]::Exists($ini)){[IO.File]::WriteAllText($ini,"[keys]`r`nreload_key=145`r`n",$utf)}
  [IO.File]::WriteAllText((Join-Path $stage 'version.txt'),$version,$utf)
  Note "VISE verificato - $($seen.Count) file. Attivazione profilo."
  if([IO.Directory]::Exists($vp)){[IO.Directory]::Move($vp,$old)}
  try{[IO.Directory]::Move($stage,$vp)}catch{
   if([IO.Directory]::Exists($old) -and ![IO.Directory]::Exists($vp)){[IO.Directory]::Move($old,$vp)}
   throw
  }
  if([IO.Directory]::Exists($old)){Note "Profilo precedente salvato in $old"}
 }finally{
  if([IO.Directory]::Exists($stage)){Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue}
 }
}
