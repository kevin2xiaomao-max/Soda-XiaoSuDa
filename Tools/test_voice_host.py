"""Windows Swift host, real corpus and assertions, value-only Customer adapter."""
from pathlib import Path
import subprocess,tempfile
root=Path(__file__).resolve().parents[1]
def src(file,left='',right=None):
    text=(root/'App'/(file+'.swift')).read_text(encoding='utf8')
    start=text.index(left)
    return text[start:text.index(right,start) if right else None]+'\n'
code='import Foundation\ntypealias PersistentIdentifier = UUID\n'
code+='struct Customer { let name:String\n'+src('Models','private var nameParts:', '\n}\n')+'}\n'
code+=src('Support','enum AppLocale','extension Date')+src('Support','extension Double')
code+=src('AIView','struct AICard:', 'private struct ShopAnswer:')
code+=src('AIEntryParser','enum AIGap:', 'enum AIEntryOutcome')
code+=src('AIEntryParser','enum AIEntryService','private struct Failure')
code+=src('AIEntryParser','static func items(fromContent','// MARK: 提示词')+'}\n'
tests=src('VoiceTests').replace('Bundle.main.url(forResource: "voice_tests", withExtension: "json")','Optional(URL(fileURLWithPath:"Fixtures/voice_tests.json"))')
code+=tests+'\nVoiceTestRunner.run()\n'
with tempfile.TemporaryDirectory() as d:
    f=Path(d)/'main.swift'
    f.write_text(code,encoding='utf8')
    exe=f.with_suffix('.exe')
    subprocess.run(['swiftc',str(f),'-o',str(exe)],check=True)
    out=subprocess.check_output([str(exe)],cwd=root).decode('utf8')
    print(out)
    if '全部通过 300' not in out or '自检失败' in out: raise SystemExit(1)
