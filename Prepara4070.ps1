param([Parameter(Mandatory=$true)][string]$Release)
$ErrorActionPreference='Stop'
if (Get-Process -Name vodka -ErrorAction SilentlyContinue) { throw 'Chiudi vodka.exe prima di continuare.' }
if (!(Test-Path -LiteralPath (Join-Path $Release 'vodka.exe') -PathType Leaf)) { throw 'Runner assente.' }
$backup = Join-Path $env:LOCALAPPDATA ('U-picatura\backup-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $backup | Out-Null
Write-Host "Backup runtime precedenti: $backup"
foreach ($folder in 'D3D12','dlss','streamline') {
    $old = Join-Path $Release $folder
    if (Test-Path -LiteralPath $old) {
        Copy-Item -LiteralPath $old -Destination $backup -Recurse -Force
    }
}
& (Join-Path $PSScriptRoot 'scripts\get-runtimes.ps1') -Destination $Release -Components @('D3D12','DLSS','Streamline')
