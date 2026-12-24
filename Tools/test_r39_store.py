"""macOS only. Compile production model and ledger slices into a disposable SwiftData test."""
from pathlib import Path
import platform, subprocess, tempfile
app = Path(__file__).resolve().parents[1]/'App'

def cut(name, start='', stop=None):
    s = (app/(name+'.swift')).read_text(encoding='utf8')
    a = s.index(start)
    return s[a:s.index(stop,a) if stop else None]+'\n'

def program():
    return '\n'.join([
        'import Foundation\nimport SwiftData',
        cut('Models','@Model\nfinal class Customer','@Model\nfinal class TodoItem'),
        cut('Models','@Model\nfinal class LedgerEntry','@Model\nfinal class RecurringRule'),
        cut('Support','enum AppLocale','enum VoiceEntryParser'),
        'enum Business { '+cut('Business','static let costCategories:','\n')+'}',
        cut('AICards','struct AICard:','enum AICardFactory'),
        cut('EntryEditor','struct EntryDraft:', 'struct AddEntryView:'),
        cut('LedgerReviewRules'),
        cut('AIEdit','enum EditApplier','    static func apply(')+'}',
        cut('Undo','struct UndoBanner:', 'private struct UndoInset'),
        cut('Undo','struct EntrySnapshot','struct DeliverySnapshot'),
        cut('Undo','@MainActor\nenum Settlement'),
        'enum AlertPresenter { static func present(title: String, message: String) { FileHandle.standardError.write(Data("ALERT \(title) \(message)\\n".utf8)) } }',
        'enum SaveHelper { static func report(what: String, error: Error) { FileHandle.standardError.write(Data("SAVE-FAIL \(what) \(error)\\n".utf8)) }',
        cut('SaveHelper','static func transaction(', '    /// 待办状态'),
        cut('SaveHelper','static func batch(', '    /// 一批写入')+'}',
        r'''
enum SimulatedFailure: Error { case disk }
@main struct TestRun {
    @MainActor static func main() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Customer.self, LedgerEntry.self, configurations: config)
        let db = container.mainContext
        db.autosaveEnabled = false
        let owner = Customer(name: "TEST_ONLY", phone: "PRIVATE_PHONE")
        db.insert(owner)
        try db.save()
        let day = Calendar.current.startOfDay(for: Date())
        let due = Calendar.current.date(byAdding: .day, value: 7, to: day)!
        let card = AICard(kind: .entry, amountText: "96", paidText: "86", isExpense: false,
                          category: "货款", note: "PRIVATE_NOTE", entryDate: day, ownerID: owner.persistentModelID)
        let request = FetchDescriptor<LedgerEntry>()
        let insert = {
            for part in card.ledgerParts() {
                db.insert(part.makeEntry(expense: false, category: card.category, date: day, dueDate: due,
                                         customer: owner, channel: "现金", nature: ""))
            }
        }
        precondition(!SaveHelper.batch(db, "rollback", commit: { _ in throw SimulatedFailure.disk }, change: insert))
        let empty = try db.fetch(request)
        FileHandle.standardError.write(Data("AFTER-ROLLBACK \(empty.count) \(db.hasChanges) \(owner.entries.count)\\n".utf8))
        precondition(empty.isEmpty && !db.hasChanges)
        precondition(SaveHelper.batch(db, "retry", change: insert))
        let rows = try db.fetch(request)
        precondition(rows.count == 2 && owner.debt == 10)
        let open = rows.first { !$0.isSettled }!
        precondition(open.dueDate == due && rows.first { $0.isSettled }!.dueDate == nil)
        precondition(LedgerFingerprint.possibleRepeat(cards: [card], existing: rows))
        var later = card
        later.entryDate = due
        precondition(!LedgerFingerprint.possibleRepeat(cards: [later], existing: rows))
        let filter = LedgerWindow(from: day, to: day, minimum: "10", maximum: "10", scope: .open, query: "TEST 现金")!
        precondition(rows.filter(filter.accepts).count == 1)
        precondition(LedgerWindow(from: due, to: day, minimum: "", maximum: "", scope: .all, query: "") == nil)
        precondition(LedgerWindow(from: nil, to: nil, minimum: "2", maximum: "1", scope: .all, query: "") == nil)
        let expense = LedgerEntry(amount: 500, isExpense: true, category: "进货")
        let text = CustomerStatementText.make(rows + [expense])!
        precondition(!text.contains("PRIVATE") && !text.contains("TEST") && !text.contains("500"))
        precondition(text.contains("合计 ¥96") && text.contains("待收 ¥10"))
        let receipt = Settlement.mark(open, in: db)!
        precondition(open.isSettled && receipt.restore() && !open.isSettled)
        open.recurringKey = "fixture.1"
        open.isReconciled = true
        try db.save()
        let copy = EntryDraft(repeating: open, today: due)
        precondition(copy.editingEntry == nil && copy.date == due && copy.dueDate == nil && copy.channel == "现金")
        let snapshot = open.snapshot
        precondition(SaveHelper.transaction(db, "delete") { db.delete(open) })
        precondition(snapshot.restore(in: db) && !snapshot.restore(in: db))
        let after = try db.fetch(request)
        precondition(after.count == 2 && after.contains { $0.isReconciled && $0.recurringKey == "fixture.1" })
        let stale = after.first { !$0.isSettled }!
        let undo = Settlement.mark(stale, in: db)!
        stale.amount = 11
        try db.save()
        precondition(!undo.restore() && stale.isSettled)
        print("R3.9 isolated SwiftData checks passed")
    }
}
'''])

if __name__=='__main__':
    code=program()
    if platform.system()!='Darwin': raise SystemExit('NOT RUN: requires macOS SwiftData')
    with tempfile.TemporaryDirectory() as temp:
        file=Path(temp)/'LedgerCheck.swift'
        file.write_text(code,encoding='utf8')
        binary=file.with_suffix('')
        subprocess.run(['xcrun','swiftc','-parse-as-library','-target',platform.machine()+'-apple-macosx14.0',str(file),'-o',str(binary)],check=True)
        subprocess.run([str(binary)],check=True)
