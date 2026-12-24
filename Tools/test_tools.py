from pathlib import Path
import tempfile,shutil,zipfile,plistlib,subprocess,sys,hashlib,json,unittest
from check_ipa import verify
from stage_widgets import stage
from Deploy import deploy,safe
import csv,struct
base=Path(__file__).resolve().parents[1]
class Checks(unittest.TestCase):
 def test_baseline(self):
    hashes=json.loads((base/'baseline.json').read_text(encoding='utf8'))
    self.assertEqual(len(hashes),118)
    with zipfile.ZipFile(base/'Baseline/Hotfix1.zip') as z:
        self.assertEqual(set(z.namelist()),set(hashes)|{'project.json'})
        for name,h in hashes.items():
            self.assertTrue((base/'App'/name).is_file(),name)
            self.assertEqual(hashlib.sha256(z.read(name)).hexdigest(),h,name)
 def test_release_config(self):
    pkg=(base/'Package.swift').read_text(encoding='utf8')
    self.assertIn('.executable(',pkg)
    self.assertIn('.executableTarget(',pkg)
    self.assertNotIn('.testTarget(',pkg)
    self.assertIn('path: "App"',pkg)
    self.assertFalse([p for p in (base/'App').rglob('*') if p.is_file() and p.suffix!='.swift'])
    self.assertEqual(sum(s.read_text(encoding='utf8').count('\n@main\n') for s in (base/'App').glob('*.swift')),1)
    cfg=(base/'xcross_project.yaml').read_text(encoding='utf8')
    self.assertNotIn('extensions:',cfg)
    self.assertNotIn('Fixtures',cfg)
    self.assertNotIn('Baseline',cfg)
    for path in ['Config/Info.plist','Config/Widget.plist']:
        info=plistlib.loads((base/path).read_bytes())
        self.assertEqual(info['CFBundleShortVersionString'],'3.7.4')
        self.assertEqual(info['CFBundleVersion'],'3705')
    plistlib.loads((base/'Config/PrivacyInfo.xcprivacy').read_bytes())
    image=(base/'Config/Soda.png').read_bytes()
    self.assertEqual(image[:8],b'\x89PNG\r\n\x1a\n')
    self.assertEqual(struct.unpack('>IIBB',image[16:26]),(1024,1024,8,2))
 def test_variants(self):
    with tempfile.TemporaryDirectory() as d:
        root=Path(d)
        for sub in ['App','Config','Extension']:shutil.copytree(base/sub,root/sub)
        for f in [base/'Package.swift',base/'xcross_project.yaml',*base.glob('*.bat')]:shutil.copy(f,root)
        with self.assertRaises(ValueError):stage(root,'not an authorized identifier')
        for group in [None,'group.com.example.test']:
            out=stage(root,group)
            self.assertTrue((out/'Config/WidgetEnabled').exists())
            self.assertIn('    - product: SodaWidgets',(out/'xcross_project.yaml').read_text(encoding='utf8'))
            manifest=(out/'Package.swift').read_text(encoding='utf8')
            self.assertIn('.library(name: "SodaWidgets", targets: ["SodaWidgets"])',manifest)
            self.assertIn('.target(name: "SodaWidgets", swiftSettings:',manifest)
            self.assertIn('"-application-extension"',manifest)
            self.assertIn('"-application_extension"',manifest)
            self.assertEqual((out/'Sources/SodaWidgets/SodaSurface.swift').read_bytes(),(root/'App/SodaSurface.swift').read_bytes())
            self.assertNotIn(r'\\(',(out/'Sources/SodaWidgets/SodaWidget.swift').read_text(encoding='utf8'))
            host=plistlib.loads((out/'Config/Info.plist').read_bytes())
            self.assertTrue(host['NSSupportsLiveActivities'])
            self.assertEqual(host.get('AppGroupId'),group)
            self.assertEqual(plistlib.loads((out/'Config/Widget.plist').read_bytes()).get('AppGroupId'),group)
            self.assertEqual(len(list(out.glob('Config/*.entitlements'))),2 if group else 0)
            for f in out.glob('Config/*.entitlements'):
                self.assertEqual(plistlib.loads(f.read_bytes())['com.apple.security.application-groups'],[group])
            with self.assertRaises(FileExistsError):stage(root,group)
        self.assertNotIn('NSSupportsLiveActivities',plistlib.loads((root/'Config/Info.plist').read_bytes()))
 def test_windows_order(self):
    for path in base.glob('*.bat'):
        script=path.read_text(encoding='utf8')
        self.assertLess(script.index('vcvars64.bat'),script.index(r'LOCALAPPDATA=D:\xcross-local'))
        self.assertLess(script.index('LOCALAPPDATA='),script.index('xcross swift '))
 def test_checklist(self):
    with (base/'Docs/04-QA.csv').open(encoding='utf-8-sig') as f: data=list(csv.reader(f))
    self.assertEqual([r[0] for r in data[1:]],['R35-%02d'%n for n in range(1,39)])
    self.assertEqual(len(json.loads((base/'Fixtures/voice_tests.json').read_bytes())),300)
 def test_network_guards_static(self):
    for filename in ['Reading','AIEntryParser','AIConfig','AIWallet','Assistant','WebSearch','Voice']:
        src=(base/('App/'+filename+'.swift')).read_text(encoding='utf8')
        self.assertIn('PrivateTransport.',src,filename)
    text=(base/'App/PrivateTransport.swift').read_text(encoding='utf8')
    for token in ['completionHandler(nil)','URLSessionConfiguration.ephemeral','== "https"','!Privacy.isHidden']:
        self.assertIn(token,text)
 def test_database_boundary_static(self):
    app=(base/'App/App.swift').read_text(encoding='utf8')
    self.assertIn('isStoredInMemoryOnly: false, groupContainer: .none',app)
    self.assertNotIn('isStoredInMemoryOnly: true',app)
    shared=(base/'App/SodaSurface.swift').read_text(encoding='utf8')
    widget=(base/'Extension/SodaWidget.swift').read_text(encoding='utf8')
    for term in ['import SwiftData','ModelContainer','LedgerEntry','guestName','customerName','phone','addressLine','amount:']:
        self.assertNotIn(term, shared+widget)
    self.assertEqual((base/'Shared/SodaSurface.swift').read_bytes(), (base/'App/SodaSurface.swift').read_bytes())
 def test_unsafe_paths(self):
    for path in ['C:/test','..','../X','a/../b','/a','a\\b','a/nul.txt','a/.git/x','a/b:ads','a/.','a/aux','a/abc.']:
        self.assertFalse(safe(path),path)
    self.assertTrue(safe('Soda 苏苏/App/App.swift'))
 def test_projects(self):
    with tempfile.TemporaryDirectory() as tmp:
        root=Path(tmp)
        for sub in ['App','Shared','Extension','Tools']:shutil.copytree(base/sub,root/sub)
        for name,flags in [('Core',[]),('WithWidgets',['--widgets','--group','group.com.example.test'])]:
            subprocess.run([sys.executable,str(root/'Tools/make_project.py'),'--bundle','com.example.test']+flags,check=True)
            p=root/name
            txt=(p/'Soda.xcodeproj/project.pbxproj').read_text(encoding='utf8')
            self.assertEqual(txt.count('isa = "PBXNativeTarget";'),1+int(bool(flags)))
            self.assertEqual('Embed App Extensions' in txt,bool(flags))
            for f in p.glob('*.plist'):plistlib.loads(f.read_bytes())
            archive=root/'synthetic.zip'
            with zipfile.ZipFile(archive,'w') as z:
                for label in (['Soda','SodaWidgets'] if flags else ['Soda']):
                    path='Payload/Soda.app/'+('PlugIns/SodaWidgets.appex/' if label!='Soda' else '')
                    info=plistlib.loads((p/(label+'.plist')).read_bytes())
                    info.update(CFBundleIdentifier='com.example.test'+('.widgets' if label!='Soda' else ''),CFBundleExecutable=label)
                    z.writestr(path+'Info.plist',plistlib.dumps(info))
                    # Minimal fixture to exercise the arm64 extension-header check. Never shipped.
                    z.writestr(path+label,struct.pack('<8I',0xfeedfacf,0x0100000c,0,2,0,0,0x02000000,0))
            verify(archive,bool(flags))
            with self.assertRaises(ValueError):verify(archive,not flags)
            if flags:
                with self.assertRaises(ValueError):verify(archive,True,'group.wrong')
            with zipfile.ZipFile(archive,'a') as z:z.writestr('Payload/Soda.app/thread-x.json','{}')
            with self.assertRaises(ValueError):verify(archive,bool(flags))
 def test_p1_static(self):
    profile=(base/'App/ProfileView.swift').read_text(encoding='utf8')
    self.assertIn('ForEach(ThemeMaterial.allCases)',profile)
    self.assertIn('materialRow(option)',profile)
    brief=(base/'App/BriefSync.swift').read_text(encoding='utf8')
    self.assertNotIn('@Query private',brief)
    ocr=(base/'App/AIImageOCR.swift').read_text(encoding='utf8')
    self.assertIn('downsampled(cgImage)',ocr)
    backup=(base/'App/BackupFile.swift').read_text(encoding='utf8')
    self.assertIn('presentBlocks',backup)
    self.assertIn('currentVersion = 7',backup)
    workflow=(base/'.github/workflows/r35-unsigned.yml').read_text(encoding='utf8')
    for token in ['test_tools.py','test_foundation.py','test_voice_host.py','run_sim_selfchecks.py']:
        self.assertIn(token,workflow)
if __name__=='__main__':unittest.main()
