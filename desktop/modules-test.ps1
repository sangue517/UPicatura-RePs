$ErrorActionPreference='Stop'
$root=Join-Path ([IO.Path]::GetTempPath()) ('Launcher '+[guid]::NewGuid().ToString())
$utf=[Text.UTF8Encoding]::new($false)
[void][IO.Directory]::CreateDirectory($root)
function Note($t){Write-Host $t}
foreach($file in 'modules/Store.ps1','modules/Catalog.ps1','modules/Session.ps1','SaveFunctions.ps1'){
 $raw=[IO.File]::ReadAllText("$PWD/$file")
 if([IO.Path]::DirectorySeparatorChar -eq '/'){$raw=$raw.Replace('$root\','$root/').Replace('$vp\','$vp/').Replace('$kp\','$kp/').Replace('Profili\','Profili/').Replace('plugins\','plugins/').Replace('$($cfg.folder)\logs\diagnostics','$($cfg.folder)/logs/diagnostics')}
 . ([scriptblock]::Create($raw))
}
Paths
$cfg.folder=$root
$cfg.mods=$true
WriteState $settings $cfg
Paths
$slot="$($cfg.data)/0123ABCD/saves/1234567890ABCDEF/Container/Foo~1234567890abcdef/v2"
[void][IO.Directory]::CreateDirectory($slot)
$b=[IO.BinaryWriter]::new([IO.File]::Create("$slot/manifest"))
foreach($x in 'name','Storia 47,2%'){$b.Write([int]$x.Length);$b.Write([Text.Encoding]::UTF8.GetBytes($x))}
$b.Dispose()
$sv=SavePath ''
[void][IO.Directory]::CreateDirectory((Join-Path (Split-Path $slot) 'v3'))
[IO.File]::WriteAllText((Join-Path (Split-Path $slot) 'v3/manifest'),'torn')
[void][IO.Directory]::CreateDirectory("$sv/1234567890ABCDEF/Container/Empty")
$list=@(SaveList $sv)
if($list.Count -ne 1 -or $list[0].percent -ne 47.2){throw 'read slot'}
RenameSlot $list[0].key 'Prologo'
if((SaveList $sv).name -ne 'Prologo'){throw 'alias'}
BackupBeforeMod
if(!(Get-ChildItem "$root/Backup" -Recurse -Filter manifest)){throw 'Backup'}
foreach($n in 'a.dll','b.asi'){[IO.File]::WriteAllText((Join-Path $cfg.modsDir $n),'mock')}
ModAction @{op='up';id='b.asi'}
if(@(Installed)[0].id -ne 'b.asi'){throw 'order'}
ModAction @{op='toggle';id='a.dll'}
if(@(Installed|Where-Object enabled).Count -ne 1){throw 'toggle'}
try{ModAction @{op='install';id='modmee'};throw 'missing dependency undetected'}catch{if($_.Exception.Message -notmatch 'VISE'){throw}}
$tag="$root/play-1"
$p=@{Id=1}
$env:PICATURA_METRICS="$tag.fps"
[IO.File]::WriteAllText($env:PICATURA_METRICS,'26.1,81.0')
InitSession
$script:rc=1
Snapshot $true
$r=ReadState "$tag.live" $null
if($r.exitCode -ne 1 -or $r.events -notcontains 'gap' -or $r.events -notcontains 'fps-drop'){throw 'session'}
[IO.File]::WriteAllText($env:PICATURA_METRICS,'61.0,12.0,57.5,19.5,26.8,26.8,1,90,1')
Snapshot $true
$r=ReadState "$tag.live" $null
if($r.present.fps -ne 57.5 -or $r.present.ambient -ne 90 -or $r.events -notcontains 'present-over25' -or $r.fps -ne 61){throw 'present parser'}
$p=[Diagnostics.Process]::GetCurrentProcess()
$script:lastSample=-1
Snapshot
$loads=ReadState "$tag.gpu" $null
if($loads.Count -ne 3 -or $loads[2] -lt 1){throw 'Working set'}
$base="$root/runner-120-r1"
[void][IO.Directory]::CreateDirectory("$base/apps/larp")
[void][IO.Directory]::CreateDirectory("$base/target/release")
[IO.File]::WriteAllText("$base/apps/larp/Cargo.toml",'mock')
[IO.File]::WriteAllText("$base/target/release/picatura-Agility.exe",'mock')
if(@(OldTargets).Count -ne 1){throw 'legacy detection'}
$cfg.logs="$base/target/logs"
if(@(OldTargets).Count){throw 'protected logs'}
'Modules passed'
Remove-Item -LiteralPath $root -Recurse -Force
