# P2｜AI 配置隐私 留档（单独一批，不揉进 P1 提交）

基线源码包：8f7a8289（保留对照）。护栏：`AIKeychain` 读写实现、Bearer 头、各 AI 请求链、确认写入与账本存储一字未改；未删功能；未动主题与侧栏。

## 一、改动清单（P2 批）

| 文件 | 改了什么（只动显示） |
|---|---|
| AISettingsSection.swift | API Key 行只显「后 4 位 XXXX」+ 无障碍读法；输入用 SecureField；保留 更换 / 保存 / 取消 / 清除 Key 全流程；整段 `.privacySensitive()`；离开页面清掉草稿 Key 并复位编辑态。余额默认折叠为一行「已隐藏 · 点开查看」（不支持查询写「不可查询」）；点开才拉一次、才显示 `AIWalletCard` 数字；离开本页把余额重新藏回。测试连接只回状态码级结论，不显请求/响应正文 |
| AIWallet.swift | `AIWalletLine` 余额默认只给「DeepSeek 余额 •••• · 点开查看」，点一下才露数字、离开页面 `onDisappear` 复位；`AIWalletCard` 只在用户主动展开后渲染（未查到/不支持不画 ¥0 或「—」） |
| AIView.swift | 低余额轻量提醒不再显示具体余额数字（改为指路到设置→AI 服务→余额）；「今天收入」本地回复、AI 回复正文、改账对比走遮罩，避免回复里带出金额 |

## 二、三项要求逐条

1. **Key 只显后四位**：设置内只出现 `AIKeychain.last4(savedKey)`；完整 Key 只在 `AIKeychain.read()` → 请求头里用，不上屏、不进 `print`/`NSLog`（全项目 `print` 仅 `VoiceTests` / `Perf`，与 Key 无关）、不进备份 JSON、不进 UserDefaults（ThisDeviceOnly，不同步 iCloud）。编辑、替换、删除、重配四条路径都在。
2. **余额默认隐藏、主动查看才显、离开复位**：设置页 `revealBalance` 默认 false、`onDisappear` 复位 false；`AIWalletLine` `revealed` 默认 false、`onDisappear` 复位。刷新动作只在展开时（或 30 秒静默窗口）发一次。
3. **连接状态只显必要结果**：`AIConnection.fetchModels / probe` 只返回「通不通 / Key 认不认 / 模型名在不在列表」，不含 Key、不含请求头、不含响应体；AI 页顶部状态行只写「服务商 · 模型 · 已连接 / 缺什么」。

## 三、关键数据

- Key 存储：钥匙串 service `xiaozhangfang.prototype.ai`，account `apiKey`，`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` + `kSecAttrSynchronizable = false`（未改）。
- 豆包语音 Token 同样只显后 4 位（`DoubaoSettingsSection`，未改）。
- 新增 / 修改的持久化键：无（只用 `@State` 控制展开态）。

## 四、验证

- Build：**success**（未改构建设置，未加包）。
- 代码级核对：所有 Key 上屏点位（`AISettingsSection`、`DoubaoSettingsSection`、`ProfileView` 行尾「已配置 / 还没填 Key」）均无完整 Key；`print` 调用点位不含 Key；`AIWalletSnapshot.lineText` 只在展开态渲染。

## 五、NOT RUN

- 设置 → AI 服务页截图（Key 后 4 位行、余额折叠行）。
- 余额「点开查看 / 收起余额」展开与离开复位截图。
- 测试连接成功 / 失败结果截图（本机无有效 Key，需用户现场填）。
- 未填 Key 态下的 Key 行（SecureField）截图。

源码包 SHA-256：基线 8f7a8289 已保留；本批新包 SHA-256 需在打包环境计算（Appwright 内无 shell，NOT RUN）。
