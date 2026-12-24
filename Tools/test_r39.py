"""R3.9 assembly and source contracts only. Business cases require test_r39_store.py on macOS."""
import unittest, tempfile, plistlib, subprocess, sys, shutil
from pathlib import Path
from test_r39_store import program
from stage_windows import stage
root=Path(__file__).resolve().parents[1]
def src(name):return (root/'App'/(name+'.swift')).read_text(encoding='utf8')
class Release(unittest.TestCase):
    def test_project_membership(self):
        with tempfile.TemporaryDirectory() as tmp:
            path=Path(tmp)
            for folder in ('Config','App','Extension','Shared','Tools'):
                if (root/folder).exists(): shutil.copytree(root/folder,path/folder)
            for output,flags in [('Core',[]),('WithWidgets',['--widgets'])]:
                subprocess.run([sys.executable,'-B',str(path/'Tools/make_project.py'),'--bundle','com.xiaozhu.Soda',*flags],check=True)
                project=(path/output/'Soda.xcodeproj/project.pbxproj').read_text()
                for file in ('AIEntryFields','LedgerReviewRules','LedgerReview'):
                    self.assertIn(file+'.swift',project)
                for target in (['Soda','SodaWidgets'] if flags else ['Soda']):
                    p=plistlib.loads((path/output/(target+'.plist')).read_bytes())
                    self.assertEqual((p['CFBundleShortVersionString'],p['CFBundleVersion']),('3.9.1','3902'))
    def test_windows_predicates(self):
        with tempfile.TemporaryDirectory() as tmp:
            path=Path(tmp)/'Windows'
            stage(path)
            for name,key in [('EntryEditor','greaterThanOrEqual'),('Undo','PredicateExpressions.Value(lookup)'),('LedgerReview','Query<LedgerEntry')]:
                text=(path/'App'/(name+'.swift')).read_text()
                self.assertIn(key,text)
                self.assertNotIn('#Predicate',text)
    def test_private_share(self):
        block=src('LedgerReviewRules').split('enum CustomerStatementText')[1].split('struct LedgerFingerprint')[0]
        for key in ['.note','.customer','.phone','.channel','.address']:
            self.assertNotIn(key,block)
        self.assertIn('if !Privacy.isHidden { ShareLink(item: document)',src('LedgerReview'))
    def test_reuse(self):
        for name in ['GlobalSearchView','TodayView','BusinessDetailCard','CustomersView','LedgerReview']:
            self.assertIn('RepeatEntryButton(',src(name))
        block=src('EntryEditor').split('init(repeating')[1].split('init(entry:')[0]
        for token in ('isReconciled','recurringKey','editingEntry','entry.dueDate'):
            self.assertNotIn(token,block)
    def test_consistency(self):
        for name in ['AIView','EntryEditor']:
            for token in ('LedgerFingerprint.possibleRepeat','part.makeEntry('):
                self.assertIn(token,src(name))
        self.assertIn('EditApplier.snapshot(of: entry) == baseline',src('EntryEditor'))
        self.assertEqual(src('Undo').count('SaveHelper.transaction(context, "撤销删除"'),4)
    def test_store_harness(self):
        code=program()
        self.assertEqual(code.count('{'),code.count('}'))
        self.assertIn('isStoredInMemoryOnly: true',code)
        self.assertIn('cloudKitDatabase: .none',code)
        self.assertIn('throw SimulatedFailure.disk',code)
        self.assertGreaterEqual(code.count('precondition('),16)
        self.assertNotIn('import UIKit',code)
    def test_scope(self):
        for name in ['GlobalSearchView','BusinessView']:
            self.assertIn('LedgerReview()',src(name))
        self.assertIn('entry.date >= end',src('LedgerReviewRules'))
        self.assertIn('rows.prefix(limit)',src('LedgerReview'))
if __name__=='__main__':unittest.main()
