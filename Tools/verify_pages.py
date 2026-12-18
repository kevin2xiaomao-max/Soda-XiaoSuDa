"""Offline verification of iOS ARM64 code pages, CMS integrity and profiles. No Apple trust evaluation."""
from pathlib import Path
import hashlib, plistlib, struct, subprocess, tempfile, zipfile, sys, datetime
def require(ok,reason):
    if not ok: raise ValueError(reason)
def cms(blob,content=None):
    with tempfile.TemporaryDirectory() as d:
        path=Path(d)/'signature.der'
        path.write_bytes(blob)
        cmd=[r'C:\Program Files\Git\usr\bin\openssl.exe','cms','-verify','-binary','-inform','DER','-in',str(path),'-noverify']
        if content is not None:
            data=Path(d)/'cd'
            data.write_bytes(content)
            cmd+=['-content',str(data)]
        return subprocess.check_output(cmd)
def verify(z,prefix):
    read=lambda name:z.read(prefix+name)
    info=plistlib.loads(read('Info.plist'))
    exe=read(info['CFBundleExecutable'])
    require(struct.unpack_from('<II',exe)==(0xfeedfacf,0x100000c),'arm64')
    pos=32
    for _ in range(struct.unpack_from('<I',exe,16)[0]):
        kind,size=struct.unpack_from('<II',exe,pos)
        if kind==0x1d: break
        pos+=size
    else: raise ValueError('missing LC_CODE_SIGNATURE')
    off,length=struct.unpack_from('<II',exe,pos+8)
    sig=exe[off:off+length]
    slots={}
    for i in range(struct.unpack_from('>I',sig,8)[0]):
        kind,idx=struct.unpack_from('>II',sig,12+i*8)
        slots[kind]=sig[idx:idx+struct.unpack_from('>I',sig,idx+4)[0]]
    cd=slots[0]
    start,ident,special,n,limit=struct.unpack_from('>IIIII',cd,16)
    width,typ,platform,bits=cd[36:40]
    page=1<<bits
    require(limit==off and n==(limit+page-1)//page and typ==2 and width==32,'CodeDirectory layout')
    def check(index,data):
        i=start+index*width
        require(hashlib.sha256(data).digest()==cd[i:i+width],'slot '+str(index))
    for i in range(n): check(i,exe[i*page:min(limit,(i+1)*page)])
    check(-1,read('Info.plist'))
    check(-3,read('_CodeSignature/CodeResources'))
    check(-5,slots[5])
    require(cms(slots[65536][8:],cd)==cd,'CMS')
    ent=plistlib.loads(slots[5][8:])
    profile=plistlib.loads(cms(read('embedded.mobileprovision')))
    app=info['CFBundleIdentifier']
    team=profile['TeamIdentifier'][0]
    require(cd[ident:].split(b'\0')[0].decode()==app,'CD identifier')
    require(ent['application-identifier']==team+'.'+app==profile['Entitlements']['application-identifier'],'identity')
    require(profile['ExpirationDate']>datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None),'expired')
    print(app,info['CFBundleShortVersionString'],info['CFBundleVersion'],'pages',n,'CMS integrity OK, profile expiry UTC',profile['ExpirationDate'],'debug',ent.get('get-task-allow'),'groups',bool(ent.get('com.apple.security.application-groups')))
with zipfile.ZipFile(sys.argv[1]) as z:
    for f in z.namelist():
        if f.endswith(('.app/Info.plist','.appex/Info.plist')): verify(z,f[:-10])
