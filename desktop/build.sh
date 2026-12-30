set -eu
python3 assets.py
zig rc /fo app.res app.rc
zig cc -target x86_64-windows-gnu -Os -Wl,--subsystem,windows -o UPicatura.exe main.c app.res -lshell32 -luser32
