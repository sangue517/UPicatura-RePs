@echo off
setlocal
title U picatura 1.0.0 - Series S
set "folder=%LOCALAPPDATA%\U-picatura"
if not exist "%folder%" mkdir "%folder%"
if not exist "%folder%" goto error
echo Chiudi il gioco prima di cambiare profilo. Frame Generation sempre OFF.
echo 1  Inizio - 1080p DLSS Balanced, Reflex Boost
echo 2  GPU - stessa scena, DLSS Performance
echo 3  CPU - DLSS Balanced, meno traffico e dettaglio, invio parallelo
echo 4  Coda corta - profilo 1 con una sola presentazione in volo
echo 5  Manuale - impostazioni del launcher e F10, FG sempre off
echo 6  Apri cartella CSV
echo 7  Leggi l'ultimo test
choice /c 1234567 /n /m "Scelta: "
if errorlevel 255 goto error
if errorlevel 7 goto check
if errorlevel 6 goto reports
if errorlevel 5 (set "mode=manual50") else if errorlevel 4 (set "mode=queue50") else if errorlevel 3 (set "mode=cpu50") else if errorlevel 2 (set "mode=gpu50") else if errorlevel 1 (set "mode=start50") else (exit /b)
>"%folder%\v1.txt" echo %mode%
if errorlevel 1 goto error
echo Selezionato %mode%. Riavvia il runner 1.0.0 e usa F9 completo.
goto done
:reports
start "" explorer.exe "%folder%"
exit /b
:check
powershell.exe -NoProfile -File "%~dp0Report50.ps1"
goto done
:error
echo Verifica i permessi della cartella.
:done
pause
