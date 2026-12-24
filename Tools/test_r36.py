"""R3.6 host gates. Source contracts and archive fixtures only; no device or account."""
import os, plistlib, re, shutil, struct, subprocess, sys, tempfile, unittest
from pathlib import Path
from check_ipa import extension_header
from stage_widgets import stage as stage_widget
from stage_windows import stage as stage_windows
root=Path(__file__).resolve().parents[1]
def src(name):
    return (root/name).read_text(encoding="utf-8")

class Checks(unittest.TestCase):
    def test_bad_binary(self):
        # MH_APP_EXTENSION_SAFE absence is normal for Xcode extensions: warn only.
        for flags in (0,1,0x01000000):
            extension_header(struct.pack("<8I",0xfeedfacf,0x0100000c,0,2,0,0,flags,0))
        for data in (b"",b"x"*32,struct.pack("<8I",0xfeedfacf,7,0,2,0,0,0x02000000,0)):
            with self.assertRaises(ValueError): extension_header(data)

    def test_header_layout(self):
        extension_header(struct.pack("<8I",0xfeedfacf,0x0100000c,0,2,0,0,0x02200085,0))

    def test_windows_copy(self):
        with tempfile.TemporaryDirectory() as tmp:
            path=Path(tmp)/'Windows'
            stage_windows(path)
            with self.assertRaises(FileExistsError): stage_windows(path)
            self.assertNotIn("extensions:",(path/'xcross_project.yaml').read_text())
            raw=(path/'App/ShopQuestionCard.swift').read_text(encoding='utf8')
            self.assertIn("op: .greaterThanOrEqual",raw)
            self.assertIn("op: .lessThan",raw)
            self.assertNotIn('#Predicate',raw)
            for group in (None,"group.test.soda"):
                ext=stage_widget(path,group)
                self.assertEqual((ext/'Sources/SodaWidgets/SodaWidget.swift').read_bytes(),(root/'Extension/SodaWidget.swift').read_bytes())
                self.assertEqual((ext/'Sources/SodaWidgets/SodaSurface.swift').read_bytes(),(root/'Shared/SodaSurface.swift').read_bytes())
                for file in ('Info.plist','Widget.plist'):
                    info=plistlib.loads((ext/'Config'/file).read_bytes())
                    self.assertEqual(info.get("AppGroupId"),group)
                    if file == "Widget.plist": self.assertEqual(info["CFBundlePackageType"],"XPC!")
                    self.assertEqual(info["CFBundleShortVersionString"],"3.8.0")
                    self.assertEqual(info["CFBundleVersion"],"3801")
                manifest=(ext/'Package.swift').read_text()
                self.assertIn("-application-extension",manifest)
                self.assertIn("-application_extension",manifest)

    def test_xcode_target(self):
        with tempfile.TemporaryDirectory() as tmp:
            work=Path(tmp)
            for sub in ("App","Extension","Tools","Shared"):shutil.copytree(root/sub,work/sub)
            subprocess.run([sys.executable,"-B","Tools/make_project.py","--bundle","com.example.soda","--widgets"],cwd=work,check=True)
            project=(work/'WithWidgets/Soda.xcodeproj/project.pbxproj').read_text(encoding="utf8")
            self.assertEqual(project.count('APPLICATION_EXTENSION_API_ONLY = "YES"'),2)
            self.assertIn('ShopQuestionCard.swift',project)
            self.assertIn('ShopScenario.swift',project)
            self.assertIn('SodaWidget.swift',project)
            self.assertIn('-Wl,-application_extension',project)

    def test_widget_boundaries(self):
        widget=src("Extension/SodaWidget.swift")
        for shape in ("systemSmall","systemMedium","systemLarge","accessoryCircular","accessoryInline","accessoryRectangular"):
            self.assertIn("."+shape,widget.split(".supportedFamilies(")[1].split(")")[0])
        self.assertIn("home(context.family) && !context.isPreview",widget)
        self.assertIn(".after(cutoff)",widget)
        self.assertIn(".privacySensitive()",widget)
        self.assertIn("case .accessoryCircular",widget)
        self.assertNotIn("entry.counts",widget.split("switch family {")[1].split("default:")[0])
        self.assertIn('kind: "SodaToday"',widget)
        self.assertIn('ActivityConfiguration(for: SodaDeliveryActivity.self)',widget)
        self.assertIn('context.isStale',widget)
        self.assertNotIn("UserDefaults",widget)
        self.assertNotIn("URLSession",widget)

    def test_live_event_wiring(self):
        bridge=src("App/SurfaceBridge.swift")
        for part in ("activity.activityStateUpdates","state == .dismissed","state == .ended","state == .stale",
                     "activity.end(","current.update(",".completeFileProtection","source.container === db.container",
                     "UIApplication.protectedDataDidBecomeAvailableNotification","ModelContext.didSave"):
            self.assertIn(part,bridge)
        publish=bridge.split("do { try self.publish(",1)[1].split("guard !active.isEmpty",1)[0]
        self.assertNotIn("stop(",publish)
        self.assertNotIn("reset(",publish)
        self.assertNotIn("db.save(",bridge)
        self.assertIn("DeliveryActivityControl(rows: pending)",src("App/Delivery.swift"))

    def test_trial_isolation(self):
        calc=src("App/ShopScenario.swift")
        view=src("App/ShopQuestionCard.swift")
        self.assertIn('import Foundation',calc)
        for code in ['URLSession','AIChat.','SaveHelper','UserDefaults','.save(','.insert(','.delete(']:
            self.assertNotIn(code,calc+view)
        self.assertNotIn('import SwiftData',calc)
        self.assertNotIn('.fetch(',view.split("private struct ShopTrial: View")[1])
        for code in ['Business.summary(of:','ReportBucket.build','ReportRail(','token == revision','Privacy.isHidden']:
            self.assertIn(code,view)
        self.assertIn('AIChat.complete(',src("App/AIView.swift").split('private func sendQuote(')[1].split('private func sendCurrentInput')[0])
        self.assertIn('PrivateTransport.prepare(user,',src('App/AIBusiness.swift'))
        self.assertIn('ShopCardEnvelope.decode(answer,',src('App/AIView.swift'))

    def test_routes_and_versions(self):
        app=src("App/ContentView.swift")
        self.assertIn('showTasksFromWidget = true',app)
        self.assertIn('showTodayFromWidget = true',app)
        self.assertIn('guard canRoute, inbox.pending == route',app)
        self.assertIn('static let version = "3.8.0"',src("App/Soda.swift"))
        self.assertIn('BusinessInsightSheet(entries: entries, interval: interval',src('App/BusinessView.swift'))
        self.assertIn('BusinessDigest.build(entries: entries, interval: interval)',src("App/BusinessInsight.swift"))
        self.assertIn('allowsFullSwipe: false',src('App/MemoListView.swift'))

if __name__=="__main__": unittest.main()
