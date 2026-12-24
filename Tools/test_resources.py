"""Audit only the resources of a freshly built Soda IPA, without printing secrets."""
import sys, zipfile, plistlib, re, struct
from pathlib import Path
base=Path(__file__).resolve().parents[1]
with zipfile.ZipFile(sys.argv[1]) as z:
    main='Payload/Soda.app/'
    p=plistlib.loads(z.read(main+'Info.plist'))
    assert p['CFBundleVersion']=='3705' and p['CFBundleShortVersionString']=='3.7.4'
    for k in ('NSLocationWhenInUseUsageDescription','NSMicrophoneUsageDescription','NSSpeechRecognitionUsageDescription'):
        assert p[k].strip()
    iconName=p.get('CFBundleIconFile') or p['CFBundleIcons']['CFBundlePrimaryIcon']['CFBundleIconFiles'][0]
    if not iconName.endswith('.png'): iconName+='.png'
    assert iconName in ('Soda.png','AppIcon.png')
    icon=z.read(main+iconName)
    assert icon==(base/'Config/Soda.png').read_bytes()
    assert struct.unpack('>II',icon[16:24])==(1024,1024)
    assert plistlib.loads(z.read(main+'PrivacyInfo.xcprivacy'))==plistlib.loads((base/'Config/PrivacyInfo.xcprivacy').read_bytes())
    for n in z.namelist():
        if n.endswith('/'): continue
        assert n.startswith(main),n
        sub=n[len(main):]
        ext=sub.startswith('PlugIns/')
        if ext:
            assert re.match(r'^PlugIns/[^/]+\.appex/',sub)
            sub=sub.split('/',2)[2]
        allowed=['Info.plist','PkgInfo','PrivacyInfo.xcprivacy','_CodeSignature/CodeResources','embedded.mobileprovision']
        allowed+=['SodaWidgets'] if ext else ['Soda',iconName]
        assert sub in allowed,n
        if sub!='embedded.mobileprovision':
            data=z.read(n)
            assert not re.search(rb'-----BEGIN (?:RSA |EC )?PRIVATE KEY-----|sk-[A-Za-z0-9_-]{25,}|voice_tests\.json',data),n
        print(n,z.getinfo(n).file_size)
    print('PASS resource allowlist, icon 1024, usage descriptions, privacy manifest, credential pattern scan')
