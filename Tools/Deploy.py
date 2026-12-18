"""Check a Soda source zip, then install a fresh copy. No shell, network or overwrites."""
import argparse, hashlib, os, re, shutil, stat, tempfile, zipfile
from pathlib import Path
PROJECT = Path.home()/'Documents'/'ChatGPT'/'Soda 苏苏'
REQUIRED = {'AGENTS.md','README.md','Package.swift','xcross_project.yaml','Docs/04-QA.csv',
            'Docs/05-Status.md','App/App.swift','Tools/Windows.ps1','Baseline/Hotfix1.zip','baseline.json'}
def locate(dst):
    files = {p.resolve() for d in (Path.home()/'Downloads',dst,Path.cwd()) if d.is_dir()
             for p in d.glob('Soda-R3.5-Windows-Source*.zip') if p.is_file()}
    if len(files)!=1:
        raise ValueError('Supply --archive with the exact source zip path.')
    return files.pop()

def safe(name):
    return all(part and part not in ('.','..') and not part.endswith((' ','.'))
               and not re.search(r'[\\:*?"<>|\x00-\x1f]',part)
               and not re.fullmatch(r'(?i)(\.git|con|prn|aux|nul|com[1-9]|lpt[1-9])(\..*)?',part)
               for part in name.split('/'))

def deploy(src,dst,expected=None):
    digest = hashlib.sha256(src.read_bytes()).hexdigest()
    if expected and digest != expected.lower():
        raise ValueError("Wrong source zip SHA256.")
    if dst.is_symlink() or getattr(dst,'is_junction',lambda:False)():
        raise ValueError("Destination cannot be a link.")
    with zipfile.ZipFile(src) as z:
        names=z.namelist()
        if (len(names)>500 or not REQUIRED.issubset(names) or 'SHA256SUMS.txt' not in names
            or len({n.casefold() for n in names})!=len(names) or not all(map(safe,names))
            or any(stat.S_ISLNK(i.external_attr >> 16) for i in z.infolist())
            or sum(i.file_size for i in z.infolist())>64*1024*1024):
            raise ValueError('Invalid files in source package.')
        lines=z.read('SHA256SUMS.txt').decode('utf-8').splitlines()
        manifest={n:h for h,n in (l.split('  ',1) for l in lines)}
        if len(lines)!=len(manifest) or set(manifest)!=set(names)-{'SHA256SUMS.txt'}:
            raise ValueError('Source package index mismatch.')
        dst.parent.mkdir(parents=True,exist_ok=True)
        with tempfile.TemporaryDirectory(prefix='soda-check-',dir=dst.parent) as tmp:
            work=Path(tmp)
            for n in names:
                data=z.read(n)
                if n in manifest and hashlib.sha256(data).hexdigest()!=manifest[n]:
                    raise ValueError('Checksum mismatch: '+n)
                p=work/n
                p.parent.mkdir(parents=True,exist_ok=True)
                with p.open('xb') as f: f.write(data)
            dst.mkdir(exist_ok=True)
            existing={p.name.casefold() for p in dst.iterdir()}
            conflict=existing & {p.name.casefold() for p in work.iterdir()}
            if conflict:
                raise FileExistsError('Existing names, nothing copied: '+', '.join(sorted(conflict)))
            for n in names:
                p=dst/n
                if p.parent!=dst and not p.parent.exists(): p.parent.mkdir(parents=True)
                if p.parent.resolve()!=dst.resolve()/Path(n).parent: raise ValueError("Unsafe parent")
                with (work/n).open('rb') as source,p.open('xb') as target: shutil.copyfileobj(source,target)
    return digest

if __name__=='__main__':
    a=argparse.ArgumentParser(description=__doc__)
    a.add_argument('--archive',type=Path)
    a.add_argument('--destination',type=Path,default=PROJECT)
    a.add_argument('--sha256')
    args=a.parse_args()
    src=args.archive or locate(args.destination)
    print('Source ZIP SHA256:',deploy(src,args.destination,args.sha256))
    print('Project:',args.destination)
