@echo off
setlocal
title U picatura - Test 60
set "folder=%LOCALAPPDATA%\U-picatura"
if not exist "%folder%" mkdir "%folder%"
if not exist "%folder%" goto error
echo Chiudi il gioco prima di cambiare profilo. Riavvialo da Americas Launcher.
echo Profili 1-4 e 7 senza FG. Profili 7-9 con precaricamento esteso.
echo 1  Controllo - conserva le altre impostazioni
echo 2  GPU - DLSS Balanced, Ray Reconstruction off
echo 3  Citta - come GPU, distanza 80%%, pedoni 75%%, traffico 85%%
echo 4  Qualita - DLSS Quality, Ray Reconstruction off
echo 5  Ripristina impostazioni normali e interrompi i report
echo 6  Apri cartella dei report
echo 7  Smooth - DLSS Balanced, Reflex, FG disattivata
echo 8  Smooth 2x - stessi parametri, FG DLSS 2x richiesta
echo 9  Smooth F10 - scegli tu generatore e moltiplicatore in F10
choice /c 123456789 /n /m "Scelta: "
if errorlevel 255 goto error
if errorlevel 9 (set "mode=smoothmenu"& goto save)
if errorlevel 8 (set "mode=smooth2x"& goto save)
if errorlevel 7 (set "mode=smooth"& goto save)
if errorlevel 6 goto reports
if errorlevel 5 goto reset
if errorlevel 4 (set "mode=quality") else if errorlevel 3 (set "mode=city") else if errorlevel 2 (set "mode=gpu") else if errorlevel 1 (set "mode=base") else (exit /b)
:save
>"%folder%\test60.txt" echo %mode%
if errorlevel 1 goto error
echo Profilo %mode% selezionato. Usa F9 completo per registrare il CSV.
goto done
:reset
if exist "%folder%\test60.txt" del "%folder%\test60.txt"
if exist "%folder%\test60.txt" goto error
echo Ripristinato dal prossimo avvio.
goto done
:reports
start "" explorer.exe "%folder%"
exit /b
:error
echo Errore - verifica i permessi della cartella.
:done
pause
