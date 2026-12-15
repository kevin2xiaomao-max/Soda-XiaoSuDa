import SwiftUI
import Foundation

/// 功能介绍：四页、按组分页（第 51 轮精简）。
///
/// 一页一组：经营 / AI 助手 / 阅读与小工具 / 外观。
/// 每页只有三样东西：一枚图标、两行大标题、三行小字说明。
/// 左右滑翻页，底下圆点指示当前页（当前那颗拉长成白胶囊）。
///
/// 三处入口：首次打开自动弹（可跳过，看完记 `introDone`）、设置 →「重看首次介绍」、
/// 侧边栏 →「功能介绍」（整屏，`asPage: true`）。
struct GuideView: View {
    var asPage: Bool = false
    /// 首次介绍用：跳过或看完时回调，外层记下「看过了」
    var onFinish: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var page = 0
    /// T1：外观三选要生效在整屏页 / 弹窗里，背景和前景都按已存外观解析
    @State private var theme = ThemeSettingsStore.shared

    private var dark: Bool {
        ThemePalette.isDark(appearance: theme.appearance, system: scheme)
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                // T1：整屏页底统一为令牌 background（铺到状态栏和底部安全区下面），不再铺光晕壁纸。
                // 放在页里当背景会被分页容器裁回安全区（上下留黑边），
                // 带 ignoresSafeArea 参与布局又会把分页 item 撑高
                PageBackgroundFill()
                    .ignoresSafeArea()

                pager

                dots
                    .padding(.bottom, 26)
            }
            .toolbar(.hidden, for: .navigationBar)
            .overlay(alignment: .topTrailing) { skipControl }
        }
    }

    // MARK: 分页容器

    /// 横滑分页：容器就是可用区，每一页用 `containerRelativeFrame` 钉成
    /// **和容器完全一样大**，卡片高度恒等于容器，不可能超过容器（更不会超过容器减安全区 inset）。
    private var pager: some View {
        TabView(selection: $page) {
            ForEach(GuidePage.pages) { item in
                GuidePage(
                    item: item,
                    isLast: item.id == GuidePage.pages.count - 1,
                    dark: dark,
                    asPage: asPage
                ) {
                    finish()
                }
                .containerRelativeFrame([.horizontal, .vertical], alignment: .topLeading)
                .tag(item.id)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    // MARK: 页脚圆点

    private var dots: some View {
        HStack(spacing: 7) {
            ForEach(GuidePage.pages) { item in
                Button {
                    Haptics.tap()
                    withAnimation(reduceMotion ? nil : Motion.snappy) { page = item.id }
                } label: {
                    Capsule(style: .continuous)
                        .fill(dotColor(selected: page == item.id))
                        .frame(width: page == item.id ? 22 : 7, height: 7)
                        .frame(height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .animation(reduceMotion ? nil : Motion.pill(reduceMotion), value: page)
                .accessibilityLabel("第 \(item.id + 1) 页：\(item.label)")
                .accessibilityAddTraits(page == item.id ? [.isSelected] : [])
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 2)
        // 光晕底深浅不定：圆点自己垫一层薄墨，浅色光晕上才看得清
        .background(Color.black.opacity(dark ? 0.28 : 0.10), in: Capsule(style: .continuous))
    }

    /// 圆点：深色下白，浅色下墨（浅色光晕底上白点几乎看不见）
    private func dotColor(selected: Bool) -> Color {
        if dark { return Color.white.opacity(selected ? 0.94 : 0.30) }
        return Color.primary.opacity(selected ? 0.72 : 0.20)
    }

    // MARK: 跳过 / 关闭

    private var skipControl: some View {
        Button {
            Haptics.tap()
            finish()
        } label: {
            Text(asPage ? "关闭" : "跳过")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(dark ? Color.white : Color.primary)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.black.opacity(dark ? 0.28 : 0.06))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            (dark ? Color.white : Color.black).opacity(dark ? 0.20 : 0.12),
                            lineWidth: 0.75
                        )
                )
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.pressScale)
        .padding(.trailing, 16)
        .padding(.top, 8)
        .accessibilityLabel(asPage ? "关闭功能介绍" : "跳过功能介绍")
    }

    /// 收起：首次介绍把「看过」交给外层，其余情况直接关掉
    private func finish() {
        if let onFinish {
            onFinish()
        } else {
            dismiss()
        }
    }
}

// MARK: - 一页

/// 一页：图标 + 两行大标题 + 三行小字。除此之外什么都没有。
struct GuidePage: View {
    struct Item: Identifiable {
        let id: Int
        /// 圆点和无障碍用的短名
        let label: String
        let icon: String
        /// 光晕色（四张光晕壁纸的定版四色循环）
        let halo: UInt32
        /// 图标与标签色：深色下一档亮、浅色下压深一档
        let tintDark: UInt32
        let tintLight: UInt32
        /// 两行，用 \n 断
        let title: String
        /// 正好三行
        let lines: [String]

        var tint: Color {
            Color(uiColor: UIColor { trait in
                UIColor.hex(trait.userInterfaceStyle == .dark ? tintDark : tintLight)
            })
        }

        var labelColor: Color {
            Color(uiColor: UIColor { trait in
                UIColor.hex(trait.userInterfaceStyle == .dark ? tintDark : tintLight)
            })
        }
    }

    let item: Item
    var isLast: Bool = false
    var dark: Bool = true
    var asPage: Bool = false
    var onFinish: () -> Void = {}

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var appeared = false

    private var titleColor: Color { dark ? Color(rgb: 0xF4F8F5) : Color(rgb: 0x16161A) }
    private var bodyColor: Color { dark ? Color.white.opacity(0.70) : Ink.secondary }

    /// 大标题按字号缩放：辅助字号换成小一号，免得一屏放不下两行
    private var titleSize: CGFloat {
        switch typeSize {
        case .accessibility1, .accessibility2, .accessibility3: 32
        case .accessibility4, .accessibility5: 26
        default: 44
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            iconBadge

            Spacer(minLength: 26)

            Text(item.label)
                .font(.system(size: 12, weight: .semibold))
                .tracking(2)
                .foregroundStyle(item.labelColor)

            Text(item.title)
                .font(.system(size: titleSize, weight: .bold))
                .tracking(-0.6)
                .lineSpacing(2)
                .foregroundStyle(titleColor)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
                .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(item.lines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(size: 15))
                        .lineSpacing(3)
                        .foregroundStyle(bodyColor)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, 16)

            Spacer(minLength: 20)

            if isLast {
                Button {
                    onFinish()
                } label: {
                    Text(asPage ? "知道了" : "开始记账")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(dark ? Color(rgb: 0x08251A) : Color.white)
                        .padding(.horizontal, 22)
                        .frame(height: 46)
                        .background(
                            Capsule(style: .continuous)
                                .fill(dark ? Color(rgb: 0xE9F6EE) : Color(rgb: 0x146B52))
                        )
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.pressScale)
                .accessibilityHint("收起介绍，回到今天")
            }

            Spacer(minLength: 44)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 28)
        // 页面落在安全区里（分页 item 正好等于容器）：
        // 顶上让出「跳过」那一带，底下让出圆点那一带
        .padding(.top, 64)
        .padding(.bottom, 76)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // 进页时内容轻轻上浮一下（减弱动效直接到位）
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared || reduceMotion ? 0 : 10)
        .animation(reduceMotion ? nil : Motion.snappy, value: appeared)
        .onAppear { appeared = true }
        .accessibilityElement(children: .contain)
    }

    /// 一块圆角方牌：图标就住在里面，给整页定色
    private var iconBadge: some View {
        Image(systemName: item.icon)
            .font(.system(size: 26, weight: .semibold))
            .foregroundStyle(item.tint)
            .frame(width: 60, height: 60)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(item.tint.opacity(dark ? 0.16 : 0.13))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(item.tint.opacity(dark ? 0.32 : 0.24), lineWidth: 0.75)
            )
            .accessibilityHidden(true)
    }

    // MARK: 四页的内容

    static let pages: [Item] = [
        Item(
            id: 0,
            label: "经营",
            icon: "chart.bar.fill",
            halo: 0x0E5A2E,
            tintDark: 0x8FEBC0,
            tintLight: 0x146B52,
            title: "收多少、欠多少\n一页看完",
            lines: [
                "记账、待收催款、外卖配送、客户簿：今天收了几笔、谁还欠着、几点送到，都在「今天」这一屏里。",
                "经营按月看收入、支出、毛利，现金流往后推几周；对账把流水截图逐笔对上，缺的一键补记。",
                "一天结束发一张分享卡：今日经营、今日待办、下货提醒，客户的电话地址一概不印。"
            ]
        ),
        Item(
            id: 1,
            label: "AI 助手",
            icon: "sparkles",
            halo: 0x0A3D62,
            tintDark: 0x9CC8F2,
            tintLight: 0x1E4C78,
            title: "说一句、拍一张\n账就记好了",
            lines: [
                "文字、语音、单据照片三种记法：先出一张确认卡，金额、分类、日子逐项能改，点了确认才进账本。",
                "还能问：搜东西、看天气、翻译改文、设提醒——提醒先把算好的时间摆出来给你确认。",
                "每天一条晨报，一句话念出今天的账和待办；只发你说的那句话和客户名，账目原文不传。"
            ]
        ),
        Item(
            id: 2,
            label: "阅读 · 小工具",
            icon: "square.grid.2x2.fill",
            halo: 0x0E4A56,
            tintDark: 0x8FE3DC,
            tintLight: 0x14655C,
            title: "六个号、十八件\n都塞在兜里",
            lines: [
                "阅读：IT之家、虎嗅、少数派、爱范儿、小众软件、阮一峰六个源，也能自己加 RSS；收藏了离线也读。",
                "小工具十八格：计算器、找零、收款码、对账、分享卡、临期、天气、节日倒计时，车况另起一行。",
                "这次添了十件：倒数日、中华日历、单位换算、金额大写、二维码、汇率、颜色转换、白噪音、音效与触感。"
            ]
        ),
        Item(
            id: 3,
            label: "外观",
            icon: "paintpalette.fill",
            halo: 0x63202B,
            tintDark: 0xF0A8A8,
            tintLight: 0x85313A,
            title: "换个色、留个屏\n都是你的店",
            lines: [
                "外观三选（跟随系统 / 浅色 / 深色），材质三选（液态 / 毛玻璃 / 纯白实色）；强调色也能自己定，一个金色都没有。",
                "待机屏：手机架起来当钟，极简、数字、翻页三种样式，横屏常亮，数字隔十几秒轻挪一点防烧屏。",
                "车况只读看电量、续航、门锁、胎压；AI 余额低于一块提醒一次；音效与触感全 App 统一。"
            ]
        )
    ]
}

