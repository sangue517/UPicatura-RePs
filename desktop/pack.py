from pathlib import Path
import zipfile,hashlib,sys
root=Path(sys.argv[1])
with zipfile.ZipFile('Runner.zip','w',zipfile.ZIP_DEFLATED,compresslevel=5) as z:
 for f in sorted(root.rglob('*')):
  if not f.is_file():continue
  name=f.relative_to(root).as_posix()
  if name in {'DEMOTEST.txt','GUIDA4070.txt','Installa4070.cmd','Misura-RAM.ps1','Prepara4070.ps1','Report50.ps1','TEST60.txt','Test60.cmd'}:continue
  if name.split('/')[0] in ['desktop','target','.git','.github','.agents']:continue
  data=f.read_bytes()
  if name=='apps/larp/build.rs':
   orig=b'if std::env::var("CARGO_CFG_TARGET_ENV")'
   assert data.count(orig)==1
   data=data.replace(orig,b'println!("cargo:rerun-if-env-changed=PICATURA_SYSTEM_DX");\n    if std::env::var_os("PICATURA_SYSTEM_DX").is_none() && std::env::var("CARGO_CFG_TARGET_ENV")')
  if name=='CREDITI.txt':
   data+=b'\nU picatura Desktop: il 30 dicembre 2026 e stata aggiunta in apps/larp/build.rs la compilazione opzionale senza export Agility per provare DirectX di Windows. Launcher indipendente. Riferimento tecnico: https://github.com/isaac-btw/AmericasLauncher (b46cf82).\n'
  z.writestr(name,data)
print(hashlib.sha256(Path('Runner.zip').read_bytes()).hexdigest())
