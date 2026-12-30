@echo off
setlocal
set "dest=%LOCALAPPDATA%\AmericasLauncher\sources\custom\target\release"
if not "%~1"=="" set "dest=%~1"
if not exist "%dest%\vodka.exe" (
  echo Runner non trovato in "%dest%". Compila il runner custom prima.
  echo Se hai spostato la cartella, trascina la cartella release su questo file.
  pause
  exit /b 1
)
echo Chiudi gioco e Americas Launcher. Destinazione:
echo "%dest%"
echo Verifica e installa D3D12, DLSS e Streamline. Nessun MFG Unlocker.
choice /c SN /m "Procedere"
if errorlevel 2 exit /b 1
powershell.exe -NoProfile -File "%~dp0Prepara4070.ps1" -Release "%dest%"
if errorlevel 1 (
  echo Installazione incompleta. Conserva il messaggio di errore.
  pause
  exit /b 1
)
echo Runtime verificati. Ora scegli 1.
call "%~dp0Test60.cmd"