// MARK: - 光晕底

/// 一页的光晕底：深色是**深墨绿**底上一大团柔和光晕（和全 App 的深色同一个调子，
/// 不再用纯黑），浅色换成纸白底 + 同一色相的淡光，字改成墨色。
struct HaloBackdrop: View {
    let rgb: UInt32
    /// 强制按深色画（开屏用：不管系统是什么外观，开屏都是墨绿光晕）
    var alwaysDark: Bool = false

    @Environment(\.colorScheme) private var scheme

    private var dark: Bool { alwaysDark || scheme == .dark }

    var body: some View {
        GeometryReader { geo in
            let height = max(geo.size.height, 1)
            let width = max(geo.size.width, 1)
            let glow = dark ? Self.lifted(rgb, by: 0.16) : Self.paperToned(rgb)
            let center = UnitPoint(x: 0.5, y: 0.34)

            ZStack {
                // 深色统一用 Paper 的深墨绿底（全 App 一个色值，和首页 / 侧边栏 / 底栏同源）；
                // 浅色用 Paper 的暖白底。不在这里写十六进制，免得和主页差一点点。
                dark ? Paper.night : Paper.day

                layer(glow, center: center, radius: height * 0.34, opacity: dark ? 0.55 : 0.42)
                layer(glow, center: center, radius: height * 0.62, opacity: dark ? 0.38 : 0.30)
                layer(glow, center: center, radius: height, opacity: dark ? 0.20 : 0.16)
                layer(glow, center: center, radius: height * 1.4, opacity: dark ? 0.10 : 0.08)
            }
            .frame(width: width, height: height)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func layer(_ color: Color, center: UnitPoint, radius: CGFloat, opacity: Double) -> some View {
        RadialGradient(
            colors: [color.opacity(opacity), color.opacity(0)],
            center: center,
            startRadius: 0,
            endRadius: max(radius, 1)
        )
    }

    /// 往白里抬一档（0…0.4）：光晕中心才有「亮着」的感觉，色相不动，也不会变金
    static func lifted(_ rgb: UInt32, by amount: CGFloat) -> Color {
        let (r, g, b) = components(rgb)
        return Color(
            red: Double(r + (1 - r) * amount),
            green: Double(g + (1 - g) * amount),
            blue: Double(b + (1 - b) * amount)
        )
    }

    /// 浅色底：朝白里兑到相对亮度 ≥ 0.74（次要墨在它上面仍 ≥ 4.5:1），色相不动
    static func paperToned(_ rgb: UInt32, target: CGFloat = 0.74) -> Color {
        let (r, g, b) = components(rgb)
        if luminance(r, g, b) >= target { return Color(rgb: rgb) }
        var low: CGFloat = 0
        var high: CGFloat = 1
        for _ in 0..<18 {
            let k = (low + high) / 2
            if luminance(r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k) >= target {
                high = k
            } else {
                low = k
            }
        }
        let k = high
        return Color(
            red: Double(r + (1 - r) * k),
            green: Double(g + (1 - g) * k),
            blue: Double(b + (1 - b) * k)
        )
    }

    private static func components(_ rgb: UInt32) -> (CGFloat, CGFloat, CGFloat) {
        (
            CGFloat((rgb >> 16) & 0xFF) / 255,
            CGFloat((rgb >> 8) & 0xFF) / 255,
            CGFloat(rgb & 0xFF) / 255
        )
    }

    /// 相对亮度（sRGB → 线性）
    private static func luminance(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGFloat {
        func lin(_ c: CGFloat) -> CGFloat {
            c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }
}
