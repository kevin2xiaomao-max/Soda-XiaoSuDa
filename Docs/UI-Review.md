# Soda 小苏打 · R3.6 界面精修
基于附件 Soda-R3.5.1-UI.zip，目录标记 d59064f，包内版本 3.6.0（3601）。未与远端校验。原 ZIP SHA-256 为 42528a53e781ba1871129946b5f5af2bcd917da666816bd69e8955a0983bd13f。

## 范围与真机复核项
以下均为代码改动，iOS 真机验证均为 NOT RUN。使用独立测试账本。
1. 对齐。检查首页支出和结余的标签基线，超长金额、最大辅助字号下应上下排列，经营总览长标签可换行。
2. 同心圆角。底栏外 24、内距 4、选中 20，统一连续曲线。AI 输入框外 34，右下发送图形半径 18 加 4 和 12，停止按钮半径 22 加 12。核对录音、输入换行、键盘展开。
3. 物理反馈。普通按钮 85ms 压下，松开阻尼比 1。日期真正变化才调用已有触感设置，重复点选、滚动取消不应震动。快捷操作按圆角命中。
4. 层级。保留实收主数字和中性金额色，强化支出与结余，收窄周柱。检查零收入、大额、浅深色。
5. 渐进披露。有月度百分比才显示月比入口。点开、关闭、隐藏金额再显示应收起，隐藏时周柱等高，不取收入。核对 VoiceOver。
6. 弹簧。选日、底栏和筛选使用 0.26/0.90，展开用 0.31/0.94。快速反向切换应保持最终选中，减弱动态效果和省电档停用。
7. 渐进模糊。底栏与 AI 栏上沿使用 32pt 渐变遮罩混合系统材质，模糊半径固定。仅完整效果且非实色、非降低透明度启用。检查触控穿透至原控件和滚动帧率。
## 测试
原有 Python 检查 test_tools 10、test_r36 8、test_ui351 3 通过。含工具和源码检查，不能替代编译。Linux 无 Swift / Xcode / xcross。Swift 编译、IPA 资源、模拟器、性能、签名及真机均 NOT RUN。原 Docs 其他报告仅作历史记录。
## 变更清单
- App/AIView.swift
- App/BusinessSummaryCard.swift
- App/ContentView.swift
- App/Glass.swift
- App/ModuleLists.swift
- App/Motion.swift
- App/TodaySummary.swift

完整工程可在新目录解压。补丁仅含上述 Swift 差异，二选一。原始目录执行 git apply --check 补丁路径 后再应用。回退用原附件或同一补丁反向应用。不推送、不安装、不接触账本。
## 输入校验
原清单已保留在 Docs/Input-Checksums.txt。以下 66 项在修改前就与原清单不符，原因未确认。根目录新清单仅校验本交付副本，不能证明来源。
- App/AIFeedback.swift
- App/AISettingsSection.swift
- App/AIView.swift
- App/AIWallet.swift
- App/AssistantSection.swift
- App/BusinessDetailCard.swift
- App/BusinessInfoCards.swift
- App/BusinessInsightHero.swift
- App/BusinessMonthCard.swift
- App/BusinessReconciliationCard.swift
- App/BusinessSummaryCard.swift
- App/BusinessView.swift
- App/CalendarView.swift
- App/CarViews.swift
- App/CashFlow.swift
- App/Clock.swift
- App/ColorTool.swift
- App/ContentView.swift
- App/CurrencyTool.swift
- App/CustomerCard.swift
- App/CustomersView.swift
- App/Delivery.swift
- App/Glass.swift
- App/GuideView.swift
- App/Habit.swift
- App/Intro.swift
- App/IslandToast.swift
- App/LiquidGlassRecorder.swift
- App/LunarCalendar.swift
- App/Motion.swift
- App/Noise.swift
- App/Nudge.swift
- App/Privacy.swift
- App/ProfileView.swift
- App/ReadingViews.swift
- App/Reconcile.swift
- App/ShareCard.swift
- App/ShareStudio.swift
- App/ShopQuestionCard.swift
- App/Sidebar.swift
- App/SlideToConfirm.swift
- App/Splash.swift
- App/Theme.swift
- App/TodayAgenda.swift
- App/TodayReceivables.swift
- App/TodaySummary.swift
- App/TodayView.swift
- App/TodoListView.swift
- App/ToolCalculator.swift
- App/ToolChange.swift
- App/ToolFestival.swift
- App/ToolMoneyText.swift
- App/ToolPayCode.swift
- App/ToolQRCode.swift
- App/ToolUnits.swift
- App/ToolWeather.swift
- App/Tools.swift
- App/Trend.swift
- App/Undo.swift
- App/Voice.swift
- App/VoiceFlow.swift
- App/VoiceGlow.swift
- App/WeekStrip.swift
- App/Workbench.swift
- Tools/check_ipa.py
- Tools/test_r36.py
