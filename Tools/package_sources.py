"""Create reproducible source and delta archives with a new internal manifest."""
from pathlib import Path
import zipfile,hashlib
root=Path(__file__).resolve().parents[1]
dest=root/'Delivery'
dest.mkdir(exist_ok=True)
def sha(data): return hashlib.sha256(data).hexdigest()
old={name:digest for digest,name in (line.split('  ',1) for line in (root/'SHA256SUMS.txt').read_text(encoding='utf8').splitlines())}
names=set(old)
for d in ['Tools','Docs','App','Shared','Extension']:
    names.update(p.relative_to(root).as_posix() for p in (root/d).rglob('*') if p.is_file() and p.suffix in ['.py','.ps1','.md','.csv','.txt','.swift'])
data={n:(root/n).read_bytes() for n in sorted(names)}
def write(label,items):
    sums=''.join(sha(b)+'  '+n+'\n' for n,b in items.items())
    path=dest/('Soda-R3.9.1-'+label+'-3902.zip')
    with zipfile.ZipFile(path,'x',compression=zipfile.ZIP_DEFLATED) as z:
        for n,b in [*items.items(),('SHA256SUMS.txt',sums.encode())]:
            info=zipfile.ZipInfo(n,(2026,12,25,0,0,0))
            z.writestr(info,b,compress_type=zipfile.ZIP_DEFLATED)
    with zipfile.ZipFile(path) as z:
        assert z.testzip() is None
        assert all(z.read(n)==b for n,b in items.items())
    print(label,len(items),sha(path.read_bytes()))
write('Source',data)
write('Delta',{n:b for n,b in data.items() if sha(b)!=old.get(n)})
