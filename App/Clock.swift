import SwiftUI

// MARK: - 三种样式

/// 全屏时钟的三副样子：
/// - 极简：只有时间和一个日期，细字、留白多；
/// - 数字：整块粗圆角数字，秒跟着跳；
/// - 翻页：像机场的翻页牌，每秒翻一下。
enum ClockStyle: String, CaseIterable, Identifiable {
    case minimal, digital, flip

    var id: String { rawValue }

    var title: String {
        switch self {
        case .minimal: "极简"
        case .digital: "数字"
        case .flip: "翻页"
        }
    }

    var note: String {
        switch self {
        case .minimal: "细字，只有时间和日期"
        case .digital: "粗圆角数字，秒跟着跳"
        case .flip: "翻页牌，每秒翻一下"
        }
    }

    var icon: String {
        switch self {
        case .minimal: "circle.dotted"
        case .digital: "textformat.123"
        case .flip: "rectangle.split.2x1"
        }
    }
}

// MARK: - 设置（全 App 共用一份）

/// 样式、大小、24 小时制、要不要秒：存在 UserDefaults 里，下次打开还是这套。
enum ClockSettings {
    static let styleKey = "clock.style"
    static let scaleKey = "clock.scale"
    static let hour24Key = "clock.hour24"
    static let secondsKey = "clock.seconds"

    static let scaleRange: ClosedRange<Double> = 0.7...1.6
}

// MARK: - 时间拆字

struct ClockMoment {
    let hour: String
    let minute: String
    let second: String
    /// 12 小时制时的「上午 / 下午」
    let suffix: String?

    init(_ date: Date, hour24: Bool) {
        let comps = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
        let rawHour = comps.hour ?? 0
        let minute = comps.minute ?? 0
        let second = comps.second ?? 0

        if hour24 {
            hour = String(format: "%02d", rawHour)
            suffix = nil
        } else {
            let shown = rawHour % 12 == 0 ? 12 : rawHour % 12
            hour = String(format: "%02d", shown)
            suffix = rawHour < 12 ? "上午" : "下午"
        }
        self.minute = String(format: "%02d", minute)
        self.second = String(format: "%02d", second)
    }

    /// 辅助功能读法：不用冒号数字连读
    func spoken(showSeconds: Bool) -> String {
        var text = "\(suffix ?? "")\(Int(hour) ?? 0) 点 \(Int(minute) ?? 0) 分"
        if showSeconds { text += " \(Int(second) ?? 0) 秒" }
        return text
    }
}

// MARK: - 工具页

struct ClockTool: View {
    let onBack: () -> Void

    @AppStorage(ClockSettings.styleKey) private var styleRaw = ClockStyle.minimal.rawValue
    @AppStorage(ClockSettings.scaleKey) private var scale = 1.0
    @AppStorage(ClockSettings.hour24Key) private var hour24 = true
    @AppStorage(ClockSettings.secondsKey) private var showSeconds = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var full = false

    private var style: ClockStyle { ClockStyle(rawValue: styleRaw) ?? .minimal }

