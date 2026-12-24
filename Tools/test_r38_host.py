"""Compile production Foundation code with ephemeral, in-memory identifiers only."""
from pathlib import Path
import tempfile,subprocess
root=Path(__file__).resolve().parents[1]
def source(file):
    return (root/"App"/(file+".swift")).read_text(encoding="utf8")
def program():
    amount=source("AmountPad")
    support=source("Support")
    match=source("LedgerMatch")
    cards=source("AICards")
    return source("LedgerHints")+"\n"+amount[amount.index("enum AmountKey:"):amount.index("struct AmountReadout:")]+amount[amount.index("enum AmountInput"):] + """
typealias PersistentIdentifier = UUID
struct Customer {
    let persistentModelID = UUID()
    let name: String
    var nameLine: String { name }
}
struct LedgerEntry {
    var isDeleted = false
    let customer: Customer?
    let date: Date
}
""" +support[support.index("enum VoiceEntryParser"):]+cards[cards.index('struct AICard:'):cards.index('enum AICardFactory')]+cards[cards.index('enum AIEngine'):]+match[match.index('enum LedgerMatch'):match.index('struct LedgerFields:')]+r'''
var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(secondsFromGMT: 0)!
let anchor = cal.date(from: DateComponents(year: 2027,month: 1,day: 1,hour: 12))!
func parseHint(_ text: String) -> LedgerHints { LedgerHints(text, now: anchor, calendar: cal) }
let yesterday = parseHint("昨天进货")
precondition(yesterday.dated && cal.component(.year,from:yesterday.date)==2026)
precondition(cal.component(.day,from:yesterday.date)==31)
precondition(cal.component(.day,from:parseHint("上周五").date)==25)
precondition(cal.component(.day,from:parseHint("前天现金").date)==30)
precondition(parseHint("现金收款").channel=="现金")
precondition(parseHint("支付宝").channel=="支付宝")
precondition(parseHint("微信收款").channel=="微信")
precondition(parseHint("微信和现金").needsReview)
precondition(parseHint("2月30日").needsReview)
precondition(!parseHint("收款12.34元").dated)
precondition(parseHint("2026-12-31").date == yesterday.date)
precondition(AmountInput.next("1.23",.digit(4))=="1.23")
precondition(AmountInput.next("1.23",.delete)=="1.2")
precondition(AmountInput.next("",.dot)=="0.")
let a = Customer(name:"测试甲")
let b = Customer(name:"测试乙")
let ownerList = [a,b]
let older = LedgerEntry(customer:a,date:yesterday.date)
let latest = LedgerEntry(customer:b,date:anchor)
let edits = Array(repeating:latest,count:20) + [older]
precondition(LedgerMatch.targets("测试甲那笔",entries:edits,customers:ownerList).count==1)
precondition(LedgerMatch.targets("测试甲那笔",entries:[latest],customers:ownerList).isEmpty)
precondition(LedgerMatch.targets("测试甲那笔",entries:[older,older],customers:ownerList).count==2)
precondition(!LedgerMatch.transportText("测试甲那笔", customers:ownerList).contains(a.name))
let inputCard = AICard(kind:.entry, note:"〔已隐藏〕")
let enriched = LedgerMatch.enrich([inputCard],source:"测试甲现金收款",customers:ownerList,reference:anchor,cloud:true)
precondition(enriched.first?.ownerID == a.persistentModelID)
precondition(enriched.first?.paymentChannel == "现金")
let ambiguous = LedgerMatch.enrich([inputCard],source:"测试甲现金收款",customers:[a,Customer(name:a.name)],reference:anchor,cloud:true)
precondition(ambiguous[0].reviewNeeded && ambiguous[0].ownerID == nil)
let many = LedgerMatch.enrich([inputCard,inputCard],source:"测试甲；测试乙",customers:ownerList,reference:anchor,cloud:true)
precondition(many.allSatisfy { $0.reviewNeeded && $0.ownerID == nil })
precondition(VoiceEntryParser.parse("支付宝收款86元")?.isExpense == false)
precondition(VoiceEntryParser.parse("支付宝付工资3000元")?.isExpense == true)
precondition(VoiceEntryParser.parse("进货86，2026-12-24 18:40")?.amount == 86)
precondition(VoiceEntryParser.firstAmount(in:"12/24 18:40") == nil)
precondition(VoiceEntryParser.parse("先付86元剩下欠着") == nil)
let partial = VoiceEntryParser.parse("送货96元，先付86元，剩下欠着")
precondition(partial?.paid == 86 && partial?.amount == 96)
let receipt = AICard(kind:.entry, amountText:"100", paidText:"33.33", isExpense:false)
precondition(receipt.ledgerParts().count == 2 && receipt.splitPreview?.unpaid == 66.67)
precondition(AICard.moneyValue("0.001") == nil && AICard.moneyValue("12,34") == nil)
precondition(AICard.moneyValue("1,234.56") == 1234.56)
precondition(AICard(kind:.entry,amountText:"96",paidText:"100",isExpense:false).exceedsTotal)
print("R3.9.1 Foundation checks passed")
'''
if __name__=="__main__":
    with tempfile.TemporaryDirectory() as d:
        f=Path(d)/"main.swift"
        f.write_text(program(), encoding="utf8")
        binary=f.with_suffix(".exe")
        subprocess.run(["swiftc",str(f),"-o",str(binary)],check=True)
        subprocess.run([str(binary)],check=True)
