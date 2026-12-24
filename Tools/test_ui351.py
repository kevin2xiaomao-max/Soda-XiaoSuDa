"""Source wiring only. Does not replace device tests."""
import unittest
from pathlib import Path
def app(name):
    return (Path(__file__).resolve().parents[1]/'App'/(name+'.swift')).read_text(encoding='utf8')
class Wiring(unittest.TestCase):
    def test_material(self):
        self.assertIn('role == .keyCard || role == .normalCard',app('ThemeTokens'))
        self.assertIn('role == .listRow',app('ThemeTokens'))
        self.assertIn('environment(\\.themeMaterial, effective)',app('Glass'))
        self.assertIn('effective == .liquid',app('Glass'))
        self.assertIn('theme.setMaterial(option)',app('ProfileView'))
    def test_layout(self):
        for name in ['TodaySummary','BusinessInfoCards','AIView','TodoListView','ProfileView']:
            self.assertIn('SodaSpacing.',app(name))
        self.assertIn('SodaRadius.inner(outer: Radius.card, padding: SodaSpacing.iconText)',app('ContentView'))
    def test_interactions(self):
        self.assertIn('allowsFullSwipe: false',app('TodoListView'))
        self.assertEqual(app('ContentView').count('TabView(selection:'),1)
        self.assertIn('!reduceMotion && pressQuality.animates',app('Motion'))
        self.assertNotIn('panelShape.strokeBorder',app('Sidebar'))
if __name__=='__main__': unittest.main()
