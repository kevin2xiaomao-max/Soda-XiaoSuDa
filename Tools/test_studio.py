"""Static checks only. iPhone tests are separate."""
import unittest
from pathlib import Path
from test_studio_host import program
base=Path(__file__).resolve().parents[1]
def src(name):return (base/'App'/(name+'.swift')).read_text(encoding='utf8')
class Studio(unittest.TestCase):
    def test_independent_settings(self):
        self.assertIn('StudioChoice(zone)',src('ProfileView'))
        for name,key in [('AIView','input'),('Sidebar','sidebar'),('ContentView','dock'),('ContentView','plus')]:
            self.assertIn('.studioZone(.'+key+')',src(name))
        self.assertIn('soda.studio.v1.cards',src('ThemeTokens'))
    def test_privacy(self):
        raw=src('Studio')
        for check in ['completeFileProtection','isExcludedFromBackup = true','kCGImageSourceThumbnailMaxPixelSize: 2048','PhotosPicker(','SodaStudio-v1','night.json','day.json']:
            self.assertIn(check,raw)
        for forbidden in ['URLSession','SwiftData','PHPhotoLibrary','group.com','UserDefaults.standard.set']:
            self.assertNotIn(forbidden,raw)
        self.assertNotIn('removeItem(at:',src('ThemeTokens'))
    def test_commit_order(self):
        body=src('Studio').split('func save(_ value: StudioPhoto?, dark: Bool)')[1]
        self.assertLess(body.index('try StudioPhoto.write'),body.index('cache[dark] = next'))
        self.assertIn('.atomic',src('Studio'))
        self.assertIn('save(nil)',src('Studio'))
    def test_fallback(self):
        self.assertIn('reduceTransparency || (adapt && saving)',src('Glass'))
        self.assertIn('locked || opaque ? .solid',src('Studio'))
        self.assertIn('if !opaque, let frame',src('Studio'))
        self.assertIn('role: .normalCard, material: .solid',src('AIFeedback'))
    def test_today(self):
        for check in ['.glassCard(.strong)','PrivacyAmountText(value: income','hidden ? 0.0 : income','dayDrag(week)','ViewThatFits','showsMonth.toggle()']:
            self.assertIn(check,src('TodaySummary'))
        self.assertIn('0xF5F5F7',src('ThemeTokens'))
    def test_math_harness(self):
        swift=program()
        self.assertIn('enum StudioMath',swift)
        self.assertNotIn('SwiftUI',swift)
        self.assertEqual(swift.count('{'),swift.count('}'))
if __name__=='__main__':unittest.main()
