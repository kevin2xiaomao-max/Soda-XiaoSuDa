"""Compile actual Foundation-only portions on Windows. No database, network or device."""
from pathlib import Path
import tempfile, subprocess
root = Path(__file__).resolve().parents[1]
def part(file, start, end):
    text = (root/'App'/(file+'.swift')).read_text(encoding='utf8')
    i = text.index(start)
    return text[i:text.index(end,i)]+'\n'
code = 'import Foundation\nenum Soda { static let name="Soda" }\n'
code += part('BackupFile','struct BackupSnapshot','static func writeFile')
code += part('BackupFile','static func snapshot','@MainActor')
code += part('BackupFile','private static func validate','@MainActor')
code += part('BackupFile','private static func rows','\n}\n')+'}\n'
code += part('SodaSurface','struct SodaCounts','enum SodaSurfaceStore')
code += 'enum PrivateTransport {\n'+part('PrivateTransport','static func allowed','@MainActor')+part('PrivateTransport','static func redact','@MainActor')+'}\n'
# Windows Foundation has no CoreFoundation module. Compare JSON boolean class.
code = code.replace('CFGetTypeID(number) != CFBooleanGetTypeID()', 'type(of: number) != type(of: NSNumber(value: true))')
import re
for model_file in ('Models','ToolExpiry'):
    source=(root/'App'/(model_file+'.swift')).read_text(encoding='utf8')
    for decl in re.findall(r'(?ms)^@Model\n(final class .*?^    init\(.*?^    \})',source):
        code+=re.sub(r'(?m)^    @Relationship.*$','',decl)+'\n}\n'
