# P3-3｜侧栏高亮同步 + 导航专项收官报告

基线源码包：965fc7d0 ｜ 版本：1.0.0 ｜ Swift 文件：116（未增删）
护栏：未删功能；未合并 AI 会话；未改 TabView／侧栏几何（78%／0.92／重叠10）／主题材质令牌；未改 SwiftData 保存／SaveHelper／AI 确认写入；未启动 P4。

## 1. 审计（Tab／侧栏／子页状态）

- 既有高亮来源共 3 处读取同一语义：`AppShell.lastOpened`（内存 + `sidebar.lastOpened`）、`SidebarView.init` 从 UserDefaults 预填、`SidebarView.activeEntry`（@State，供拖动预览）。
- 旧同步点仅 `onAppear` 与 `onChange(of: shell?.sheet)`；而 8 个侧栏条目走 `shell.open` 写的是 `page`（`sheet` 保持 nil），故页面进出后内存中的 SidebarView 不重新同步。
- `syncActiveEntry` 旧实现找不到映射时 `guard return`：设置（`.settings`）／记一笔（`.entry`）打开后，当前仍在树上的 SidebarView 会保留旧行「假高亮」；重开后又因 init 读 `lastOpened=settings/entry` 无映射而变成无高亮（前后不一致）。
- 切底栏 Tab（含工作台经营大格→经营页）不改 `lastOpened`，侧栏重开仍挂着上一个侧栏行。
- 未改设计行为：搜索胶囊 `openSearch()` 不改 `lastOpened`（源码注释明示）；侧栏内纵向拖动只移动胶囊不激活；外部重复入口（经营→客户簿、待办→备忘）不改 AppShell，本批未动。

## 2. 最小修改（不新增状态源）

| 文件 | 改动 |
|---|---|
| `Sidebar.swift` | ① `AppShell` 新增 `clearRecentSidebarEntry()`：清 `lastOpened` 并移除同一个 `sidebar.lastOpened` 键（不新增键/状态）。② `SidebarView.syncActiveEntry()` 改为 `sheet = shell?.sheet ?? shell?.lastOpened` 后**显式赋值**映射结果（无映射→nil），不再保留旧胶囊。③ 同步监听由 `onChange(of: shell?.sheet)` 改为 `onChange(of: shell?.lastOpened)`（唯一来源；`open()` 对 entry/页面都写它）。 |
| `ContentView.swift` | `.onChange(of: shell.tab)` 中在 `VoiceReader.shared.stop()` 后调用 `shell.clearRecentSidebarEntry()`；切 Tab（含工作台→经营明细）后侧栏不残留上一个侧栏行高亮。 |

未改行几何/动画/材质/主题；未改 `SidebarEntry` 映射表；未新增 Swift 文件。

## 3. 补测结果（真机 run，5/5 次用满）

1. **首次介绍完成跳过重启 — PASS**
   - 临时在 `ContentView.task` 加一次性清 `seenVersion` 的取证代码（标 `TEMP-VERIFY P3-3`），build 后 run：介绍在守卫放行后弹出 → 点「开始记账」→ 返回「今天」页。
   - 删除临时代码并重新 build（全工程 grep `TEMP-VERIFY` 0 命中）后运行：等待 8 秒无介绍弹出，随后成功打开侧边栏 → 重启跳过 PASS。
2. **守卫并发（NAV-02）— PASS**
   - 首次介绍待弹窗口（启动 5 秒 + 700ms 落定）内打开工作台整屏页；等待约 4 秒跨过触发点，元素表仍为工作台，介绍未并发弹出。
   - 关闭工作台 1.5 秒后介绍出现在同一屏（仅一张），未重复；关闭后不再弹。
3. **NAV-04 客户簿穿透 — PASS**
   - 路径：侧栏 → 工作台 → 快捷「催款」→ 客户簿 → 点「小陈水果摊」→ 详情页（可见「返回」、记一笔／排配送／打电话／看账目、往来 1 笔、累计成交 ¥96.00）→ 点返回 → 回到客户簿列表。为 P3-1 遗留项补齐真机证据。
