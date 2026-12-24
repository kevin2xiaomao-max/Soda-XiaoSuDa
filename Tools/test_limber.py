"""Source contracts and packaging only. No UI, device or persistence claims."""
import shutil, unittest, pathlib, tempfile, subprocess, sys, plistlib
from test_limber_host import source
root=pathlib.Path(__file__).resolve().parents[1]
def read(file):
    return (root/'App'/(file+'.swift')).read_text(encoding='utf8')
class Limber(unittest.TestCase):
    def test_transactions(self):
        for name,phase in [('EntryEditor','entryPhase'),('Delivery','submitPhase'),('CustomersView','submitPhase'),('AIView','writePhase'),('BackupFile','restorePhase')]:
            code=read(name)
            work=code.index(phase+' = .working')
            self.assertIn(phase+'.canStart',code[:work])
            self.assertIn(phase+' = .failed',code[work:])
            self.assertIn(phase+' = .succeeded',code[work:])
        batch=read('SaveHelper').split('static func batch(')[1].split('static func commit(')[0]
        self.assertLess(batch.index('guard !context.hasChanges'),batch.index('change()'))
        self.assertIn('context.rollback()',batch)
    def test_recurring(self):
        runner=read('Business').split('static func run(context:')[1]
        self.assertLess(runner.index('guard !context.hasChanges'),runner.index('context.insert('))
        self.assertLess(runner.index('existing.insert(key)'),runner.index('existing.contains(key)'))
        self.assertLess(runner.index('existing.contains(key)'),runner.rindex('existing.insert(key)'))
        self.assertLess(runner.rindex('existing.insert(key)'),runner.index('try context.save()'))
    def test_haptic_gate(self):
        for p in (root/'App').glob('*.swift'):
            if p.name!='Haptics.swift':
                self.assertNotRegex(p.read_text(encoding='utf8'),r'UI(Impact|Selection|Notification)FeedbackGenerator\(')
        self.assertIn('guard Feedback.hapticOn',read('Haptics'))
    def test_gesture_wiring(self):
        s=read('ContentView')
        self.assertEqual(s.count('finishSidebarDrag(speed: value.velocity.width)'),2)
        self.assertIn('finishSidebarDrag(cancelled: true)',s)
        self.assertIn('initialVelocity: LimberDrag.normalized',read('Limber'))
        self.assertIn('.simultaneousGesture(dayDrag(week))', read('TodaySummary'))
        self.assertIn('hidden ? 0.0 : income',read('TodaySummary'))
    def test_async_identity(self):
        ai=read('AIView')
        for name in ['scheduleParse','scheduleEdit']:
            block=ai.split('private func '+name+'(')[1].split('private func')[0]
            self.assertLess(block.index('let token = generation'),block.index('Task {'))
            self.assertIn('guard !Task.isCancelled, token == generation',block)
        self.assertIn('editProposal?.id == proposal.id',ai)
        self.assertIn('if input == draft',ai)
        self.assertIn('guard !Task.isCancelled else { return }',read('EntryEditor'))
    def test_focus_and_return(self):
        self.assertIn('.accessibilityFocused($createFocused)',read('ContentView'))
        for name in ['CustomersView','Delivery','TodoListView']:
            self.assertIn('reader.scrollTo(',read(name))
    def test_modes(self):
        self.assertIn('soda.motion.simple',read('ProfileView'))
        self.assertIn('saving: saving || !quality.animates',read('Glass'))
        self.assertIn('guard !Task.isCancelled',read('Limber'))
        self.assertIn('LimberWait()',read('AIFeedback'))
    def test_host_source(self):
        code=source()
        self.assertEqual(code.count('{'),code.count('}'))
        self.assertNotIn('SwiftUI',code)
        self.assertIn('enum SodaOperationPhase',code)
    def test_projects(self):
        with tempfile.TemporaryDirectory() as tmp:
            for sub in ('Tools','App','Extension','Shared'):
                shutil.copytree(root/sub,pathlib.Path(tmp)/sub)
            for widget in [False,True]:
                subprocess.run([sys.executable,'-B','Tools/make_project.py','--bundle','com.xiaozhu.Soda']+(['--widgets'] if widget else []),cwd=tmp,check=True)
                project=pathlib.Path(tmp)/('WithWidgets' if widget else 'Core')
                self.assertIn('App/AgendaTimeline.swift',(project/'Soda.xcodeproj/project.pbxproj').read_text())
                self.assertIn('App/Studio.swift',(project/'Soda.xcodeproj/project.pbxproj').read_text())
                self.assertIn('App/Limber.swift',(project/'Soda.xcodeproj/project.pbxproj').read_text())
                self.assertEqual(len(list(project.glob('*.plist'))),2 if widget else 1)
                for p in project.glob('*.plist'):
                    info=plistlib.loads(p.read_bytes())
                    self.assertEqual(info['CFBundleVersion'],'3704')
                    self.assertEqual(info['CFBundleShortVersionString'],'3.7.3')
if __name__=='__main__': unittest.main()
