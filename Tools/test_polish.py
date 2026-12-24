"""R3.8.0 source contracts. These do not exercise SwiftUI layout at runtime."""
from pathlib import Path
import unittest

def source(name):
    return (Path(__file__).resolve().parents[1]/'App'/(name+'.swift')).read_text()

class Polish(unittest.TestCase):
    def test_viewport(self):
        viewport = source('PageHeader').split('func shopViewport')[1]
        self.assertLess(viewport.index('header().fixedSize'), viewport.index('self.frame'))
        self.assertIn('.clipped()', viewport)
        for name in ('TodayView','BusinessView','CalendarView','TodoListView'):
            self.assertEqual(source(name).count('.shopViewport'),1,name)
    def test_memo(self):
        for token in ('其他备忘','.listRowSeparator(.hidden)','memo.isPinned.toggle()'):
            self.assertIn(token,source('MemoListView'))
    def test_tasks(self):
        self.assertNotIn('"点一下勾掉"',source('TodayAgenda'))
        self.assertIn('VStack(spacing: 12)',source('TodayAgenda'))
    def test_private_total(self):
        s=source('Nudge')
        self.assertIn('Text(Privacy.money(total))',s)
        self.assertIn('viewCapsule.fixedSize(horizontal: true',s)
    def test_contacts(self):
        s=source('Delivery')
        for token in ('Button { onEdit?()', 'private var addressButton','private func phoneButton','ViewThatFits'):
            self.assertIn(token,s)
    def test_calendar_and_period(self):
        self.assertIn('agendaSize.isAccessibilitySize',source('CalendarView'))
        rail=source('BusinessMonthCard').split('struct ReportRail')[1].split('struct ReportDatePicker')[0]
        for token in ('ReportPeriod.allCases','minHeight: 44','typeSize.isAccessibilitySize','pick(item)'):
            self.assertIn(token,rail)

if __name__ == '__main__':
    unittest.main()
