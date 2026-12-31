param([string]$Zip)
$ErrorActionPreference='Stop'
$root=Join-Path ([IO.Path]::GetTempPath()) ('Vise test '+[guid]::NewGuid().ToString())
$utf=[Text.UTF8Encoding]::new($false)
. ./modules/Store.ps1
. ./modules/Vise.ps1
. ./SaveFunctions.ps1
function Note($line){Write-Host $line}
$bin=Join-Path $root 'bin'
$vp=Join-Path $root 'Profili/VISE'
$pref=Join-Path $root 'mode'
$cfg=@{dx='Auto'}
$extracted=Join-Path $root 'files'
$code=[IO.File]::ReadAllText("$PWD/Kerosene.ps1")
if([IO.Path]::DirectorySeparatorChar -eq '/'){$code=$code.Replace('\','/')}
. ([scriptblock]::Create($code))
try{
 [void][IO.Directory]::CreateDirectory($bin)
 [IO.File]::WriteAllText("$bin/picatura-Windows.exe",'mock')
 [IO.File]::WriteAllText($pref,'Windows')
 Add-Type -AssemblyName System.IO.Compression.FileSystem
 [IO.Compression.ZipFile]::ExtractToDirectory($Zip,$extracted)
 InstallViseProfile $extracted 'v1.2.2'
 if([IO.File]::ReadAllText("$vp/vodka.exe") -ne 'mock'){throw 'runner'}
 [IO.File]::WriteAllText("$vp/vise.ini",'custom')
 [IO.File]::WriteAllText("$vp/plugins/modmee.asi",'example')
 InstallViseProfile $extracted 'v1.2.2'
 if([IO.File]::ReadAllText("$vp/vise.ini") -ne 'custom' -or ![IO.File]::Exists("$vp/plugins/modmee.asi")){throw 'migration'}
 if(![IO.File]::Exists("$vp/plugins/Kerosene.asi.off")){throw 'Kerosene optional'}
 $settings="$root/settings.json"
 $cfg=@{dx='Windows';engine='base';mods=$false;modsDir=$bin}
 $kp="$root/K";$orderFile="$root/order"
 $raw=[IO.File]::ReadAllText("$PWD/modules/Catalog.ps1")
 if([IO.Path]::DirectorySeparatorChar -eq '/'){$raw=$raw.Replace('$vp\','$vp/').Replace('plugins\','plugins/')}
 . ([scriptblock]::Create($raw))
 ModAction @{id='viseK';op='toggle'}
 if(@(Installed|Where-Object enabled).Count -ne 3){throw 'VISE and two plugins'}
 ModAction @{id='modmee';op='toggle'}
 if(@(Installed|Where-Object enabled).Count -ne 2){throw 'independent switch'}
 InstallViseProfile $extracted 'v1.2.2'
 if(![IO.File]::Exists("$vp/plugins/Kerosene.asi")){throw 'Kerosene persistence'}
 $bad=Get-ChildItem $extracted -Recurse -Filter vise_core.dll|Select-Object -First 1
 [IO.File]::WriteAllText($bad.FullName,'corrupted')
 try{InstallViseProfile $extracted 'v1.2.2';throw 'corruption not detected'}catch{if($_.Exception.Message -notmatch 'Verifica VISE fallita'){throw}}
 if([IO.File]::ReadAllText("$vp/vise.ini") -ne 'custom' -or (Get-ChildItem (Split-Path $vp) -Filter 'VISE-new-*')){throw 'rollback'}
 'VISE OK'
}finally{Remove-Item $root -Force -Recurse}
