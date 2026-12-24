"""Fluid source contracts. No simulator, Swift compilation or rendering claims."""
import unittest, pathlib, plistlib

ROOT = pathlib.Path(__file__).resolve().parents[1]
def read(name):
    return (ROOT / "App" / (name + ".swift")).read_text(encoding="utf8")

class Fluid(unittest.TestCase):
    def test_motion_preferences(self):
        s=read("Limber")
        for token in ["case lively, natural, simple","soda.limber.style",
                      "var feedback: Animation?", "var numeric: Animation?",
                      "var detailTransition: AnyTransition","self == .simple ? .identity"]:
            self.assertIn(token,s)
        self.assertIn("simple || reduced || saving || !quality.animates",read("Glass"))

    def test_single_shell_and_drawer_mount(self):
        s=read("ContentView")
        self.assertEqual(s.count("TabView(selection:"),1)
        self.assertIn(".overlay { if sidebarWanted || sidebarMounted { drawerOverlay } }",s)
        self.assertIn("sidebarMounted = true\n                    sidebarDragging = true",s)
        self.assertIn("withAnimation(animation) { shell.progress = target }",s)
        self.assertIn("guard !Task.isCancelled else { return }",s)
        self.assertIn("min(max(width * 0.84, 1), 320)",s)
        self.assertIn("shifted(page)",s)

    def test_ai_explicit_scroll(self):
        s=read("AIView")
        scroll=s.split("private var conversationScroll: some View")[1].split("private var mainPanel: some View")[0]
        self.assertIn(".onScrollGeometryChange(for: Bool.self)",scroll)
        self.assertIn(".onChange(of: turnPresentation)",scroll)
        self.assertIn("回到本次操作",scroll)
        self.assertNotIn(".onChange(of: draftReply)",scroll)
        self.assertNotIn(".onChange(of: replyText)",scroll)
        self.assertEqual(s.count("turnPresentation &+= 1"),1)
        turn=s.split("private func beginTurn(")[1].split("private func clearAssistantOutput")[0]
        self.assertIn("turnPresentation &+= 1",turn)

    def test_ai_single_send_and_stop(self):
        s=read("AIView")
        button=s.split("private var sendButton")[1].split("private func toggleVoice")[0]
        self.assertIn("if isBusy { cancelCurrent() }",button)
        self.assertIn("else { sendCurrentInput() }",button)
        self.assertIn(".disabled(!isBusy && !canSend)",button)
        self.assertIn(".frame(width: 44, height: 44)",button)
        self.assertIn("awaitingDecision",s)
        self.assertIn("writePhase.canStart",s)

    def test_voice_meter_real(self):
        s=read("AIFeedback").split("struct AIInlineVoiceControl")[1].split("// MARK: - 确认卡")[0]
        for token in ["dictation.level","dictation.isListening","scene == .active","limber != .simple","dictation.statusText","SpeechSettingsButton()"]:
            self.assertIn(token,s)
        for token in ["Timer","TimelineView","repeatForever","Task.sleep"]:
            self.assertNotIn(token,s)

    def test_real_operation_feedback(self):
        s=read("AIFeedback").split("struct AIProcessingRow")[1].split("struct AIInlineVoiceControl")[0]
        self.assertIn("ForEach(finished",s)
        self.assertIn("Text(text)",s)
        self.assertIn("LimberWait()",s)
        self.assertNotIn("ProgressView(value:",s)
        toast=read("IslandToast")
        self.assertNotIn(".blur(",toast)
        self.assertGreaterEqual(toast.count("guard !Task.isCancelled, center.current?.id == toast.id"),2)
        self.assertIn("center.finish(toast.id)",toast)

    def test_hidden_amount_and_receipt(self):
        s=read("Privacy").split("struct PrivacyAmountText")[1].split("struct PrivacyEyeButton")[0]
        self.assertIn("Text(hidden ? Privacy.mask : moneyText)",s)
        self.assertIn("if hidden || still",s)
        self.assertNotIn("Text(moneyText)",s)
        self.assertNotIn(".opacity(hidden",s)
        self.assertIn("Privacy.moneyText(toast.title)",read("IslandToast"))

    def test_check_and_search(self):
        s=read("Motion")
        check=s.split("struct CheckCircle")[1].split("// MARK: - 空状态")[0]
        self.assertIn(".animation(limber.feedback, value: isDone)",check)
        self.assertNotIn("Task",check)
        self.assertNotIn("CheckBurst",s)
        search=read("GlobalSearchView").split("private var searchFieldRow")[1].split("// MARK: 分组")[0]
        self.assertIn(".frame(width: 44, height: 44)",search)
        self.assertIn(".accessibilityHidden(query.isEmpty)",search)

    def test_ui_scope_and_version(self):
        for target in ("Info.plist","Widget.plist"):
            p=plistlib.loads((ROOT/"Config"/target).read_bytes())
            self.assertEqual((p["CFBundleShortVersionString"],p["CFBundleVersion"]),("3.9.1","3902"))
        self.assertIn('static let version = "3.9.1"',read("Soda"))
        for name in ["AIView","ContentView","Privacy","Motion","Limber","IslandToast"]:
            self.assertNotIn("UIBlurEffect",read(name))

if __name__ == "__main__":
    unittest.main()