    var body: some View {
        ToolPage(title: "全屏时钟", onBack: onBack) {
            ScrollView {
                VStack(alignment: .leading, spacing: Radius.gap) {
                    preview

                    Button {
                        Haptics.tap()
                        full = true
                    } label: {
                        Label("全屏打开", systemImage: "arrow.up.left.and.arrow.down.right")
                    }
                    .buttonStyle(.solidCapsule)

                    styleCard
                    optionsCard

                    Text("全屏以后点一下画面能叫出控制条：换样式、拖大小、开关 24 小时制和秒数、转横屏、退出。开着的时候屏幕不自动熄（退出就恢复），数字每隔十几秒轻轻挪几个点，是不让某几个像素一直亮着（防烧屏）。这些都是本机的事，不联网。")
                        .formNote()
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
        .fullScreenCover(isPresented: $full) {
            FullScreenClock(isPresented: $full)
        }
    }

    // MARK: 预览

    private var preview: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let moment = ClockMoment(context.date, hour24: hour24)
            VStack(spacing: 10) {
                ClockFace(
                    moment: moment,
                    style: style,
                    hour24: hour24,
                    showSeconds: showSeconds,
                    base: 46 * scale,
                    compact: true
                )

                Text(context.date.fullDayText)
                    .font(.caption)
                    .foregroundStyle(Color(rgb: 0x9FB7A9))
            }
            .frame(maxWidth: .infinity, minHeight: 150)
            .background(Color(rgb: 0x070A09), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.75)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("时钟预览，\(moment.spoken(showSeconds: showSeconds))")
        }
    }

    // MARK: 样式

    private var styleCard: some View {
        BentoPanel(title: "样式", note: style.title) {
            let list = ClockStyle.allCases
            ForEach(Array(list.enumerated()), id: \.element.id) { index, option in
                CardLine(showsDivider: index < list.count - 1) {
                    Button {
                        Haptics.tap()
                        withAnimation(reduceMotion ? nil : Motion.morph) { styleRaw = option.rawValue }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: option.icon)
                                .font(.system(size: 16))
                                .foregroundStyle(style == option ? Brand.color : Ink.tertiary)
                                .frame(width: 24)
                                .environment(\.locale, Locale(identifier: "en_US"))
                                .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(option.title)
                                    .font(.subheadline.weight(style == option ? .semibold : .regular))
                                    .foregroundStyle(.primary)
                                Text(option.note)
                                    .font(.caption)
                                    .foregroundStyle(Ink.secondary)
                            }

                            Spacer(minLength: 8)

                            if style == option {
                                Image(systemName: "checkmark")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Brand.color)
                                    .accessibilityHidden(true)
                            }
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(option.title)，\(option.note)")
                    .accessibilityAddTraits(style == option ? [.isSelected] : [])
                }
            }
        }
    }

    // MARK: 大小与开关

    private var optionsCard: some View {
        BentoPanel(title: "大小与制式", note: nil) {
            CardLine {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("大小")
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                        Spacer(minLength: 8)
                        Text(String(format: "%.0f%%", scale * 100))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(Ink.secondary)
                    }

                    Slider(value: $scale, in: ClockSettings.scaleRange, step: 0.05) {
                        Text("时钟大小")
                    } minimumValueLabel: {
                        Image(systemName: "textformat.size.smaller")
                            .font(.caption)
                            .foregroundStyle(Ink.tertiary)
                    } maximumValueLabel: {
                        Image(systemName: "textformat.size.larger")
                            .font(.caption)
                            .foregroundStyle(Ink.tertiary)
                    }
                    .tint(Brand.color)
                    .accessibilityLabel("时钟大小")
                    .accessibilityValue(String(format: "%.0f%%", scale * 100))
                }
            }

            CardLine {
                Toggle(isOn: $hour24) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("24 小时制")
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                        Text(hour24 ? "20:49" : "下午 08:49")
                            .font(.caption)
                            .foregroundStyle(Ink.secondary)
                    }
                }
            }

            CardLine(showsDivider: false) {
                Toggle(isOn: $showSeconds) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("显示秒数")
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                        Text("关掉之后只到分，画面更静")
                            .font(.caption)
                            .foregroundStyle(Ink.secondary)
                    }
                }
            }
        }
    }
}

// MARK: - 时钟画面（预览和全屏共用）

struct ClockFace: View {
    let moment: ClockMoment
    let style: ClockStyle
    let hour24: Bool
    let showSeconds: Bool
    /// 数字基准大小（全屏时按屏幕算，预览时给一个小的）
    let base: CGFloat
    var compact: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let bone = Color(rgb: 0xF2F7F3)
    private static let dim = Color(rgb: 0x86A093)

