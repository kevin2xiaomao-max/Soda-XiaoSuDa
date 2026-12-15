# Soda 小苏打（1.0.0）
SwiftUI+SwiftData 经营助手，全中文，语音输入。@main ShopkeeperApp。

## 交付格式（硬约定）
结尾一个 ``` 块，≤15 行：改动文件／关键数据／结论／待批准。原始表正文不进块。不写「回滚」「状态」行。

## 底座（禁止改）
Paper 浅#F7F7F1/深#061A13 只读；ThemePalette 浅bg #FFFFFF/深#0B0F0E、surface #FFFFFF/#161B19；Radius 12/24/32。底栏＝唯一原生 TabView。材质 液态/毛玻璃/纯白实色；外观 系统/浅/深。`.themeSurface`：liquid→keyCard liquid、normalCard frosted、floatingCapsule liquid、listRow solid；frosted→除listRow全frosted；solid→全solid；降透明度→全solid。冻结骨架：整窗卡375×812、侧栏78%、scale0.92、重叠10；Spring 0.42/0.86。侧栏底=PageBackgroundFill不套玻璃；玻璃仅4浮动胶囊。侧栏AI助手→AIView；Key 在 AIKeychain 只显后4位。

## 已验收
V1 Today / V2 经营 / V3 待办 / V4 日历（assets/*-REPORT.md）。
V5 四模块 + 客户搜索汇总口径（五项全 PASS）+ 演示数据重写：`V5-Customers-REPORT.md`。
V5 修复｜示例数据载入安全（P0）：`V5-SeedSafety-REPORT.md`。

## 当前实现（示例数据 · 已改追加制）
`SampleSeed.append(into:) -> Outcome { added / alreadyThere / failed }`：
- 不做任何 `BackupFile.wipe`；只 insert。**全项目唯一 wipe 调用在 ProfileView.clearAll**。
- 重复守卫：账本已含特征账目（note「三月整月批发货款」& 42800）或演示客户名命中 ≥2 → `.alreadyThere` 不写。
- 同名客户复用（demoCustomer 取已有 Customer，不新建不改资料）；插入统一走 `track()` 并登记 `undo` 闭包。
- 失败：`undo.forEach` 删本批新增 → `try context.save()` → 再失败 `context.rollback()` → `.failed`。
- `ProfileView.seedSample()`：`.added`→seeded=true；`.alreadyThere`→seeded=true 不写；`.failed`→不动标记。
- 有数据时点「载入示例数据」先弹 `confirmationDialog`「载入示例数据？」（追加载入 / 算了）；空账本直接载入；仍 `.disabled(sampleLoaded)`。
- `hasAnyData` = customers/entries/todos/memos/deliveries/rules 任一非空（新增 @Query todos/memos/deliveries）。

## 演示数据（未改字段）
待收 ¥57,755.30、逾期 4 笔；8 客户（小陈水果摊 96/15天、王家阿婆 半月结 1280/6天、老周 月结 42800/2天、张阿姨 周结 358.8/1天、南桥中学食堂 月结 12600、刘记面馆 620.5、锦绣花园 现结 已结清 8400、幸福里 季结 已结清 2330）；账 15（今日支 3,343.50）；待办 8；配送 6；备忘 6；规则 1。

## 工具坑
run 5次/请求用满即拒；必须先 build 才能 run；每 run ≤8步、≤3图；tap 必须带 id；**confirmationDialog/alert 的按钮对 run 无效**（弹层能出现，点「全部清空」no effect）⇒ 需要弹层交互的验收一律 NOT RUN。设置页滚动后 id：导出CSV[5] 备份[6] 示例[7] 清空[8] 脚注[9]。路径：侧栏[1]→设置[12]/客户簿[8]。

## 当前数据
演示数据已载入（seeded=true，示例行禁用）；金额隐藏关；浅色＋毛玻璃；今天 支出 −¥3,343.50、待收 ¥57,755.30、4 单待送。
