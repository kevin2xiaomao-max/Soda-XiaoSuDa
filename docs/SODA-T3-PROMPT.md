Soda 小苏打｜T3 主题中心收口 + 六组合实测补齐

一、本批目标
主题重构的收口批：清掉旧玻璃主题系统（GlassTheme / GlassTier / GlassThemeCenter），只保留 T0–T2 的新体系（ThemeTokens + .themeSurface 三材质），并把 T2 未完成的实测格子补齐。本批不重新设计页面，不改材质矩阵，不改页面背景。

二、当前基线
* 源码基线：53adf57（源码包 46136497，114 Swift）。
* T0 令牌、T1 背景统一、T2 三材质（代码层面通过，完整实测待补）、T4 壁纸/节日退役均已完成。
* 已裁决：solidPanel 保持实色不吃材质；.glassCard 兼容外壳保留、不做字面改写（内部已统一调 .themeSurface）。
* T2 实测状态：浅色 Liquid→Frosted PASS；浅色 Solid、深色三材质、冷启动保持、Reduce Transparency 均为 NOT RUN。本批补测，未实测不得改 PASS。

三、最高优先级保护规则
以下禁止修改：
1. SwiftData 模型、持久化、业务逻辑、AI 调用链、Keychain、确认后写入机制。
2. T0 令牌数值、材质枚举、解析矩阵（normalCard 分档规则）。
3. T1 页面背景入口。
4. 2-C0 侧栏结构与几何、原生 TabView 与加号。
5. visualQuality 旧键及只读兼容映射：继续保留到 Final，本批不删除、不改写、不清理迁移逻辑，不得自行判断所有用户已迁移。
6. 用户已有的外观/材质持久化设置（soda.theme.* 新键一个不动）。
禁止借收口顺手重构页面或删功能。

四、现状（已核实，审计时对照）
旧系统残留共 36 处引用、4 个文件：
* GlassThemeTokens.swift（403 行）：GlassTheme{off,atmos}、GlassTier、GlassSpec、GlassThemeResolver、GlassThemeStore（键 glassTheme / glassTheme.schemaVersion / glassTheme.enabled）。
* GlassThemeCenter.swift（307 行）：不可达预览页，仍在用 GlassBackdrop。
* Glass.swift：GlassBackdrop 定义本体（页面实际调用已为 0）；solidPanel 的阴影深度走 GlassThemeResolver.spec(tier:.modal)。
* App.swift：GlassThemeStore.shared + .environment(\.glassTheme) 注入。

五、任务一：旧系统清理（先审计后删）
1. 审计：逐条列出 36 处引用的处置（删定义/删调用/改走新体系），清单进报告再动手。
2. GlassThemeCenter.swift：确认无任何入口可达后整文件删除；若发现入口，先报告再决定，不许悄悄删入口。
3. GlassBackdrop 定义：页面调用为 0 后删除定义本体及只服务于它的辅助代码；删除前全局搜索确认无实际调用（定义与注释不算）。
4. solidPanel 阴影深度：改走固定值或新令牌（保持当前视觉：elevated 时 opacity 0.18 / radius 26 / y 12 的等价效果），不得改变弹层实色面与可读性；改完截图对比。
5. GlassThemeTokens.swift：GlassTheme/GlassTier/GlassSpec/GlassThemeResolver/GlassThemeStore 及 glassTheme 环境值全部删除；App.swift 的注入与 State 一并摘除。
6. 旧键 glassTheme / glassTheme.schemaVersion / glassTheme.enabled：本批只允许审计，不授权删除旧键及其持久化数据。即使当前源码没有读取方，也只记录为待清理项，保留到 Final 统一处理。不得在启动时清除、迁移覆盖或重置这些键。源码没有读取方不代表历史用户设备上没有这些键，主题收口不顺便承担用户偏好数据清理。
7. 清理后全局搜索 GlassTheme/GlassTier/GlassBackdrop/glassTheme，Swift 内残留为 0（注释里提及历史的也要清或改写为新体系说法）。

六、任务二：六组合实测补齐（真实证据）
逐格实测并截图，核心卡片（首页经营卡+普通卡）入镜。六组合截图必须是同一页面、同一组卡片在不同材质下的效果（建议固定首页、同一滚动位置），不能用不同页面的截图拼成测试通过证据；每张截图注明外观+材质组合。
1. 浅色 Liquid、浅色 Frosted、浅色 Solid（Solid 重点验不透底）。
2. 深色 Liquid、深色 Frosted、深色 Solid。
3. 材质切换即时生效（不重启，连续截图或录屏）。
4. 冷启动保持：选定组合杀掉重开，设置与表现一致。
5. Reduce Transparency：开启后全 Solid、关闭后恢复原选择，且不写持久化。
6. AI/数据冒烟：记一笔走确认卡保存、待办勾选、侧栏开合各一次。
做不到的格子如实写 NOT RUN 并说明原因（工具限制/配额），不得用代码推导冒充实测 PASS。

七、任务三：兼容配置审计
盘点全部主题相关持久化键，逐键写：键名、当前读写方、是否仍被读取、处置（保留/删除/留 Final）：
* soda.theme.appearance / soda.theme.material / soda.theme.schemaVersion（新体系，保留）。
* visualQuality（只读映射，保留到 Final，本批不动）。
* glassTheme 三键（旧体系，只审计不删除，记录为 Final 待清理项；不得启动清除/迁移覆盖/重置）。
* accent.customLight/Dark（自定义强调色，保留）。
审计结论进报告。本批不删除任何持久化键；所有待清理键只登记，Final 统一处理。

八、验收标准
* Build 成功，无新增警告；冷启动、页面切换、侧栏开合正常。
* 全局搜索旧系统符号残留 0（贴搜索结果）；改动文件清单与 diff 一致。
* 六组合截图齐全（同一页面同一组卡片）或 NOT RUN 有说明；Solid 不透底有截图证据；旧键 glassTheme 三键仍保留未删（报告登记为 Final 待清理）。
* solidPanel 改前改后截图对比，弹层可读性不回退。
* visualQuality 与只读映射仍在（贴代码位置）；soda.theme.* 设置未被重置（冷启动保持实测证明）。
* notes.md 更新：T3 完成范围、主题段状态（T0/T1/T2/T3/T4 各自状态如实写）、Final 保留项清单（visualQuality、2-C0 真机人工项、P 段隐私）。
* 导出源码包与 SHA-256。

九、停止条件
出现以下情况立即停止对应修改并报告，不扩大范围：
* 删除旧系统需要改动材质矩阵、令牌数值或页面背景。
* 发现 GlassThemeCenter 仍有可达入口。
* 发现旧键仍被真实页面读取。
* 清理会重置用户外观/材质设置。
* 必须动 visualQuality 才能继续。

步数控制：单批跑不完停在编译通过状态交阶段报告，优先顺序为任务一清理 > 任务二实测 > 任务三审计表（审计可在清理前先做清单部分）。
