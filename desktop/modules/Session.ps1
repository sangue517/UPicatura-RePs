function InitSession {
 $script:elapsed=[Diagnostics.Stopwatch]::StartNew()
 $script:before=[long](ReadState "$root\tempo.json" $null).seconds
 $script:lastSample=-1
 $script:prevFps=0
 $script:lastCpu=$null
 $script:profileMods=@(Installed|Where-Object enabled|ForEach-Object name)
 $script:inWorld=$false
 $script:diagnostics="$($cfg.folder)\logs\diagnostics"
 $name=(Get-Date -Format 'yyyyMMdd-HHmmss')+"-$PID"
 try{
  [void][IO.Directory]::CreateDirectory($diagnostics)
  $script:trace=Join-Path $diagnostics "$name.jsonl"
  [IO.File]::WriteAllText($trace,'',$utf)
 }catch{
  $script:diagnostics=Join-Path $cfg.logs 'diagnostics'
  [void][IO.Directory]::CreateDirectory($diagnostics)
  $script:trace=Join-Path $diagnostics "$name.jsonl"
 }
 WriteState "$tag.info" @{file=$trace;start=[datetime]::UtcNow.Ticks;before=$before;game=$p.Id}
 [IO.File]::AppendAllText($trace,((@{event='start';at=(Get-Date -Format o);mods=$profileMods;profile=$cfg.profile;fgStart=$cfg.fgStart;outputSize=$cfg.outputSize;engine=$cfg.engine;runner=$runner}|ConvertTo-Json -Compress)+[Environment]::NewLine),$utf)
 $watch=[Diagnostics.ProcessStartInfo]::new()
 $watch.FileName="$PSHOME\powershell.exe"
 $watch.Arguments='-NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "'+$root+'\modules\Sensors.ps1" -WorkerId '+$PID
 $watch.UseShellExecute=$false;$watch.CreateNoWindow=$true
 if([IO.File]::Exists($watch.FileName)){[void][Diagnostics.Process]::Start($watch)}
}
function Snapshot([bool]$final=$false){
 if(!$elapsed){return}
 $sec=[long][math]::Floor($elapsed.Elapsed.TotalSeconds)
 if(!$final -and $sec -eq $lastSample){return}
 $script:lastSample=$sec
 $hw=ReadState "$tag.sensors" $null
 if($hw -and ([datetime]::UtcNow.Ticks-$hw.at) -gt 120000000){$hw=$null}
 $cpuPct=$null;$rss=$null
 if(!$final -and $p -is [Diagnostics.Process]){
  try{
   $p.Refresh()
   $rss=[int]($p.WorkingSet64/1MB)
   $now=$elapsed.Elapsed.TotalSeconds
   $used=$p.TotalProcessorTime.TotalSeconds
   if($null -ne $script:lastCpu -and $now -gt $script:lastClock){
    $cpuPct=[math]::Min(100,[int](100*($used-$script:lastCpu)/(($now-$script:lastClock)*[Environment]::ProcessorCount)))
   }
   $script:lastCpu=$used;$script:lastClock=$now
   $g=-1;$c=-1
   if($null -ne $hw.gpu -and ([datetime]::UtcNow.Ticks-$hw.at) -lt 65000000){$g=[int]$hw.gpu}
   if($null -ne $cpuPct){$c=$cpuPct}
   WriteState "$tag.gpu" @($g,$c,$rss)
  }catch{}
 }
 $fps=$null;$gap=$null;$cadence=$null
 if([IO.File]::Exists($env:PICATURA_METRICS)){
  $last=Get-Content -LiteralPath $env:PICATURA_METRICS -Tail 1 -ErrorAction SilentlyContinue
  $fields=([string]$last).Split(',')
  if($fields.Count -eq 9 -and $last -match '^[0-9]+(\.[0-9]+)?(,[0-9]+(\.[0-9]+)?){8}$'){
   $v=@($fields|ForEach-Object {[double]::Parse($_,[cultureinfo]::InvariantCulture)})
   $cadence=@{fps=$v[2];p95=$v[3];p99=$v[4];max=$v[5];over25=$v[6];ambient=$v[7];world=($v[8] -eq 1)}
   $last=$fields[0]+','+$fields[1]
  }
  if($last -match '^([0-9.]+),([0-9.]+)$'){
   $fps=[double]::Parse($Matches[1],[cultureinfo]::InvariantCulture)
   $gap=[double]::Parse($Matches[2],[cultureinfo]::InvariantCulture)
   if($fps -gt 15){$script:inWorld=$true}
  }
 }
 $events=@()
 if($cadence.world -and $cadence.over25 -gt 0){$events+='present-over25'}
 if($null -ne $fps -and $inWorld -and ($fps -lt 30 -or $fps -lt $prevFps*0.75)){$events+='fps-drop'}
 if($gap -gt 50){$events+='gap'}
 if($hw.gpu -ge 98 -or $hw.cpu -ge 95 -or $hw.ram -ge 90){$events+='pressure'}
 if($fps){$script:prevFps=$fps}
 if($rss -gt 16384 -or $cpuPct -gt 60 -or $hw.gpu -gt 70){$events+='over-target'}
 $row=@{processCpuPct=$cpuPct;workingMiB=$rss;at=(Get-Date -Format o);seconds=$sec;total=$before+$sec;fps=$fps;gap=$gap;hw=$hw;events=$events;present=$cadence}
 if($events.Count){$row.mods=$profileMods}
 if($final){$row.exitCode=$script:rc;$row.forced=$forced;$row.event='exit';$row.mods=$profileMods}
 if($final -or $sec%5 -eq 0){WriteState "$root\tempo.json" @{seconds=$before+$sec}}
 WriteState "$tag.live" $row
 [IO.File]::AppendAllText($trace,(($row|ConvertTo-Json -Depth 5 -Compress)+[Environment]::NewLine),$utf)
}