    var body: some View {
        Group {
            switch style {
            case .minimal: minimal
            case .digital: digital
            case .flip: flip
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(moment.spoken(showSeconds: showSeconds))
    }

    // MARK: 极简

    private var minimal: some View {
        HStack(alignment: .lastTextBaseline, spacing: base * 0.12) {
            HStack(alignment: .lastTextBaseline, spacing: base * 0.04) {
                Text(moment.hour)
                Text(":")
                    .opacity(0.35)
                Text(moment.minute)
            }
            .font(.system(size: base, weight: .ultraLight, design: .default))
            .monospacedDigit()
            .foregroundStyle(Self.bone)

            if showSeconds {
                Text(moment.second)
                    .font(.system(size: base * 0.30, weight: .light))
                    .monospacedDigit()
                    .foregroundStyle(Self.dim)
                    .padding(.bottom, base * 0.16)
            }

            if let suffix = moment.suffix {
                Text(suffix)
                    .font(.system(size: base * 0.22, weight: .regular))
                    .foregroundStyle(Self.dim)
                    .padding(.bottom, base * 0.20)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.4)
    }

    // MARK: 数字

    private var digital: some View {
        HStack(alignment: .center, spacing: base * 0.10) {
            HStack(alignment: .center, spacing: base * 0.02) {
                Text(moment.hour)
                Text(":")
                    .foregroundStyle(Brand.color)
                    .opacity(0.9)
                Text(moment.minute)
            }
            .font(.system(size: base, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(Self.bone)

            if showSeconds {
                Text(moment.second)
                    .font(.system(size: base * 0.42, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Brand.color)
                    .contentTransition(.numericText(countsDown: false))
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: moment.second)
            }

            if let suffix = moment.suffix {
                Text(suffix)
                    .font(.system(size: base * 0.24, weight: .medium))
                    .foregroundStyle(Self.dim)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.4)
    }

    // MARK: 翻页

    private var flip: some View {
        HStack(spacing: base * 0.10) {
            FlipGroup(first: String(moment.hour.prefix(1)),
                      second: String(moment.hour.suffix(1)),
                      side: base, compact: compact)

            Text(":")
                .font(.system(size: base * 0.62, weight: .semibold, design: .rounded))
                .foregroundStyle(Self.dim.opacity(0.7))
                .padding(.bottom, base * 0.06)

            FlipGroup(first: String(moment.minute.prefix(1)),
                      second: String(moment.minute.suffix(1)),
                      side: base * 0.92, compact: compact)

            if showSeconds {
                Text(":")
                    .font(.system(size: base * 0.48, weight: .semibold, design: .rounded))
                    .foregroundStyle(Self.dim.opacity(0.5))
                    .padding(.bottom, base * 0.04)

                FlipGroup(first: String(moment.second.prefix(1)),
                          second: String(moment.second.suffix(1)),
                          side: base * 0.62, compact: compact)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.4)
    }
}

/// 翻页的一组：两张牌并排
private struct FlipGroup: View {
    let first: String
    let second: String
    let side: CGFloat
    var compact: Bool

    var body: some View {
        HStack(spacing: side * 0.06) {
            FlipCard(digit: first, side: side, compact: compact)
            FlipCard(digit: second, side: side, compact: compact)
        }
    }
}

/// 一张翻页牌：深墨色圆角、中间一道缝；换字的时候沿横轴翻半圈再落下。
private struct FlipCard: View {
    let digit: String
    let side: CGFloat
    var compact: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: String = ""
    @State private var angle: Double = 0

    private var width: CGFloat { side * 0.62 }
    private var height: CGFloat { side }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: side * 0.14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(rgb: 0x18201C), Color(rgb: 0x0D1310)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay {
                    RoundedRectangle(cornerRadius: side * 0.14, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.75)
                }

            // 中间那道缝：上半亮一点、下半暗一点，才有牌的感觉
            Rectangle()
                .fill(Color.black.opacity(0.55))
                .frame(height: max(1, side * 0.012))

            Text(shown.isEmpty ? digit : shown)
                .font(.system(size: side * 0.68, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Color(rgb: 0xF2F7F3))
                .rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0), perspective: 0.4)
        }
        .frame(width: width, height: height)
        .onAppear { shown = digit }
        .onChange(of: digit) { old, new in
            guard old != new else { return }
            guard !reduceMotion else {
                shown = new
                return
            }
            withAnimation(.easeIn(duration: 0.13)) { angle = 88 }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(130))
                shown = new
                angle = -88
                withAnimation(.easeOut(duration: 0.16)) { angle = 0 }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 全屏

/// 全屏时钟：近黑的底、字贴在中间；点一下叫出控制条。
/// 开着的时候不熄屏（`isIdleTimerDisabled`），数字每 16 秒挪几个点（防烧屏）。
struct FullScreenClock: View {
    @Binding var isPresented: Bool

    @AppStorage(ClockSettings.styleKey) private var styleRaw = ClockStyle.minimal.rawValue
    @AppStorage(ClockSettings.scaleKey) private var scale = 1.0
    @AppStorage(ClockSettings.hour24Key) private var hour24 = true
    @AppStorage(ClockSettings.secondsKey) private var showSeconds = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var controls = true
    @State private var drift: CGSize = .zero
    @State private var landscape = false
    @State private var rotateFailed = false

    private var style: ClockStyle { ClockStyle(rawValue: styleRaw) ?? .minimal }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color(rgb: 0x050807)
                    .ignoresSafeArea()

                // 一点点品牌绿的光，纯黑太像关了屏
                RadialGradient(
                    colors: [Color(rgb: 0x146B52).opacity(0.20), .clear],
                    center: UnitPoint(x: 0.5, y: 0.42),
                    startRadius: 6,
                    endRadius: max(geo.size.width, geo.size.height) * 0.55
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)

                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let moment = ClockMoment(context.date, hour24: hour24)
                    VStack(spacing: 14) {
                        ClockFace(
                            moment: moment,
                            style: style,
                            hour24: hour24,
                            showSeconds: showSeconds,
                            base: faceBase(in: geo.size)
                        )

                        Text(context.date.fullDayText)
                            .font(.system(size: max(12, faceBase(in: geo.size) * 0.14)))
                            .foregroundStyle(Color(rgb: 0x7E9A8C))
                    }
                }
                // 防烧屏：每 16 秒换一个位置，慢慢挪（一两个像素看不出，久了才知道有用）
                .offset(drift)

                VStack {
                    HStack {
                        Spacer()
                        if controls {
                            Button {
                                Haptics.soft()
                                close()
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Color(rgb: 0xE8F2EC))
                                    .frame(width: 40, height: 40)
                                    .background(Color.white.opacity(0.10), in: Circle())
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.pressScale)
                            .accessibilityLabel("退出全屏时钟")
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)

                    Spacer(minLength: 0)

                    if controls {
                        panel
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(reduceMotion ? Motion.fade : Motion.snappy) {
                    controls.toggle()
                }
            }
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
        .onAppear(perform: appear)
        .onDisappear(perform: disappear)
        .task { await driftLoop() }
        .task {
            // 控制条几秒后自己让开，画面回到纯时钟
            try? await Task.sleep(for: .seconds(5))
            guard controls, isPresented else { return }
            withAnimation(reduceMotion ? Motion.fade : Motion.snappy) { controls = false }
        }
    }

    // MARK: 控制条

    private var panel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                ForEach(ClockStyle.allCases) { option in
                    Button {
                        Haptics.tap()
                        withAnimation(reduceMotion ? nil : Motion.morph) { styleRaw = option.rawValue }
                    } label: {
                        styleChip(option)
                    }
                    .buttonStyle(.pressScale)
                    .accessibilityLabel("\(option.title)样式")
                    .accessibilityAddTraits(style == option ? [.isSelected] : [])
                }
            }

            HStack(spacing: 10) {
                Image(systemName: "textformat.size.smaller")
                    .font(.caption)
                    .foregroundStyle(Color(rgb: 0x9FB7A9))
                    .accessibilityHidden(true)

                Slider(value: $scale, in: ClockSettings.scaleRange, step: 0.05) {
                    Text("时钟大小")
                }
                .tint(Color(rgb: 0x9FE3C6))
                .accessibilityLabel("时钟大小")

                Image(systemName: "textformat.size.larger")
                    .font(.caption)
                    .foregroundStyle(Color(rgb: 0x9FB7A9))
                    .accessibilityHidden(true)
            }

            HStack(spacing: 8) {
                toggleChip("24 小时", on: $hour24)
                toggleChip("秒", on: $showSeconds)

                Button {
                    Haptics.tap()
                    turn(landscape ? .portrait : .landscapeRight)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: landscape ? "rectangle.portrait" : "rectangle")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text(landscape ? "竖屏" : "横屏")
                            .font(.footnote.weight(.semibold))
                    }
                    .foregroundStyle(Color(rgb: 0xE8F2EC))
                    .padding(.horizontal, 12)
                    .frame(height: 38)
                    .background(Color.white.opacity(0.10), in: Capsule(style: .continuous))
                    .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.pressScale)
                .accessibilityLabel(landscape ? "转回竖屏" : "转到横屏")

                Spacer(minLength: 0)
            }

            if rotateFailed {
                Text("这台设备的横屏被系统锁住了（或 App 没声明横屏），把手机横过来也一样。")
                    .font(.caption2)
                    .foregroundStyle(Color(rgb: 0xB9CCBF))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.75)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 18)
    }

