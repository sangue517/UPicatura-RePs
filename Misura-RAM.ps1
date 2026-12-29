param([int]$ProcessId = 0)
$ErrorActionPreference = 'Stop'
if (!$ProcessId) {
    $items = @(Get-Process -Name vodka -ErrorAction SilentlyContinue)
    if ($items.Count -ne 1) { throw 'Avvia un solo runner vodka.exe oppure specifica -ProcessId.' }
    $ProcessId = $items[0].Id
}
$runner = Get-Process -Id $ProcessId
$file = Join-Path $env:TEMP ("u-picatura-{0:yyyyMMdd-HHmmss}.csv" -f (Get-Date))
Write-Host "CSV $file - Ctrl+C per terminare"
$peak = 0
while (!$runner.HasExited) {
    $runner.Refresh()
    $ws = $runner.WorkingSet64
    $peak = [Math]::Max([long]$peak, [long]$ws)
    $row = [pscustomobject]@{
        Ora = (Get-Date).ToString('o')
        PID = $ProcessId
        RAM_MiB = [math]::Round($ws / 1MB, 1)
        PiccoCampionato_MiB = [math]::Round($peak / 1MB, 1)
        PrivatiCommit_MiB = [math]::Round($runner.PrivateMemorySize64 / 1MB, 1)
        Oltre12GB = ($ws -gt 12000000000)
    }
    $row | Export-Csv -NoTypeInformation -Append -Path $file
    Write-Host "RAM $($row.RAM_MiB) MiB - picco $($row.PiccoCampionato_MiB) MiB - oltre 12 GB $($row.Oltre12GB)"
    Start-Sleep -Seconds 1
}
