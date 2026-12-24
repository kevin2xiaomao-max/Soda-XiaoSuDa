"""Run production agenda ordering and time labels with Swift Foundation, no store."""
from pathlib import Path
import tempfile,subprocess,shutil
root=Path(__file__).resolve().parents[1]
def program():
    agenda=(root/'App/AgendaTimeline.swift').read_text(encoding='utf8')
    support=(root/'App/Support.swift').read_text(encoding='utf8')
    dates=support[support.index('    var clockText:'):]
    dates=dates[:dates.index('\n    }',dates.index('var timeSuffix:'))+6]
    return 'import Foundation\nextension Date {\n'+dates+'\n}\n'+agenda[agenda.index('enum AgendaOrder'):agenda.index('struct AgendaLine')]+'''
let start = Calendar.current.startOfDay(for: Date())
let nine = Calendar.current.date(bySettingHour: 9, minute: 15, second: 0, of: start)!
let later = Calendar.current.date(byAdding: .hour, value: 1, to: nine)!
let rows: [Date?] = [nil, later, nine, start, nine]
let ordered = rows.sorted(by: AgendaOrder.earlier)
precondition(ordered == [start,nine,nine,later,nil])
precondition(!AgendaOrder.earlier(nine,nine))
precondition(AgendaOrder.label(nil) == "未定")
precondition(AgendaOrder.label(start) == "全天")
precondition(AgendaOrder.label(nine) == "09:15")
print("Agenda order and labels PASS")
'''
if __name__=='__main__':
    if not shutil.which('swift'):raise SystemExit('NOT RUN: Swift unavailable')
    with tempfile.TemporaryDirectory() as d:
        f=Path(d)/'Agenda.swift'; f.write_text(program(),encoding='utf8')
        subprocess.run(['swift',str(f)],check=True)
