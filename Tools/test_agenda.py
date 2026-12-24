"""Static source contract checks. These do not run SwiftUI."""
from test_agenda_host import program,root
import unittest
def src(name):return (root/'App'/(name+'.swift')).read_text(encoding='utf8')
class Agenda(unittest.TestCase):
    def test_shared_time(self):
        for name in ('CalendarView','TodoListView'):
            for token in ('AgendaLine(','AgendaOrder.earlier(','.agendaCanvas()','TodoEditorView(defaultDate: selected)','allowsFullSwipe: false'):
                self.assertIn(token,src(name))
    def test_scope(self):
        for token in ['allowReselect: !dayOnly','selectedTasks','dayOnly = true','查看全部','undatedItems','doneExpanded','TodoProgressCard(','memoSource = todo']:
            self.assertIn(token,src('TodoListView'))
    def test_calendar(self):
        page=src('CalendarView')
        for token in ['MonthGrid(','WeekStrip(','compactWeek.toggle()','refreshLabels','isToday && !isSelected','marks.contains']:
            self.assertIn(token,page)
        self.assertNotIn('if lhs.isDone != rhs.isDone',page)
    def test_settings(self):
        for name in ('ProfileView','SettingsStyle'):
            self.assertNotIn('.listRowSeparatorTint',src(name))
            self.assertIn('.listRowSeparator(.hidden)',src(name))
    def test_accessible(self):
        self.assertIn('size.isAccessibilitySize',src('AgendaTimeline'))
        self.assertIn('reduceMotion ? nil : limber.panel',src('CalendarView'))
    def test_host(self):
        code=program()
        self.assertEqual(code.count('{'),code.count('}'))
        self.assertNotIn('SwiftUI',code)
        self.assertIn('var timeSuffix:',code)
if __name__=='__main__':unittest.main()
