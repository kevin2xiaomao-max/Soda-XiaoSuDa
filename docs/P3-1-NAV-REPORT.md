# Soda P3-1｜导航返回与栈结构 交付报告

- 基线源码包：`fd796e34`（本环境 `list_files` 共 115 个 `.swift`，与基线一致；未增删文件）。
- 范围：仅 P3-1（NAV-01 / NAV-04）；**未启动 P3-2 / P3-3 / P4**。
- 护栏：未删功能；未改 SwiftData 模型/关系、`SaveHelper`、保存与撤销、AI 确认写入；未合并 AI 会话；未改 TabView、侧栏几何/高亮、主题/材质/令牌；未改业务数据与示例数据。

## 1. 改动清单（2 个文件，最小改动）

| # | 文件 | 位置 | 改动 | 说明 |
|---|---|---|---|---|
| 1 | `MemoListView.swift` | `MemoEditorView.body`（`.navigationBarTitleDisplayMode(.inline)` 之后） | 新增一行 `.toolbar(.visible, for: .navigationBar)` + 注释 | 与 `CustomerDetailView`（`CustomersView.swift:360`）同款显式恢复导航栏；不删 `置顶` 工具项、不碰绑定与 `updatedAt` 逻辑 |
| 2 | `Workbench.swift` | `.fullScreenCover(item: $route)` → `case .customers` | `CustomersView(asPage: true)` 外包 `NavigationStack { ... }` | 与侧栏 `SidebarPageHost .customers`（`Sidebar.swift:881-883`）同构；`CustomersView` / `CustomerDetailView` / `route` 状态与关闭逻辑均未改 |

改动行数：+5 行（含 2 行注释），0 行删除，0 个新文件。

## 2. NAV-01 真机复现与验证（iPhone / iOS 27，5 次 run 内）

### 2.1 先真机复现（改动前）

- 路径：今天页 `[1] 打开侧边栏` → `[7] 备忘` → 点备忘行 `[4] 老周说下次货款走微信、已置顶、…、12月14日 20:41`。
- run #2 步骤 5–6 元素表：推入后编辑页顶部出现 **`[4] Button "返回" (16,61 44×44)`**、标题 `Header "备忘"`、置顶按钮 `[6] Button "取消置顶"`；步骤 7 截图可见左上角返回圆钮；步骤 8 `back` 正常回到备忘列表。
- **结论：在本次真机（侧栏 → 备忘 → 编辑）路径上未复现「无可见返回」**：返回按钮可见且可点，能正常回列表。
- 未单独复跑的路径：全局搜索 → 备忘结果 → `MemoEditorView`（**NOT RUN**）。
- 处理：虽未复现，仍按 P3 审计建议与客户详情同款补 `.toolbar(.visible, for: .navigationBar)` 一行（纯声明式显式保证，无行为副作用、不改业务逻辑）。

### 2.2 改动后验证（run #3 / #4）

- run #3：侧栏 → 备忘 → 点同一条备忘 → 编辑页截图：左上 `Button "返回" (16,61 44×44)` 可见、标题「备忘」、右上 `取消置顶`；步骤 8 实际点按 `[4] 返回` → 回到备忘列表（6 条完整）。
- run #4：`备忘` → `[2] 关闭备忘` → 回到今天页 → 侧栏 → `备忘`：6 条备忘（2 置顶 + 4 普通）标题/摘要/时间与原数据完全一致（12月14日 20:41 等），置顶状态不变 → **关闭再进正常、不丢状态数据**。
- 验收：进入编辑 → 可见返回 → 点返回 → 关闭备忘页 → 再进备忘页，全部 PASS（真机 + 截图）。

## 3. NAV-04 工作台客户簿导航栈

- 修复：`.customers` 路由 `NavigationStack { CustomersView(asPage: true) }`，与侧栏客户簿一致；不改客户数据/欠款算法/保存。
- 真机 run #5（改动后，工具配额第 5 次）：
  - 侧栏 `[4] 工作台` → 页面元素完整（页眉「工作台」、经营卡、今日三件事、三小格、RSS 精选、快捷）；
  - `scroll down` 一次 + 等待 700ms 后元素表：`[27] Button "催款" (16,720 106×92)` 可见；截图见工作台快捷六格（记一笔/查一下/阅读/催款/计算器/收款码）；
  - 该 run 只到滚动定位为止，**未执行到点「催款」→ 客户簿** 即已用满 5 次 run（第 6 次调用被环境拒绝：`You've run the app 5 times in this request.`）。
- **NAV-04 真机点击穿透（工作台 → 催款 → 客户簿 → 点客户行 → 详情 → 返回）：NOT RUN（run 配额 5/5 用满，如实记录）**。
- 静态依据：修复后该路由与已验收的侧栏路径 `Sidebar.swift:881-883` 完全同构；`CustomerDetailView` 已有 `.toolbar(.visible, for: .navigationBar)`（`CustomersView.swift:360`）；`CustomersView` 行 `NavigationLink` 未改；`Build succeeded`。

## 4. Build

- `build`：**Build succeeded**；工具未返回任何警告。当前文件即最后一次成功构建状态（构建后未再改文件/未再编辑）。

## 5. 交付元数据

- 改动文件：`MemoListView.swift`、`Workbench.swift`。
- 新增资产：仅本报告 `P3-1-NAV-REPORT.md`。
- Swift 文件数：**115**（与基线一致）。
- 基线源码包：`fd796e34`。
- 改动后源码包 SHA-256：**NOT RUN**（本环境无 shell / 哈希工具，无法计算；如实标注）。

## 6. NOT RUN 清单

1. NAV-04 真机：工作台 →「催款」→ 客户簿 → 点客户行进详情 → 返回工作台（run 配额 5/5 用满，第 6 次被拒）。
2. 全局搜索 → 备忘结果 → 编辑页返回路径真机复跑（未单独执行；同一 `MemoEditorView` 已加同款可见行）。
3. 改动后源码包 SHA-256（环境无计算工具）。
4. 深色 / 液态 / 纯白实色 + 降低透明度复测（本轮未触及主题，未做）。
5. 朗读实际发声、分享面板终态、AI 已连接/余额/402（延续之前 NOT RUN，本轮未触及）。

## 7. 结论

- NAV-01：真机未复现「无可见返回」（返回可见可点）；已补与客户详情同款 `.toolbar(.visible, for: .navigationBar)` 一行；进入编辑→返回→关闭→再进数据完整 PASS。
- NAV-04：已按侧栏同构最小包裹 `NavigationStack`；真机仅做到工作台滚动定位「催款」可见，点客户行穿透验证因 run 配额 NOT RUN。
- Build 无警告；未启动 P3-2/3/4；护栏全部保持。
