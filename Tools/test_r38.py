"""Static contracts only. No UI, database or Swift execution."""
import unittest,re
from test_polish import source
from test_r38_host import program

class Ledger(unittest.TestCase):
    def test_entry(self):
        code=source("AIView").split("private func saveAll()")[1]
        for key in ("date: card.entryDate","channel: card.paymentChannel","to: card.entryDate","$0.persistentModelID == card.ownerID","invalidCardIDs.isEmpty","SaveHelper.batch"):
            self.assertIn(key,code)
    def test_edit(self):
        page=source("AIView")
        for key in ("LedgerChoiceView","LedgerMatch.targets","proposal.baseline","entry.isDeleted","EditApplier.snapshot(of: entry) == after"):
            self.assertIn(key,page)
        self.assertNotIn("allEntries.prefix(20)",page)
        self.assertIn("guard pool.count == 1",source("AIEdit"))
    def test_private(self):
        self.assertNotIn("客户名单里的名字",source("AIView"))
        for file in ("AIView","AIEdit"): self.assertIn("LedgerMatch.transportText(",source(file))
        self.assertIn("PrivateTransport.prepare(",source("AIEntryParser"))
        self.assertIn("PrivateTransport.prepare(",source("AIBusiness"))
    def test_fields(self):
        for token in ("$card.entryDate","$card.paymentChannel","card.ownerID","card.reviewNeeded"):
            self.assertIn(token,source("LedgerMatch"))
        self.assertIn("hints.channel",source("VoiceFlow"))
        self.assertIn("hints.channel",source("BusinessView"))
    def test_deletion(self):
        for file in ("EntryEditor","Delivery"):
            code=source(file)
            for term in ("confirmationDialog(","deletionUndo = UndoBanner","snapshot.restore(in: db)"):
                self.assertIn(term,code)
        for file in ("BusinessView","CustomersView","TodayView","Delivery","GlobalSearchView","ContentView"):
            self.assertIn("undo: $undo",source(file))
            self.assertIn(".undoInset($undo)",source(file))
    def test_settled(self):
        for file in ("CustomersView","TodayView"):
            self.assertIn("Settlement.mark(entry",source(file))
        code=source("Undo").split("enum Settlement")[1]
        self.assertIn("entry.isSettled = false",code)
        self.assertEqual(code.count("SaveHelper.transaction"),2)
    def test_keypad(self):
        for file in ("EntryEditor","Delivery"):
            self.assertIn("AmountInput.next",source(file))
            self.assertIn("AmountKeypad",source(file))
        self.assertIn("if !writingNote",source("EntryEditor"))
    def test_continue(self):
        code=source("EntryEditor")
        self.assertIn("save(continuing: true)",code)
        self.assertLess(code.index("entryPhase = .succeeded"),code.index("if continuing"))
        self.assertIn("selectedCustomer = nil",code)
        self.assertIn("DisclosureGroup",code)
        self.assertIn("categoryStrip",code)
    def test_gesture_and_alerts(self):
        self.assertIn(".exclusively(before: TapGesture())",source("ContentView"))
        for label in ("配送","待办","欠款"):
            self.assertIn('reminder("'+label+'"',source("TodayView"))
    def test_payment_drafts(self):
        for file in ("BusinessView","VoiceFlow"):
            self.assertIn("paidText: parsed.paid?.plainAmount",source(file))
        self.assertIn("for part in parts", source("EntryEditor"))
    def test_due_date(self):
        text=source("EntryEditor")
        self.assertIn("value: 7, to: draft.date",text)
        self.assertIn("if !customDue",text)
        self.assertIn("customDue = true",text)
    def test_overpayment(self):
        self.assertIn("card.exceedsTotal",source("AIView"))
        self.assertIn("!invalidPayment, entryPhase.canStart",source("EntryEditor"))
    def test_payment_reset(self):
        reset=source("EntryEditor").split("if continuing &&")[1]
        for key in ('paidText = ""','customDue = false','writingPaid = false'):
            self.assertIn(key,reset)
    def test_fonts(self):
        for file in ("AIView","Workbench"):
            self.assertNotRegex(source(file),r'\.system\(size: 9\b')
    def test_host_source(self):
        code=program()
        self.assertNotIn("import SwiftUI",code)
        self.assertNotIn("import SwiftData",code)
        self.assertEqual(code.count("{"),code.count("}"))
        self.assertGreaterEqual(code.count("precondition("),20)

if __name__=="__main__":unittest.main()
