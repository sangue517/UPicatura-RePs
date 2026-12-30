$ErrorActionPreference='Stop'
$root=Join-Path $env:LOCALAPPDATA 'U-picatura'
$file=Get-ChildItem -LiteralPath $root -Filter '*50-*.csv' -File | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (!$file) { throw 'Nessun CSV 1.0.0. Scegli un profilo, riavvia e attiva F9 completo.' }
Write-Host $file.Name
$data=@(Import-Csv -LiteralPath $file.FullName)
if (!$data.Count) { throw 'Nessuna misura. Attiva F9 completo.' }
if ($data.fg_detected -contains 'true') { throw 'Rilevata generazione di frame. Prova non valida.' }
$r=$data[-1]
Write-Host "Ultima finestra di $($r.window_s) secondi. FPS medi $($r.window_fps) - 1% low $($r.low1_fps)"
Write-Host "P99 $($r.p99_ms) ms - peggiore $($r.worst_ms) ms - frame oltre 20 ms $($r.over20_pct)%"
Write-Host "Ultimo campione GPU $($r.gpu_pct)% - thread $($r.thread_pct)% - risoluzione $($r.render) -> $($r.output)"
if ([double]$r.window_s -lt 59.9) { Write-Host 'Prova troppo breve. Tieni F9 aperto per almeno 65 secondi.' }
elseif ([double]$r.window_fps -lt 50) { Write-Host 'Media sotto 50 FPS.' }
elseif ([double]$r.worst_ms -gt 20 -or [double]$r.over20_pct -gt 0) { Write-Host 'Media almeno 50 FPS, con cali.' }
else { Write-Host 'Nessun frame oltre 20 ms rilevato nella finestra.' }
Write-Host 'La latenza di input non viene misurata da questi dati.'
