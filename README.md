# Soda 小苏打

实验测试软件，性能整改中。

## 最新版本

- **2026-12-15 15:41 最新源码包 `ae241ff3`**（112 Swift 文件，sha256 `ae241ff353b06f8d…`）
  - T3 主题收口：删 GlassThemeTokens/GlassThemeCenter 两文件与 GlassBackdrop 定义，旧系统 Swift 残留 0；solidPanel 阴影固定 0.18/26/12
  - 旧键 glassTheme 三键只审计不删除（Final）；visualQuality 保留
  - 实测：浅色 Frosted 本批截图 PASS、浅色 Liquid 前轮 PASS；浅色 Solid/深色三材质/RT/冷启动新格 NOT RUN（run 配额）
  - T3 补测（只测不改，0 Swift 改动，报告 docs/T3-TEST-REPORT.md）：六组合 3/6 本轮 PASS（浅色纯白实色、深色液态、深色纯白实色，今天页同卡），冷启动保持 PASS，设置已恢复浅色+毛玻璃；浅色液态/浅色毛玻璃/深色毛玻璃/切换连拍/solidPanel 弹层 NOT RUN（run 配额），RT 需真机人工

## 历史版本

- 2026-12-15 15:31 最新源码包 `46136497`**（114 Swift 文件，sha256 `4613649720b9e6ca…`）
  - T2 三材质落地：新增 normalCard 档与完整解析矩阵，glassCard/glassControl/cardRow/heroCard/liquidCard/BentoStatCard/IslandToast 全部收口 .themeSurface，页面直连 GlassBackdrop=0
  - Perf 壁纸采样钩子清理（700→592 行）；visualQuality 保留至 Final
  - NOT RUN：浅色 Solid、深色×三材质、冷启动保持、Reduce Transparency、AI/数据冒烟；T3 未做

- 2026-12-15 15:13 最新源码包 `7930976e`**（114 Swift 文件，sha256 `7930976e70269d15…`）
  - 含 2-C0 侧栏结构、S 设置原生列表、T0 主题令牌、T1 页面背景统一（浅 #FFFFFF / 深 #0B0F0E）、T4 壁纸库与节日主题整体退役（删 6 文件、schemaVersion 1→2 清理旧键）
  - 待批准：Perf.swift 壁纸采样钩子清理、旧 visualQuality 键清理；2-C0 真机人工项留 Final 回归

- 2026-12-15 00:34 最新源码包 `c3aaad56`**（117 Swift 文件，sha256 `c3aaad56610e91d6…`）
  - 含第二批整改 2-B：Muse 式侧边栏几何（侧栏 78%、scale 0.92、右侧露出约 92.5pt）、统一时间线驱动卡片与底栏、点卡/左滑关闭、左缘右滑打开
  - 含 2026-12-15 修复：「＋」强调色同会话刷新、端午脏值清理
  - 待真机人工补验：点卡关闭、左右滑跟手录屏、开合中间帧、深浅色、上下留白 32.5pt 取舍
  - 报告：`Soda 小苏打/Assets/BATCH2B-GEOMETRY-REPORT.md`

- 2026-12-14 20:59 源码包 `59be2d8`（116 Swift）
- 2026-12-14 07:16 源码包 `644f64dd`，Batch 3D-2 浅色 dawn 复测后
