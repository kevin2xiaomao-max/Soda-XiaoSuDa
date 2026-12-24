"""Run production state/gesture math with the Swift toolchain, without SwiftUI or storage."""
from pathlib import Path
import subprocess, tempfile, shutil, sys
root = Path(__file__).resolve().parents[1]
def part(file, start, end):
    code=(root/'App'/(file+'.swift')).read_text(encoding='utf8')
    a=code.index(start)
    return code[a:code.index(end,a)]
def source():
    return ('import Foundation\n'
        +part('Limber','enum LimberStyle:', '    var selection:')+'}\n'
        +part('Limber','enum LimberDrag', 'extension LimberStyle')
        +part('Limber','struct LimberScrub', '/// Only the spinner')
        +part('AIFeedback','enum SodaOperationPhase','struct AIProcessingRow')
        + '''
for raw in ["lively","natural","bad"] {
    for flags in 0..<8 {
        let result = LimberStyle.resolve(raw, simple: flags & 1 != 0, reduced: flags & 2 != 0, saving: flags & 4 != 0)
        let expected: LimberStyle = flags != 0 ? .simple : (raw == "lively" ? .lively : .natural)
        precondition(result == expected)
    }
}
precondition(LimberDrag.rejected(dx: 20, dy: 24, closing: false))
precondition(!LimberDrag.rejected(dx: -30, dy: 5, closing: true))
precondition(!LimberDrag.opens(closing: false, dx: 150, projection: 150, width: 300))
precondition(LimberDrag.opens(closing: true, dx: -150, projection: -150, width: 300))
precondition(!LimberDrag.opens(closing: true, dx: -185, projection: -210, width: 300))
precondition(LimberDrag.opens(closing: false, dx: 120, projection: 300, width: 300))
precondition(!LimberDrag.opens(closing: false, dx: 31, projection: 900, width: 300))
precondition(LimberDrag.normalized(-400, remaining: -100) == 4)
precondition(LimberDrag.normalized(5000, remaining: 1) == 0)
precondition(LimberDrag.normalized(-5000, remaining: 30) == -4)
precondition(LimberDrag.normalized(5000, remaining: 30) == 8)
var gesture = LimberScrub()
for (x,i) in [(50,0),(108,0),(114,1),(92,1),(86,0),(700,6)] {
    gesture.track(dx: 20, dy: 0, x: CGFloat(x), width: 700, count: 7)
    precondition(gesture.index == i)
}
var cancelled = LimberScrub()
cancelled.track(dx: 3, dy: 18, x: 0, width: 330, count: 7)
cancelled.track(dx: 90, dy: 18, x: 90, width: 330, count: 7)
precondition(cancelled.rejected && cancelled.index == nil)
precondition(SodaOperationPhase.idle.canStart && SodaOperationPhase.failed.canStart)
precondition(!SodaOperationPhase.working.canStart && !SodaOperationPhase.succeeded.canStart)
print("Limber policy checks passed")
''')
if __name__=='__main__':
    swift=shutil.which('swift')
    if not swift: sys.exit('NOT RUN: swift unavailable')
    with tempfile.TemporaryDirectory() as tmp:
        p=Path(tmp)/'main.swift'
        p.write_text(source(),encoding='utf8')
        subprocess.run([swift,str(p)],check=True)
