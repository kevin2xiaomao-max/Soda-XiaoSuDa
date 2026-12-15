import SwiftUI

// MARK: - 六个小工具

/// 侧边栏「小工具」里那六个：一个入口、一页格子，点开整屏用，左上角返回合集。
enum SmallTool: String, Identifiable, Hashable {
    case calculator, change, paycode, reconcile, share, expiry, weather, festival, countdown, lunar, units, moneyText, currency, qr, clock, noise, color, feel, car

    var id: String { rawValue }

    /// 格子和页眉上的名字
    var title: String {
        switch self {
        case .calculator: "简易计算器"
        case .change: "找零计算"
        case .paycode: "收款码"
        case .reconcile: "对账匹配"
        case .share: "分享卡片"
        case .expiry: "临期提醒"
        case .weather: "天气"
        case .festival: "节日倒计时"
        case .countdown: "倒数日"
        case .lunar: "中华日历"
        case .units: "单位换算"
        case .moneyText: "金额大写"
        case .currency: "汇率换算"
        case .qr: "二维码"
        case .clock: "全屏时钟"
        case .noise: "白噪音"
        case .color: "颜色转换"
        case .feel: "音效与触感"
        case .car: "车况"
        }
    }

    /// 格子底下那一行小字：说清这工具干什么，不放「敬请期待」这类空话
    var note: String {
        switch self {
        case .calculator: "算完一键记一笔"
        case .change: "应收实收，找零写大字"
        case .paycode: "微信支付宝，全屏亮屏收"
        case .reconcile: "流水截图对账，缺的补记"
        case .share: "三张图，发群发朋友圈"
        case .expiry: "到期前 3 天在今天页提醒"
        case .weather: "今天 + 未来 3 天"
        case .festival: "春节中秋国庆还有几天"
        case .countdown: "纪念日、到期日，还有几天"
        case .lunar: "农历、节气、宜忌简版"
        case .units: "斤公斤克，亩平方米，升毫升"
        case .moneyText: "数字出中文大写，一键复制"
        case .currency: "美元人民币等六种，带更新时间"
        case .qr: "文本 / 链接转二维码"
        case .clock: "极简 / 数字 / 翻页，全屏常亮"
        case .noise: "雨声风声，可混音，定时关"
        case .color: "HEX / RGB / HSL / HSV 互转"
        case .feel: "点击音色与震动，全局生效"
        case .car: "电量、续航、锁、胎压（只读）"
        }
    }

    var icon: String {
        switch self {
        case .calculator: "plus.forwardslash.minus"
        case .change: "banknote"
        case .paycode: "qrcode"
        case .reconcile: "checklist.checked"
        case .share: "square.and.arrow.up"
        case .expiry: "calendar.badge.clock"
        case .weather: "cloud.sun"
        case .festival: "party.popper"
        case .countdown: "hourglass"
        case .lunar: "moon.stars"
        case .units: "arrow.left.arrow.right"
        case .moneyText: "doc.plaintext"
        case .currency: "dollarsign.circle"
        case .qr: "qrcode"
        case .clock: "clock"
        case .noise: "waveform"
        case .color: "paintpalette"
        case .feel: "hand.tap"
        case .car: "car.fill"
        }
    }

    /// 合集里的顺序，也就是格子的顺序
    static let listed: [SmallTool] = [.calculator, .change, .paycode, .reconcile, .share, .expiry, .weather, .festival, .countdown, .lunar, .units, .moneyText, .currency, .qr, .clock, .noise, .color, .feel]

    /// V5-D：这一格属于哪一组（合集页按组分格子，顺序还是上面那个顺序）
    var group: ToolGroup {
        switch self {
        case .calculator, .change, .paycode, .moneyText, .currency, .units: .money
        case .reconcile, .share, .expiry: .ledger
        case .weather, .festival, .countdown, .lunar: .days
        case .qr, .clock, .noise, .color, .feel: .screen
        case .car: .car
        }
    }

    /// 某一组里摆成格子的那几件（车况只留一张整行卡，不在格子里）
    static func tiles(in group: ToolGroup) -> [SmallTool] {
        listed.filter { $0.group == group }
    }
}

/// 小工具合集的分组：全部入口一个不少，只是按用途分开
enum ToolGroup: String, CaseIterable, Identifiable {
    case money = "算钱收钱"
    case ledger = "账目与提醒"
    case days = "日子与天气"
    case screen = "屏幕与手感"
    case car = "车况"

    var id: String { rawValue }
}

// MARK: - 合集页

/// 小工具合集：六格图标 + 名字；点开整屏，左上角那颗箭头回合集。
struct ToolsHubView: View {
    /// 从侧边栏整屏打开时走页眉制（App 自己的大标题 + 关闭）
    var asPage: Bool = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var open: SmallTool?

