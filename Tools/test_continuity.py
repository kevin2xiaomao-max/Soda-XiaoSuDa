"""Static UI contracts. Rendering and gestures require iOS."""
from test_polish import source
import unittest

class Continuity(unittest.TestCase):
    def test_single_section(self):
        for page in ('TodoListView','MemoListView','CalendarView'):
            body=source(page).split('List {',1)[1].split('.listStyle',1)[0]
            self.assertEqual(body.count('\n                Section {')+body.count('\n            Section {'),1,page)
            self.assertNotIn('.agendaPanel()',body)
    def test_search(self):
        for page in ('TodoListView','MemoListView'):
            self.assertIn('inline: true',source(page))
        self.assertIn('field.padding(.horizontal, 16).padding(.top, 4).agendaCell()',source('ModuleLists'))
    def test_order(self):
        page=source('TodoListView')
        self.assertIn('dueSorted(scheduled) + undatedItems',page)
        self.assertIn('!item.isDone || sinking.contains(item.persistentModelID)',page)
        self.assertIn('timelineRows(items, showDay: true)',page)
        self.assertIn('confirmingClearDone = true',page)
    def test_floating(self):
        page=source('ContentView')
        self.assertIn('.safeAreaInset(edge: .bottom',page)
        dock=page.split('private struct PaperTabDock: View')[1].split('.accessibilityLabel("底部导航")')[0]
        self.assertNotIn('Rectangle().fill(.regularMaterial)',dock)
        self.assertIn('.paperFloat(',dock)
        self.assertIn('LinearGradient(colors: [.black, .clear]',source('PageHeader'))
    def test_home(self):
        page=source('TodayView')
        self.assertIn('今日完成',page)
        self.assertIn('title: isToday ? "待处理"',page)
        self.assertNotIn('含逾期',page)
    def test_labels(self):
        for page,old in [('TodayView','点圆圈完成'),('MemoListView','右滑置顶，左滑删除'),('BusinessMonthCard','点按或拖动查看'),('TodoListView','可在下方展开查看')]:
            self.assertNotIn(old,source(page))
        self.assertIn('.labelStyle(.iconOnly)',source('CalendarView'))
        self.assertIn('accessibilityLabel("查看全部待办")',source('TodayAgenda'))

if __name__=='__main__':
    unittest.main()