4. **NAV-03 — 保留不加 guard（按指示）**
   - 理由：灵动岛提示条为全自绘 SwiftUI 胶囊，与 Live Activity 无关；300ms 窗口需点胶囊后在 300ms 内再触底栏「＋」，属低概率双触点、无产品必要；保留现状，不新增守卫代码。

## 4. 全局回归矩阵

| 项 | 结果 | 依据 |
|---|---|---|
| 侧栏高亮：子页进出 | PASS（真机） | 工作台进入→关闭→重开侧栏，截图见工作台绿色选中胶囊（run2 step6）。 |
| 侧栏高亮：设置清空/重开 | PASS（真机） | 设置打开后重开侧栏无高亮（初始化映射 nil）；run3 step2 截图无选中胶囊。 |
| 侧栏高亮：Tab 切换清空 | PASS（源码）／真机 NOT RUN | `onChange(shell.tab)` → `clearRecentSidebarEntry()`；run 元素表工作台经营大卡标签超 80 字无法 tap，Tab 条不入元素表。 |
| 子页进出（工作台/客户簿） | PASS（真机） | 进入/关闭/重开均正常；客户簿详情往返见补测 3。 |
| TabView／四页 | 仅今天页真机复测 PASS；待办/日历/经营本轮未改、NOT RUN | 未触碰四页布局与数据；Build PASS。 |
| 备忘／配送／工具 | NOT RUN（本轮未改） | 代码路径未动；P3-1 备忘返回与 P3-2 配送页面已有前轮证据。 |
| AI 入口（侧栏／加号／晨报／计算器／工作台） | NOT RUN（本轮未改） | 未改 AIView／AIConfig／AI 会话与确认写入。 |
| 详情／编辑／返回 | 客户详情 PASS（真机）；备忘编辑 NOT RUN | 客户详情返回可见可用；MemoEditor 未改。 |
| 日历新增 | NOT RUN（本轮未改） | P3-2 已真机 PASS，本轮未触碰 CalendarView。 |
| 守卫（NAV-02） | PASS（真机并发 + 重启跳过） | 见补测 1、2；13 处 `presentationBlocker` 未改。 |
| NAV-03 | 保留（不加 guard） | 见补测 4。 |
| 构建 | PASS | 临时取证版与还原后最终版均 `Build succeeded`；最终构建后未再改 Swift。 |

## 5. 截图（run 返回）

- run2 step6：侧栏打开，工作台行带品牌绿图标 + 实色选中胶囊（子页关闭后重开高亮正确）。
- run3 step2：侧栏打开，无任何行高亮（上一项为设置，映射为空）。
- run3 末帧：工作台催款进入客户簿列表（6 位欠款 + 2 位已结清）。
- run4 step6：首次介绍页；末帧：完成「开始记账」后回到今天页。
- run5 step7／末帧：客户详情页（小陈水果摊）与返回后客户列表切换动画帧。

## 6. NOT RUN

- 源码包 SHA-256（本环境无 shell／哈希工具）。
- Tab 切换高亮清空真机点击（工作台经营大卡 label 超 run 工具 80 字上限且非 Button 元素，Tab 条不入元素表）；仅源码级验证。
- 四页其余三页、备忘／配送／工具页面、AI 五入口、日历新增、MemoEditor 返回的本轮真机复跑（均未改动）。
- 深色／液态／纯白实色 + 降低透明度复测。
- NAV-03 300ms 并发窗口真机复现（按指示保留现状不修）。
- 朗读发声、分享面板终态、AI 已连接/余额/402（延续既有 NOT RUN）。

## 7. 结论

- 侧栏高亮：改为单一 `AppShell.lastOpened` 同步，覆盖页面进出、设置/记一笔清空、侧栏重开；切 Tab 清空高亮；未新增状态源、未改几何主题。
- 补测三项（首次介绍完成跳过重启、守卫并发、NAV-04 穿透）全部真机 PASS；NAV-03 按指示保留并记录理由。
- Build PASS；Swift 116；SHA-256 NOT RUN。
- **是否收官：是**——P3-3 完成，P3 导航专项（P3-1／P3-2／P3-3）连续收官；P4 未启动。**完成，停止，交复审。**
