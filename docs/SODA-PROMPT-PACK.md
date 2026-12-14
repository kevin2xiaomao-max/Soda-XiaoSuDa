# Soda 小苏打专用提示词包

- 日期：2026-12-15
- 来源：[AI 生成界面常用修饰词手册](https://openfabrica.github.io/pstack-guide/ui-terms/)（99 组英文修饰词）+ Soda 已冻结护栏 + swiftui-motion 规范
- 用途：给 Appwright agent / ChatGPT / Codex 描述 Soda 界面时，直接复制粘贴，不再只发截图或只说「好看一点」
- 定位：这是提示词词汇表，不是设计规范本身；与用户裁决冲突时以用户裁决为准

## 当前状态提醒（写提示词前先看）

- 第一批 Tab 加号对齐：已收口冻结，不要在新提示词里顺手改动。
- 第二批 Muse 式侧边栏：2-B 整改已实施（源码包 c3aaad56），点卡关闭未实测、上下留白 32.5pt 待用户取舍，**未真机放行**；新提示词不得写成「侧边栏已完成」。
- 主题中心 B1–B6：已实施但越过批准闸门，待外部复审裁决追认/回滚，**未验收**；涉及外观的提示词先停在方案，不要默认批准下一批。
- Appwright guest 不支持 WidgetKit / ActivityKit / 扩展 / 自定义 entitlements：小组件、锁屏活动只留正式工程，禁止做假界面冒充。

---

## 一、组合公式（Soda 版）

原手册公式：1 个视觉风格 + 1 个布局 + 1 组材质色彩 + 1 条排版密度 + 1 条约束，不混用冲突风格。

Soda 版在此基础上强制加两段，缺一不可：

```text
[英文风格串] + [页面目标与内容] + [Soda 全局护栏] + [本批验收证据要求]
```

英文风格串负责让 AI「听懂想要什么感觉」，中文护栏负责守住已定案的边界，验收段负责防止报告冒充通过。

---

## 二、Soda 全局护栏（每条提示词必带，整段复制）

```text

1. 全局主题统一：首页/侧边栏/底栏/卡片/设置/阅读/小工具同色系同材质，深浅色同步切换，不允许侧栏深、首页浅这类混搭。
2. Paper 底色：深色 0x061A13，浅色 0xF7F7F1。光晕只是壁纸效果，不是主题底色。
3. 颜色分工：品牌绿只给选中态、主操作、完成态；橙色只给警告；金额中性色，不红绿涨跌式着色；不要金色。
4. 底栏：唯一原生 TabView（iOS 原生 Liquid Glass 胶囊），禁止自绘底栏，禁止整页快照残影冒充转场；第一批加号对齐已冻结，不动。
5. 玻璃纪律：同屏玻璃元素约不超过 6 个，禁止玻璃叠玻璃，状态标签用实色；材质只两档 frosted（原生 Material）/ solid（不透明背板），禁止 Gaussian/UIBlurEffect 第三档；Reduce Transparency 或省电降级时切 solid 并显示原因。
6. 隐私红线：营业额、利润、客户电话与地址不进锁屏、小组件、分享卡；分享卡只含汇总与提醒，不含客户联系方式。
7. AI 诚实：本地规则解析不包装成真 AI；任何 AI/语音/图片解析结果必须经确认卡由用户确认后才写账。
8. 性能：冷启动只建 Today 页，其他页与侧边栏按需创建且保留状态；壁纸降采样+缓存，不阻塞首帧；禁止全卡实时 blur；禁止删功能、弱化动画、全局 opacity 掩盖问题。
9. 无障碍：Reduce Motion 时动画降级为透明度变化；点击区域至少 44pt；图标按钮要有无障碍标签；支持 Dynamic Type 大字号不截断关键金额。
10. 批次纪律：一批一目标，15–25 步内完成；性能/启动/主题等高风险区先只读检查、等批准再改；报告必须附 Build 结果、深浅色截图、改动文件清单，跑不了的写 NOT RUN，不许用点按冒充手势通过；最终放行权在用户，agent 不得自行宣布批次通过。
```

---

## 三、英文修饰词精选（只留对 iOS 有用的，并翻译成 SwiftUI 说法）

### 3.1 视觉风格（一次只选一个，名字后必须跟特征词）

| 英文风格串 | SwiftUI 落地说法 | 用在 Soda 哪 |
| --- | --- | --- |
| Apple HIG style, iOS native aesthetic, generous whitespace, frosted glass, soft depth, squircle corners | 原生组件优先、大圆角、留白、Material 毛玻璃分层 | 默认基底，几乎所有页面 |
| Liquid Glass style, translucent refractive surfaces, floating glass controls, dynamic highlights | 原生液态玻璃控件浮于内容上；工具理解不一致，必须同时写清特征并守玻璃纪律 | 底栏胶囊、悬浮按钮、侧栏浮卡 |
| Stripe-inspired, crisp white background, ultra-refined typography, subtle drop shadows | 干净可信、阴影细腻、数据排版精确 | 经营报告、金额与对账页 |
| Notion-style, document-first UI, minimal chrome, block-based content | 文档感、少边框工具栏、块状内容 | 备忘、阅读、RSS |
| High-density pro UI, compact spacing, crisp micro-typography | 紧凑行高、等宽数字对齐、一屏信息量大 | 经营明细、客户列表（慎用，勿牺牲可读性） |
| Swiss editorial style, strict grid alignment, high contrast | 严格对齐、排版对比强、无多余装饰 | 分享卡、官网落地页 |

**明确不用**（与 Soda 定位冲突，不要写进提示词）：新粗野主义（粗黑描边硬阴影）、新拟态（对比度低）、拟物皮革金属、粘土软 3D、复古像素、科幻 HUD、终端 TUI、Material Design 3（那是安卓语言）、shadcn/Tailwind 一整套 Web 技术栈词。

### 3.2 布局

| 英文 | 落地说法 |
| --- | --- |
| Bento grid layout, modular asymmetric cards, uniform gutter spacing | 便当盒网格：模块化不等大卡片、统一间距；工作台、经营概览 |
| Floating bottom dock, detached pill navigation bar | 悬浮胶囊底栏——Soda 用原生 TabView 实现，不自绘 |
| Mobile bottom tab bar, bottom sheet, safe-area padding | 底部标签栏 + 底部弹层 + 安全区；记一笔、AI 确认卡走 sheet |
| Side drawer / slide-over panel | 侧边抽屉；Soda 侧边栏是 Muse 式浮卡（主页面+底栏整体缩小右移），不是普通抽屉，写提示词时按第二节护栏+第五节侧栏模板描述 |
| Dashboard grid, top KPI row, primary chart + breakdown panel | 顶部指标行 + 主图表 + 拆分面板；经营报告页 |
| Centered single-column layout | 居中单栏；设置二级页、长表单 |
| Masonry grid, variable height cards | 瀑布流；仅灵感/图库类，经营数据不用 |

### 3.3 材质、边框、光影（细边框和阴影只选一种分层方式，别都写重）

- `1px hairline borders, subtle dividers, no heavy drop shadows` → 极细分隔线代替厚重阴影，列表页默认。
- `Soft diffused elevation, multi-layered ambient shadows` → 卡片轻浮起，首页经营卡可用，克制。
- `Subtle top inner highlight` → 暗色模式卡片/按钮顶部内高光，提质感。
- `Consistent border radius scale` → 统一圆角规格（Soda 现行约 24/32 两档），禁止每张卡一个圆角。
- `Subtle film grain / paper noise` → 纸纹噪点减塑料感；与 Paper 主题契合，可小面积试，性能先行验证。
- 不用：径向霓虹微光、弥散彩色渐变底、渐变描边发光——容易滑向 AI 味，与品牌绿分工冲突。

### 3.4 色彩

- `Warm off-white background, charcoal text` → 暖白底+炭黑字，对应浅色 Paper 0xF7F7F1。
- `Monochrome neutral palette with a single accent color` → 中性灰阶+单一强调色（品牌绿），最不容易出错。
- `Semantic status colors, WCAG AA contrast` → 语义色（成功/警告/错误）+ 对比度达标；橙只警告与此一致。
- `Support both light and dark themes via design tokens` → 明暗双主题走 token，不写死颜色；对应主题中心。
- `60-30-10 color rule` → 主/辅/强调比例控制，检查一页是否绿得过头。
- 色值只对代码类工具有效；给图像生成工具不要指望它按色值出图。

### 3.5 排版与密度（留白和紧凑二选一）

- `Tabular numbers, right-aligned metrics` → 等宽数字、金额右对齐，数字变化不跳动；经营页必填。
- `Generous whitespace, airy padding, 8px spacing grid` → 大留白、8pt 间距网格，防挤成一团。
- `Clear type scale, consistent hierarchy` → 固定字号阶梯，禁止随手写字号；中文用系统字体（苹方），不指定花哨字体。
- `Compact density, tight line-height` → 仅明细列表，首页不用。

### 3.6 组件与状态（状态不点名就不会生成）

- 必点名：`Skeleton loading / Empty state with clear CTA / Toast`、`Segmented control / Pill-shaped tabs`、`Filter chips`、`Sparkline mini-charts / Status badge`。
- 每控件六状态：`Hover, active, focus, disabled, loading, error states for every control`（iOS 语境读作：按下、高亮、禁用、加载、错误、完成）。
- 表格类逐项写：排序、筛选、分页、多选，少写一项就少一项。

### 3.7 防 AI 味约束（代码类工具直接写 avoid 有效）

```text
Avoid generic purple-blue AI gradients and oversaturated neon glows.
No heavy drop shadows, no decorative blobs, no unnecessary icons.
Use realistic domain-specific copy and metrics, no Lorem Ipsum.
Maximum 2 font families and 1 accent color, strict alignment.
No emoji as icons (use SF Symbols), no centered-everything layout.
No gradient text, no glassmorphism unless asked. Don't wrap everything in cards.
```

Soda 追加：`No gold accents. Amounts stay neutral, never red/green.`（不要金色；金额中性不红绿。）

---

## 四、动效提示词（swiftui-motion 规范）

```text

- 原生动画优先：快速状态变化用.snappy，布局变化用.smooth，自定义弹簧.spring(response: 0.35, dampingFraction: 0.85)；.bouncy 少用。
- 共享元素转场用 matchedGeometryEffect（同 id、状态变化包在 withAnimation 里），禁止整页快照残影。
- 数字变化用.contentTransition(.numericText())；SF Symbol 切换用 symbolEffect /.contentTransition(.symbolEffect(.replace))。
- 列表入场可 staggered（依次入场），但冷启动首帧不做叠层淡入（开屏淡出+首页淡入+壁纸延迟淡入的叠层禁止加回）。
- 滚动效果用 scrollTransition（缩放/透明度随 phase），禁止对大列表动画 frame，只动画 offset 与 scaleEffect。
- 触感：选择用.sensoryFeedback(.selection)，完成用.success，吸附用.impact(weight:.light)。
- Reduce Motion 开启时全部降级为透明度变化；手势必须跟手（统一 progress 驱动），动画中段不得重影叠字；手势验收必须真机录屏，点按不算手势通过。
```

---

## 五、页面模板（复制后填即可）

### 5.1 首页 Today

```text
目标：
风格串：Apple HIG style, iOS native aesthetic, generous whitespace, frosted glass, soft depth, squircle corners; Bento grid overview cards; warm off-white / deep ink-green Paper background; tabular numbers for amounts.
内容：大标题与侧边栏+麦克风胶囊同行；今日经营卡为第一焦点（金额中性、品牌绿只给主操作）；待办/日历/备忘入口层级分明；用真实感虚拟经营数据，禁止 Lorem Ipsum。
+ 第二节全局护栏 + 第四节动效约束
验收：Build 成功；深/浅色首页截图各一张；冷启动只建 Today 的证据；改动文件清单；未跑项标 NOT RUN。
```

### 5.2 侧边栏（Muse 式浮卡）

```text
目标：
效果定义：打开时主页面与底部 Tab 胶囊整体一起缩小右移成圆角浮卡，侧栏独立浮于前景，Spring 开合；关闭后精确恢复原位。
几何：侧栏约占屏宽 78–80%，卡片 scale 约 0.92，右侧只露一截，卡片与侧栏视觉重叠约 8–12pt；同一 CardMetrics 公式驱动页面与底栏；数值冲突时报数值等裁决，禁止变形凑数。
手势：边缘右滑打开、左滑/点卡片关闭，全部跟手、统一 progress；透明收起层不得吞手势；动画中段无重影。
+ 第二节全局护栏 + 第四节动效约束
验收：真机录屏完整开合过程（打开/点卡关闭/左滑关闭/边缘打开各一次）+ 深浅色截图；手势未实测必须写 NOT RUN，不得宣布收口。
```

### 5.3 经营报告

```text
风格串：Stripe-inspired, crisp background, ultra-refined typography, subtle drop shadows; dashboard grid with top KPI row, primary chart + breakdown panel; tabular numbers, right-aligned metrics; semantic status colors with AA contrast.
口径：毛利=收入−成本类支出，同时展示经营净额；样本不足 8 天不下结论并注明按期间进货成本估算；金额中性不红绿，橙只警告。
状态：加载骨架、空数据、样本不足三种状态都要有界面，不许只做正常态。
+ 第二节全局护栏
验收：深浅色截图；金额对齐与大字号不截断；口径文案逐字核对。
```

### 5.4 记一笔 / AI 确认卡

```text
风格串：Apple HIG style, bottom sheet with detents, generous whitespace, single accent color; amount entry with numeric text transition.
流程：文字/语音/图片解析结果先进确认卡，用户确认后才写账；本地规则解析不冒充真 AI；电话地址脱敏显示。
动效：金额变化 numericText 过渡；确认成功 sensoryFeedback.success；滑动确认可借 Sipwave 式反馈，不借代币与地图。
+ 第二节全局护栏 + 第四节动效约束
验收：解析错例时确认卡可改可弃；未确认不写账的证据；深浅色截图。
```

### 5.5 设置 / 外观（主题中心）

```text
风格串：Notion-style minimal chrome, centered single-column, grouped list; light/dark themes via design tokens.
规则：入口设置→外观二级页，不改现有布局格；外观 system/light/dark（默认 system），材质 frosted/solid 两档（默认 frosted）；预览只用卡级样张，不新增整屏模糊、不改壁纸系统；solidPanel 与侧边栏独立实色例外保留。
注意：主题 B1–B6 待复审裁决，本模板只用于方案讨论，未批准不得实施新批次。
+ 第二节全局护栏
验收：跟随系统真实深色切换证据；冷启动首帧无闪色；Reduce Transparency 降级 solid 且显示原因。
```

### 5.6 分享卡（给家人看的）

```text
风格串：Swiss editorial style, strict grid alignment, high contrast, one accent color; card layout with clear hierarchy.
内容：今日经营/待办/下货提醒三样式；只含汇总与提醒，禁止客户电话、地址、利润明细；节日主题可换（圣诞深松绿/春节红/元宵橙/中秋蓝灰/端午青绿），无金色。
+ 第二节全局护栏
验收：三样式深浅色截图；逐项核对无隐私字段。
```

### 5.7 空状态 / 骨架 / 异常态（每页必备，单独成批时用）

```text
目标：为补齐 skeleton loading、empty state with clear CTA、error state with retry。
风格串：Apple HIG style, minimal chrome, single accent color, no decorative blobs.
文案：贴近业务的真实中文文案，说明下一步动作；禁止 Lorem Ipsum、禁止 emoji 当图标（用 SF Symbols）。
+ 第二节全局护栏
验收：三状态深浅色截图；空态按钮可点且去向正确。
```

### 5.8 开屏 / 版本更新

```text
规则：绿色开屏（图标+名+「经营 · 助手 · 阅读」）；首启可跳过、设置可重看、记录完成状态；新增功能开启时才进版本更新内容，更新说明只弹一次；Reduce Motion 降级；不阻塞主线程与冷启动；禁止开屏淡出+首页淡入+壁纸延迟淡入叠层。
+ 第二节全局护栏 + 第四节动效约束
验收：冷启动录屏无黑帧无叠影；跳过/重看/只弹一次三路径证据。
```

---

## 六、给不同对象的分发方式

- **Appwright agent（手机端编码）**：发中文完整队列——顺序、每项编译检查点、40 步上限内单目标、全局护栏、验收证据、导出源码与汇报入口，一次写全，不发缩略版；agent 在跑时不往运行中任务叠指令，只排下一块。
- **ChatGPT / Codex（方案与复审）**：附 GitHub 链接 + 报告路径 + 真机录屏/截图 + 本包第二节护栏；明确请其裁决什么（几何公式/手势方案/追认或回滚），不要只说「看看」。
- **图像生成工具**：只留风格、材质、氛围词；色值和类名删掉；否定要求写进 negative prompt 栏；精确图形（图标等）不用 AI 生成图，走 Figma/矢量手绘。
- **Rio 审查**：代码+截图+录屏联合评审，定位到具体文件；查字体写死、无障碍标签、状态覆盖、NOT RUN 是否被冒充通过。

## 七、一页速查：五种常用组合

1. **日常小改**：Apple HIG 风格串 + 页面目标 + 全局护栏 + 深浅色截图验收。
2. **新页面**：风格串 + Bento/单栏布局 + 状态三件套（骨架/空/错）+ 真实虚拟数据 + 护栏。
3. **动效批次**：效果定义 + 几何/弹簧参数 + 跟手要求 + 真机录屏验收 + Reduce Motion 降级。
4. **性能批次**：先只读审计后批准；隔离实验单变量；报峰值/稳态数字与方法，相关不等于因果；禁删功能换稳定。
5. **视觉评审**：参考图即标准答案 + 逐段看录屏开合全过程 + 对照护栏逐条核 + 问题定位到文件。

---

*维护规则：新裁决（几何、颜色、闸门状态）先更新第二节护栏与状态提醒，再发新提示词；过期参数（如旧侧栏 228pt/scale 0.80）不得再出现在新提示词里。*
