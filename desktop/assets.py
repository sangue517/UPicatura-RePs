from pathlib import Path
import re
rc=Path('app.rc')
base=rc.read_text().split('110 RCDATA')[0]
paths=[Path('Shell.ps1')]
lines=[]
for folder in ['modules','wv','ui']:
 lines.append(f'CreateDirectoryW(L"{folder}",NULL);')
 paths.extend(sorted(p for p in Path(folder).iterdir() if p.is_file()))
for i,path in enumerate(paths,110):
 name=path.as_posix()
 assert re.fullmatch(r'[A-Za-z0-9._/-]+',name)
 lines.append(f'unpack({i},L"{name}");')
 base+=f'{i} RCDATA "{name}"\n'
rc.write_text(base)
Path('extras.h').write_text('\n'.join(lines)+'\n')