    /// 控制条里的一颗样式芯片（单独拿出来，表达式太长编译器算不动）
    private func styleChip(_ option: ClockStyle) -> some View {
        let selected = style == option
        return Text(option.title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(selected ? Color(rgb: 0x06130E) : Color(rgb: 0xE8F2EC))
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 38)
            .background(
                selected ? AnyShapeStyle(Color(rgb: 0x9FE3C6)) : AnyShapeStyle(Color.white.opacity(0.10)),
                in: Capsule(style: .continuous)
            )
            .contentShape(Capsule(style: .continuous))
    }

    private func toggleChip(_ title: String, on: Binding<Bool>) -> some View {
        Button {
            Haptics.tap()
            on.wrappedValue.toggle()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: on.wrappedValue ? "checkmark.circle.fill" : "circle")
                    .font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.footnote.weight(.semibold))
            }
            .foregroundStyle(on.wrappedValue ? Color(rgb: 0x9FE3C6) : Color(rgb: 0xB9CCBF))
            .padding(.horizontal, 12)
            .frame(height: 38)
            .background(Color.white.opacity(0.10), in: Capsule(style: .continuous))
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel(title)
        .accessibilityAddTraits(on.wrappedValue ? [.isSelected] : [])
    }

    // MARK: 尺寸

    /// 字号跟着可用区域走：横屏时高度小，自动缩回来，不会溢出屏幕
    private func faceBase(in size: CGSize) -> CGFloat {
        let byWidth = size.width / 5.6
        let byHeight = size.height / 2.8
        return min(byWidth, byHeight) * scale
    }

    // MARK: 生命周期

    private func appear() {
        UIApplication.shared.isIdleTimerDisabled = true
    }

    private func disappear() {
        UIApplication.shared.isIdleTimerDisabled = false
        // 退出时把屏幕转回竖屏，别把首页留在横着
        if landscape { turn(.portrait) }
    }

    private func close() {
        Haptics.soft()
        isPresented = false
    }

    /// 防烧屏：四个角来回挪，每 16 秒换一处，用 5 秒慢慢过渡
    private func driftLoop() async {
        guard !reduceMotion else { return }
        let steps: [CGSize] = [
            .init(width: 0, height: 0),
            .init(width: 7, height: -5),
            .init(width: -6, height: 6),
            .init(width: 5, height: 4),
            .init(width: -7, height: -4)
        ]
        var index = 0
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(16))
            guard !Task.isCancelled else { return }
            index = (index + 1) % steps.count
            withAnimation(.easeInOut(duration: 5)) { drift = steps[index] }
        }
    }

    // MARK: 转屏

    private func turn(_ mask: UIInterfaceOrientationMask) {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) else { return }

        rotateFailed = false
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in
            Task { @MainActor in rotateFailed = true }
        }
        landscape = mask == .landscapeRight
    }
}
