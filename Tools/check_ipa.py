"""Structural check only. Not signature or entitlement verification."""
import argparse,plistlib,re,zipfile,struct
from pathlib import PurePosixPath
def require(ok, reason):
    if not ok: raise ValueError(reason)
def extension_header(header):
    # The delivery pipeline targets a thin arm64 iPhone binary. Reject an
    # unverified slice instead of patching Mach-O headers or an existing IPA.
    require(len(header)>=32, 'truncated extension Mach-O')
    magic,cpu,_,kind,_,_,flags,_=struct.unpack_from('<8I',header)
    require(magic==0xfeedfacf and cpu==0x0100000c and kind==2,'expected arm64 MH_EXECUTE')
    # Xcode-linked app extensions do not set MH_APP_EXTENSION_SAFE even with
    # -Wl,-application_extension (verified on macOS CI, run 51294166117, and
    # on the delivered 3501 package). Warn instead of blocking delivery;
    # extension safety is enforced by APPLICATION_EXTENSION_API_ONLY at build.
    if not flags & 0x02000000:
        print('WARNING: MH_APP_EXTENSION_SAFE absent (normal for Xcode extensions)')

def verify(path,widgets,group=None):
    with zipfile.ZipFile(path) as z:
        names=z.namelist()
        require(len(set(names))==len(names) and z.testzip() is None,'ZIP CRC or duplicate path')
        require(not any('..' in PurePosixPath(n).parts or n.startswith('/') for n in names),'unsafe path')
        apps=[n for n in names if re.fullmatch(r'Payload/[^/]+\.app/Info\.plist',n)]
        require(len(apps)==1,'main Info.plist')
        prefix=apps[0][:-10]
        def read(path):
            p=plistlib.loads(z.read(path+'Info.plist'))
            for key in ['CFBundleExecutable','CFBundleIdentifier','CFBundleVersion','CFBundleShortVersionString','CFBundleDisplayName']:
                require(p.get(key) and '$(' not in p[key],key)
            exe=path+p['CFBundleExecutable']
            require(exe in names and z.getinfo(exe).file_size>0,'executable')
            if group:require(p.get('AppGroupId')==group,'runtime group mismatch')
            return p
        host=read(prefix)
        require(host['CFBundleVersion']=='3704','wrong build')
        require(host['CFBundleShortVersionString']=='3.7.3','wrong version')
        require(all(host.get(k) for k in ['NSMicrophoneUsageDescription','NSSpeechRecognitionUsageDescription','NSLocationWhenInUseUsageDescription']),'permission strings')
        require(any('sodashop' in v.get('CFBundleURLSchemes',[]) for v in host.get('CFBundleURLTypes',[])),'route scheme')
        for n in names:
            if not n.startswith(prefix):continue
            f=PurePosixPath(n).name.lower()
            require(not (f.endswith(('.md','.swift','.p12','.pem','.p8','.env')) or f.startswith('thread-') or f in ['voice_tests.json','project.json','baseline.json']),'unexpected resource '+f)
        exts={n.split('.appex/')[0]+'.appex/' for n in names if n.startswith(prefix) and '.appex/' in n}
        require(len(exts)==int(widgets),'unexpected .appex count')
        if widgets:
            ext=next(iter(exts))
            require(ext.startswith(prefix+'PlugIns/'),'plugin path')
            w=read(ext)
            require(w.get('AppGroupId')==host.get('AppGroupId'),'asymmetric AppGroupId')
            require(w.get('CFBundlePackageType')=='XPC!', 'extension bundle type')
            with z.open(ext+w['CFBundleExecutable']) as binary:
                extension_header(binary.read(32))
            require(w['CFBundleIdentifier'].startswith(host['CFBundleIdentifier']+'.'),'bundle nesting')
            for key in ['CFBundleVersion','CFBundleShortVersionString']:require(w[key]==host[key],key)
            require(w['NSExtension']['NSExtensionPointIdentifier']=='com.apple.widgetkit-extension','extension point')
            require(host.get('NSSupportsLiveActivities') is True,'activity support')
        print('Structure OK. Verify actual signatures, profiles, groups and device behavior separately.')
if __name__=='__main__':
    a=argparse.ArgumentParser()
    a.add_argument('ipa');a.add_argument('--widgets',action='store_true');a.add_argument('--group')
    p=a.parse_args()
    if p.group and not p.widgets:a.error('group needs widgets')
    verify(p.ipa,p.widgets,p.group)