code+='extension LedgerEntry {\n'+part('Models','var isCost:', '\n}\n')+'}\n'
code+=part('Business','enum Business {','static func monthTitle')+part('Business','struct Summary {','static func channelTotals')+'}\n'
code+='enum Backup {\n'+part('Business','static func json(', '\n}\n')+'}\n'
code+=part('Trend','struct TrendPoint:', 'struct SplitMoney')
code+=part('Business','enum WeekMath','static func days(')+'}\n'
code+=part('BusinessMonthCard','enum ReportPeriod:', '\n}\n')+'}\n'
code+=part('BusinessMonthCard','struct ReportBucket:', '\n}\n')+'}\n'
code+='enum AIEntryService { '+part('AIEntryParser','static let maxAmount:', '\n')+' }\n'
code+=(root/'App/ShopScenario.swift').read_text(encoding='utf8')+'\n'
code+='struct ProfitProbe { let calendar: Calendar, scopedEntries: [LedgerEntry], sinceEpoch: Double\n'
code+=part('BusinessView','private var sinceDate:', '\n    }')+'}\n'
code+=part('BusinessView','private var profitEntries:', 'private var profitSummary')+'var profitSummary: Business.Summary { Business.summary(of: profitEntries) }\n}\n'
code += r"""
var checks = 0
func check(_ ok: Bool, _ label: String) {
    if !ok { fatalError(label) }
    checks += 1
}
let blocks = ["entries","customers","todos","memos","recurringRules","deliveries","expiries","assistantReminders","countdowns"]
let entry: [String:Any] = ["amount":20,"date":"2024-02-29T12:00:00Z","customerID":"a","settled":false,"recurringKey":"test"]
let customer = ["uid":"a","name":"Test"]
var backup: [String:Any] = ["version":7,"entries":[entry],"customers":[customer]]
for key in blocks.dropFirst(2) { backup[key] = [String]() }
func parse(_ input: [String:Any]) -> BackupSnapshot? {
    try? BackupFile.snapshot(from: JSONSerialization.data(withJSONObject:input))
}
check(parse(backup) == nil,"v7 counts required")
let counts = Dictionary(uniqueKeysWithValues: blocks.map { ($0,($0=="entries" || $0=="customers") ? 1 : 0) })
backup["counts"] = counts
check(parse(backup)?.entries.first?.recurringKey == "test","v7")
for key in blocks {
    var broken = backup
    broken[key] = nil
    check(parse(broken) == nil,"missing "+key)
    broken = backup
    broken["counts"] = counts.merging([key:42]) { _,n in n }
    check(parse(broken) == nil,"wrong count "+key)
}
for version in 1...5 { check(parse(["version":version,"customers":[customer]]) != nil,"legacy") }
// P1-01: legacy missing blocks are preserved, not empty; v6 seven blocks ok, aux nil
let legacySnap = parse(["version":5,"customers":[customer]])
check(legacySnap?.presentBlocks == ["customers"] && legacySnap?.assistantReminders == nil && legacySnap?.countdowns == nil,"legacy preserved semantics")
var v6: [String:Any] = ["version":6,"entries":[entry],"customers":[customer]]
for key in ["todos","memos","recurringRules","deliveries","expiries"] { v6[key] = [String]() }
check(parse(v6)?.assistantReminders == nil,"v6 aux preserved")
var v6missing = v6; v6missing["expiries"] = nil
check(parse(v6missing) == nil,"v6 missing block rejects")
let reminderRow: [String:Any] = ["id":"11111111-1111-1111-1111-111111111111","title":"R","fireAt":"2026-03-14T09:41:00Z"]
var dupAux = backup
dupAux["assistantReminders"] = [reminderRow, reminderRow]
var dupCounts = counts; dupCounts["assistantReminders"] = 2
dupAux["counts"] = dupCounts
check(parse(dupAux) == nil,"duplicate reminder id rejects")
var duplicate = backup
duplicate["counts"] = counts.merging(["customers":2]) { _,n in n }
duplicate["customers"] = [customer,customer]
check(parse(duplicate) == nil,"duplicate")
for patch: [String:Any] in [["customerID":"missing"],["amount":false],["amount":-1],["date":"bad"],["amount":"NaN"]] {
    var broken = backup
    broken["entries"] = [entry.merging(patch) { _,v in v }]
    check(parse(broken) == nil,"bad entry")
}
for route in SodaRoute.allCases { check(SodaRoute(url:route.url!) == route,"route") }
for bad in ["entry?save=1","entry/","delete","user@today","todos#x"] {
    check(SodaRoute(url:URL(string:"sodashop://"+bad)!) == nil,"bad route")
}
let now = Date(timeIntervalSince1970:43200)
let sample = SodaCounts(schema:1,capturedAt:now,expiresAt:now.addingTimeInterval(3600),todayTasks:0,overdueTasks:0,pendingDeliveries:0)
check(sample.usable(at:now),"zero")
for delta in [-1.0,3600,3601] { check(!sample.usable(at:now.addingTimeInterval(delta)),"expiry") }
for bad in ["http://test.invalid","https://a:b@test.invalid","https://test.invalid/?x","https://test.invalid/#x"] {
    check(!PrivateTransport.allowed(URL(string:bad)!), "endpoint")
}
let tokens = ["TestName","13800000000","sk-abcdef","x@sample.org","测试路12号"]
let clean = PrivateTransport.redact(tokens.joined(separator:"，"),words:["TestName"])
for token in tokens { check(!clean.contains(token),"leak "+token) }
let person = Customer(name:"Test",uid:"uid-test")
let rows = [
    LedgerEntry(amount:100,isExpense:false,category:"货款",date:now),
    LedgerEntry(amount:20,isExpense:false,category:"货款",date:now,isSettled:false,customer:person,recurringKey:"key-1"),
    LedgerEntry(amount:35,isExpense:true,category:"进货",date:now),
    LedgerEntry(amount:5,isExpense:true,category:"其他",date:now,nature:"经营")
]
let report = Business.summary(of:rows)
check(report.income==100 && report.grossProfit==65 && report.net==60,"gross/net")
let points=TrendMath.points(entries:rows,months:6,anchor:now)
check(points.last?.amount==100 && points.count==6 && points.dropLast().allSatisfy{$0.amount==0},"cross-year trend")
let exported=Backup.json(entries:rows,customers:[person],todos:[TodoItem(title:"Task")],
    memos:[Memo(title:"Memo")],rules:[RecurringRule(title:"Rule",amount:20)],
    deliveries:[Delivery(guestName:"Test")],expiries:[ExpiryItem(name:"Test",expiresAt:now)],
    assistantReminders:[BackupSnapshot.ReminderRow(id:"11111111-1111-1111-1111-111111111111",title:"R",fireAt:now,createdAt:now)],
    countdowns:[BackupSnapshot.CountdownRow(id:"22222222-2222-2222-2222-222222222222",title:"C",date:now,repeatYearly:true,remind:false)])!
let snapshot=try BackupFile.snapshot(from: Data(exported.utf8))
let blockCounts: [Int] = [snapshot.customers.count,snapshot.entries.count,snapshot.todos.count,snapshot.memos.count,snapshot.rules.count,snapshot.deliveries.count,snapshot.expiries.count,snapshot.assistantReminders?.count ?? -1,snapshot.countdowns?.count ?? -1]
check(blockCounts==[1,4,1,1,1,1,1,1,1],"nine blocks")
let debt=snapshot.entries[1]
check(debt.customerID==snapshot.customers[0].uid && debt.customerID=="uid-test" && debt.recurringKey=="key-1" && !debt.isSettled && debt.amount==20,"debt")
print("PASS",checks,"Foundation checks")
var cal=Calendar(identifier:.gregorian)
cal.timeZone=TimeZone(identifier:"Asia/Shanghai")!
let leap=cal.date(from:DateComponents(year:2024,month:2,day:29))!
let prev=cal.date(from:DateComponents(year:2023,month:12,day:31))!
for r in rows { r.date=leap }
let prior=LedgerEntry(amount:88,isExpense:false,category:"货款",date:leap.addingTimeInterval(-1))
let withPrior=rows+[prior]
let active=ProfitProbe(calendar:cal,scopedEntries:withPrior,sinceEpoch:leap.timeIntervalSince1970+54000).profitSummary
check(active.income==100 && active.grossProfit==65 && active.net==60,"midnight cutoff")
check(ProfitProbe(calendar:cal,scopedEntries:withPrior,sinceEpoch:0).profitSummary.income==188,"disabled")
print("R35-15 income=100 outstanding=20 gross=65 net=60 trend=100 cutoff=PASS")
for (period,days) in [(ReportPeriod.today,1),(.week,7),(.month,29),(.custom,61)] {
    let interval=period.interval(anchor:leap,first:prev,last:leap,calendar:cal)
    check(interval.contains(leap) && !interval.contains(interval.upperBound) && cal.dateComponents([.day],from:interval.lowerBound,to:interval.upperBound).day==days,period.rawValue)
}
let reversed=ReportPeriod.custom.interval(anchor:leap,first:leap,last:prev,calendar:cal)
check(reversed.contains(prev) && reversed.contains(leap) && !reversed.contains(reversed.upperBound),"reverse range")
let parts36 = ReportBucket.build(rows,range:ReportPeriod.today.interval(anchor:leap,first:leap,last:leap,calendar:cal),calendar:cal)
check(parts36.count==8 && parts36.map(\.total).reduce(0,+)==100,"eight settled buckets")
let a36 = ShopScenario(dailyMinor:50000,days:30,marginBps:3000)!
let b36 = ShopScenario(dailyMinor:55000,days:30,marginBps:3000)!
check(a36.gross==450000 && b36.gross==495000 && b36.gross-a36.gross==45000,"gross difference")
check(ShopScenario(dailyMinor:1,days:1,marginBps:5000)?.gross==1,"half-cent")
check(ShopScenario(dailyMinor:1,days:31,marginBps:0)?.gross==0,"zero rate")
check(ShopScenario(dailyMinor:ShopScenario.maximumMinor,days:31,marginBps:10000)?.gross==ShopScenario.maximumMinor*31,"max")
check(ShopScenario(dailyMinor:ShopScenario.maximumMinor+1,days:31,marginBps:10000)==nil,"too large")
for n in [0,32] {check(ShopScenario(dailyMinor:1,days:n,marginBps:100)==nil,"invalid days")}
for n:Int64 in [-1,10001] {check(ShopScenario(dailyMinor:1,days:1,marginBps:n)==nil,"invalid rates")}
for text in ["", "9.999","-1","1e7","NaN","12345678901234"] {check(ShopScenario.hundredths(text)==nil,"invalid input")}
check(ShopScenario.hundredths("5.03")==503 && ShopScenario.hundredths("0.7")==70,"input")
check(ShopQuestion.intent("如果这个月营业额提高20%，能多赚多少钱？")?.growth==20,"growth")
check(ShopQuestion.intent("本周生意怎么样")?.period == ReportPeriod.week,"period")
check(ShopQuestion.intent("记一笔支出") == nil,"preserve writing route")
let beforeMidnight = leap.addingTimeInterval(-30)
let timed = SodaCounts(schema:1,capturedAt:beforeMidnight,expiresAt:leap.addingTimeInterval(1800),todayTasks:1,overdueTasks:0,pendingDeliveries:2)
check(timed.cutoff(at:beforeMidnight,calendar:cal)==leap && !timed.usable(at:leap,calendar:cal),"rollover")
check(!SodaCounts(schema:1,capturedAt:now,expiresAt:now.addingTimeInterval(100),todayTasks:0,overdueTasks:0,pendingDeliveries:-1).usable(at:now),"reject invalid counts")
let review36 = #"[SODA_CARD]{"v":1,"kind":"review","period":"week","blocks":["metrics","incomeTrend","simulationLink","quote"]}"#
let estimate36 = #"[SODA_CARD]{"v":1,"kind":"estimate","dailyMinor":50000,"days":30,"marginBps":3000,"blocks":["estimateTotal","parameters","compare","quote"]}"#
check(ShopCardEnvelope.decode(review36,question:"Q")?.period == ReportPeriod.week,"valid review")
check(ShopCardEnvelope.decode(estimate36,question:"Q")?.assumption?.gross==450000,"valid trial")
check(ShopCardEnvelope.preview("hello[SODA_C")=="hello","partial marker")
for invalid in [review36.replacingOccurrences(of:"week",with:"other"),review36+"{}",
                review36.replacingOccurrences(of:"metrics",with:"save"),
                review36.replacingOccurrences(of:"metrics",with:"quote"),
                review36.replacingOccurrences(of:"1",with:"2"),
                String(review36.dropLast()),review36+String(repeating:" ",count:1100),
                estimate36.replacingOccurrences(of:"3000",with:"10001"),
                estimate36.replacingOccurrences(of:"50000",with:"-1"),
                estimate36.replacingOccurrences(of:"50000",with:"1,\"url\":\"file:///\"")] {
    check(ShopCardEnvelope.decode(invalid,question:"Q")==nil,"invalid envelope")
}
print("PASS",checks,"total")
"""
with tempfile.TemporaryDirectory() as d:
    f = Path(d)/'main.swift'
    f.write_text(code,encoding='utf8')
    subprocess.run(['swiftc',str(f),'-o',str(f.with_suffix('.exe'))],check=True)
    subprocess.run([str(f.with_suffix('.exe'))],check=True)

