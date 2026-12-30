param([int]$WorkerId)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$utf=[Text.UTF8Encoding]::new($false)
. "$PSScriptRoot\Store.ps1"
$tag="$root\play-$WorkerId"
$info=ReadState "$tag.info" $null
if(!$info){exit 1}
$gpuCmd="$env:SystemRoot\System32\nvidia-smi.exe"
$env:PATH="$env:SystemRoot\System32;$env:PATH"
$hasTemp=$true
while([IO.File]::Exists("$tag.ready") -and (Get-Process -Id $WorkerId -ErrorAction SilentlyContinue)){
 $cpu=$null;$ram=$null;$gpu=$null;$gt=$null;$ct=$null;$rt=$null
 try{
  $cpu=[math]::Round((Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'").PercentProcessorTime)
  $os=Get-CimInstance Win32_OperatingSystem
  $ram=[math]::Round(100*(1-$os.FreePhysicalMemory/$os.TotalVisibleMemorySize),1)
 }catch{}
 try{
  if([IO.File]::Exists($gpuCmd)){
   $value=& $gpuCmd --query-gpu=utilization.gpu,temperature.gpu --format=csv,noheader,nounits -i 0
   if($value -match '^\s*(\d+),\s*(\d+)'){$gpu=[int]$Matches[1];$gt=[int]$Matches[2]}
  }
 }catch{}
 if($hasTemp){
  try{
   $sensors=Get-CimInstance -Namespace root/LibreHardwareMonitor -ClassName Sensor -Filter "SensorType='Temperature'"
   foreach($s in $sensors){
    if($s.Name -eq 'CPU Package'){$ct=[math]::Round($s.Value)}
    if($s.Identifier -match '/ram/|/dimm/'){$rt=[math]::Round($s.Value)}
    if($s.Name -eq 'GPU Core' -and !$gt){$gt=[math]::Round($s.Value)}
   }
  }catch{$hasTemp=$false}
 }
 WriteState "$tag.sensors" @{cpu=$cpu;gpu=$gpu;ram=$ram;gpuTemp=$gt;cpuTemp=$ct;ramTemp=$rt;at=[datetime]::UtcNow.Ticks}
 Start-Sleep -Seconds 3
}