    var body: some View {
        Group {
            if let open {
                toolPage(open)
                    .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
            } else {
                hub
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : Motion.present(false), value: open)
    }

    private var hub: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Radius.gap) {
                Text("店里每天要用的几件小事：算钱、找零、亮屏收款、盯临期货、看天气、数节气。车况主要放在工作台上，这里仍留一个入口，点开一样能看。每件都是整屏用，左上角箭头回到这里。")
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)

                // V5-D：按用途分组，每组一个小标题 + 件数胶囊；全部入口一个不少
                ForEach(ToolGroup.allCases) { group in
                    groupBlock(group)
                }

                Text("这些工具都在本机跑，账本不上传；天气要联网，只发坐标、不发账。")
                    .formNote()
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .pageBackground()
        .scrollEdgeEffectStyle(.hard, for: .top)
        .pageChrome("小工具", enabled: asPage, closeLabel: "关闭小工具") { dismiss() }
    }

    // MARK: V5-D 一组格子

    /// 一组：小标题（+ 件数胶囊）下面接两列格子；车况组只摆那张整行入口卡
    @ViewBuilder
    private func groupBlock(_ group: ToolGroup) -> some View {
        let tiles = SmallTool.tiles(in: group)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(group.rawValue)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Ink.secondary)

                StatusPill(
                    text: "\(group == .car ? 1 : tiles.count) 个",
                    tone: .neutral,
                    small: true
                )

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            if group == .car {
                carEntry
            }

            if !tiles.isEmpty {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: Radius.gap),
                        GridItem(.flexible(), spacing: Radius.gap)
                    ],
                    spacing: Radius.gap
                ) {
                    ForEach(tiles) { tool in
                        Button {
                            Haptics.tap()
                            open = tool
                        } label: {
                            ToolTile(tool: tool)
                        }
                        .buttonStyle(.pressScale)
                        .accessibilityLabel("\(tool.title)，\(tool.note)")
                    }
                }
            }
        }
    }

    /// 车况的格子搬到工作台了：这里只留一个跳转入口，点开还是同一页详情
    private var carEntry: some View {
        Button {
            Haptics.tap()
            open = .car
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "car.fill")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Brand.color)
                    .frame(width: 38, height: 38)
                    .background(Brand.color.opacity(0.14), in: Circle())
                    .environment(\.locale, Locale(identifier: "en_US"))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("车况")
                        .font(.headline)
                        .foregroundStyle(.primary)

                    Text("电量、续航、锁、胎压（只读）· 工作台也有这一格")
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Ink.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(.light, radius: Radius.card)
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel("车况，点开看电量、续航、锁和胎压")
    }

    @ViewBuilder
    private func toolPage(_ tool: SmallTool) -> some View {
        let back = {
            Haptics.tap()
            open = nil
        }

        switch tool {
        case .calculator:
            CalculatorTool(onBack: back)
        case .change:
            ChangeTool(onBack: back)
        case .paycode:
            PayCodeTool(onBack: back)
        case .reconcile:
            ReconcileTool(onBack: back)
        case .share:
            ShareStudioTool(onBack: back)
        case .expiry:
            ExpiryTool(onBack: back)
        case .weather:
            WeatherTool(onBack: back)
        case .festival:
            FestivalTool(onBack: back)
        case .countdown:
            CountdownTool(onBack: back)
        case .lunar:
            LunarCalendarTool(onBack: back)
        case .units:
            UnitsTool(onBack: back)
        case .moneyText:
            MoneyTextTool(onBack: back)
        case .currency:
            CurrencyTool(onBack: back)
        case .qr:
            QRCodeTool(onBack: back)
        case .clock:
            ClockTool(onBack: back)
        case .noise:
            NoiseTool(onBack: back)
        case .color:
            ColorTool(onBack: back)
        case .feel:
            FeelTool(onBack: back)
        case .car:
            CarPage(onBack: back)
        }
    }
}

// MARK: - 一格

struct ToolTile: View {
    let tool: SmallTool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: tool.icon)
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(Brand.color)
                .frame(height: 28, alignment: .center)
                // SF Symbols 有几个会被本地化成一串汉字，钉成拉丁字形才是那个图标
                .environment(\.locale, Locale(identifier: "en_US"))

            Text(tool.title)
                .font(.headline)
                .foregroundStyle(.primary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            Text(tool.note)
                .font(.caption)
                .foregroundStyle(Ink.secondary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
        .padding(14)
        .glassCard(.light, radius: Radius.card)
        .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
}

// MARK: - 工具的整屏壳

/// 每一件工具都长这样：壁纸一通到底、App 自己的页眉、左上角一颗箭头回合集。
struct ToolPage<Content: View>: View {
    let title: String
    let onBack: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        content
            .pageBackground()
            .scrollEdgeEffectStyle(.hard, for: .top)
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                PageHeader(title: title) {
                    Button(action: onBack) {
                        HeaderActionIcon(icon: "chevron.left")
                    }
                    .buttonStyle(.pressScale)
                    .accessibilityLabel("返回小工具")
                }
            }
    }
}
