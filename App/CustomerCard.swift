import SwiftUI
import SwiftData

// MARK: - 排配送的时段

/// 四个时段：只给「上午 / 中午 / 下午 / 傍晚」，不让人在客户卡里再挑一次分钟。
/// 选好之后按固定钟点排下去，送到时配送列表里能直接看到「说好 15:30」。
enum DeliverySlot: String, CaseIterable, Identifiable {
    case morning = "上午"
    case noon = "中午"
    case afternoon = "下午"
    case evening = "傍晚"

    var id: String { rawValue }

    var hour: Int {
        switch self {
        case .morning: return 9
        case .noon: return 12
        case .afternoon: return 15
        case .evening: return 18
        }
    }

    var minute: Int {
        switch self {
        case .morning: return 0
        case .noon: return 30
        case .afternoon: return 30
        case .evening: return 30
        }
    }

    /// 上午 9:00 这类写法（24 小时制，和全 App 一致）
    var clock: String { String(format: "%d:%02d", hour, minute) }
}

// MARK: - 客户卡（四个动作 → 原地形变成排期器）

/// 客户详情最上面那张卡：名字、还欠、四个动作。
/// 点「排配送」整张卡用 `matchedGeometryEffect` 原地长成排期器（日期药丸 + 时段 + 确认），
/// 确认后长回客户卡，并多一行「已排配送」。左上角的返回反着走。
///
/// 弹簧 response 0.45 / damping 0.82；减弱动效只淡入淡出；
/// 连点由 `busy` 挡一下（只挡同一小段时间，不做队列）。
struct CustomerActionCard: View {
    @Bindable var customer: Customer
    /// 记一笔：交给外面开确认卡
    var onRecord: () -> Void = {}
    /// 看账目：滚到下面的往来明细
    var onLedger: () -> Void = {}

    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.visualQuality) private var quality

    @Namespace private var morph

    /// 是不是排期器
    @State private var scheduling = false
    /// 选了第几天（0 = 今天）
    @State private var dayIndex = 0
    /// 选了哪个时段
    @State private var slot: DeliverySlot = .afternoon
    /// 排好的那一单：客户卡上多出来的「已排配送」行读它
    @State private var scheduled: Delivery?
    /// 形变期间挡一下连点
    @State private var busy = false
    /// 没记电话时让用户补一个
    @State private var askingPhone = false
    @State private var phoneDraft = ""

    private var still: Bool { reduceMotion || !quality.animates }
    private var anim: Animation? { still ? Motion.fade : Motion.cardMorph }
    /// 同一时刻只该有一份内容挂着：靠这个 id 把「客户卡」和「排期器」接上
    private let morphID = "customer.actionCard"

    // MARK: 数据

    private var receivedTotal: Double {
        customer.entries
            .filter { !$0.isExpense && $0.isSettled }
            .reduce(0) { $0 + $1.amount }
    }

    private var dealTotal: Double {
        customer.entries
            .filter { !$0.isExpense }
            .reduce(0) { $0 + $1.amount }
    }

    private var termLine: String {
        let term = customer.term.isEmpty ? "未约定结算" : customer.term
        if let last = customer.lastActivity {
            return "\(term) · 上次往来 \(last.dayTitle)"
        }
        return term
    }

    /// 今起五天（含今天）
    private var days: [Date] {
        let calendar = Calendar.current
        let base = calendar.startOfDay(for: .now)
        return (0..<5).compactMap { calendar.date(byAdding: .day, value: $0, to: base) }
    }

    private var scheduledDate: Date {
        let calendar = Calendar.current
        let base = days[min(dayIndex, days.count - 1)]
        return calendar.date(
            bySettingHour: slot.hour,
            minute: slot.minute,
            second: 0,
            of: base
        ) ?? base
    }

    // MARK: 身体

    var body: some View {
        ZStack {
            if scheduling {
                scheduler
                    .matchedGeometryEffect(id: morphID, in: morph)
                    .transition(.opacity)
            } else {
                summary
                    .matchedGeometryEffect(id: morphID, in: morph)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(anim, value: scheduling)
        .alert("还没记电话", isPresented: $askingPhone) {
            TextField("电话", text: $phoneDraft)
                .keyboardType(.phonePad)
            Button("拨打") { savePhoneAndCall() }
            Button("取消", role: .cancel) { }
        } message: {
            Text("记一次，以后从这张卡直接拨。只存在本机。")
        }
    }

    // MARK: 客户卡

    private var summary: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(customer.nameLine)
                    .font(PaperType.headline)
                    .fixedSize(horizontal: false, vertical: true)

                Text(termLine)
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("还欠")
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)

                Text(Privacy.money(customer.debt))
                    .font(.largeTitle.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)

                Text("已收 \(Privacy.money(receivedTotal)) · 共 \(Privacy.money(dealTotal))")
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(Ink.secondary)
            }
            .accessibilityElement(children: .combine)

            if let scheduled {
                scheduledRow(scheduled)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            actionGrid
        }
        .padding(.vertical, 2)
    }

    private var actionGrid: some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10)
            ],
            spacing: 10
        ) {
            tile("记一笔", icon: "square.and.pencil", primary: true) {
                Haptics.tap()
                onRecord()
            }

            tile("排配送", icon: "bicycle") {
                openScheduler()
            }

            tile("打电话", icon: "phone") {
                call()
            }

            tile("看账目", icon: "list.bullet.rectangle") {
                Haptics.tap()
                onLedger()
            }
        }
    }

    private func tile(
        _ title: String,
        icon: String,
        primary: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.footnote.weight(.semibold))

                Text(title)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Spacer(minLength: 0)
            }
            .foregroundStyle(primary ? Color(uiColor: .systemBackground) : Color.primary)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                    .fill(primary ? AnyShapeStyle(Color.primary) : AnyShapeStyle(Color.primary.opacity(0.05)))
            }
            .overlay {
                RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                    .strokeBorder(Color.primary.opacity(primary ? 0 : 0.10), lineWidth: 0.75)
            }
            .contentShape(RoundedRectangle(cornerRadius: Radius.base, style: .continuous))
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel(title)
    }

    /// 客户卡上多出来的那一行
    private func scheduledRow(_ delivery: Delivery) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "bicycle")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Brand.color)

            Text("已排配送")
                .font(.footnote.weight(.semibold))

            Text(scheduleText(delivery))
                .font(.footnote)
                .foregroundStyle(Ink.secondary)

            Spacer(minLength: 0)

            Image(systemName: "checkmark")
                .font(.caption2.weight(.bold))
                .foregroundStyle(Brand.color)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 38)
        .background {
            RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                .fill(StatusTone.success.fill)
        }
        .overlay {
            RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                .strokeBorder(StatusTone.success.stroke, lineWidth: 0.75)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("已排配送，\(scheduleText(delivery))")
    }

    private func scheduleText(_ delivery: Delivery) -> String {
        guard let at = delivery.expectedAt else { return "已排上" }
        return at.dayTitle + " " + at.clockText
    }

    // MARK: 排期器

    private var scheduler: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Button {
                    closeScheduler()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left")
                            .font(.caption.weight(.bold))
                        Text("返回")
                            .font(.footnote.weight(.semibold))
                    }
                    .foregroundStyle(Color.primary)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 34)
                    .contentShape(Capsule(style: .continuous))
                    .background(Capsule(style: .continuous).fill(Color.primary.opacity(0.06)))
                }
                .buttonStyle(.pressScale)
                .accessibilityLabel("返回客户卡")

                VStack(alignment: .leading, spacing: 1) {
                    Text("排配送")
                        .font(PaperType.action)

                    Text(customer.nameLine)
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }

            VStack(alignment: .leading, spacing: 7) {
                fieldLabel("哪天送")

                HStack(spacing: 6) {
                    ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                        DatePill(
                            title: dayPillTitle(index, day),
                            number: String(Calendar.current.component(.day, from: day)),
                            selected: dayIndex == index,
                            still: still
                        ) {
                            guard dayIndex != index else { return }
                            Haptics.tap()
                            withAnimation(anim) { dayIndex = index }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 7) {
                fieldLabel("几点送")

                HStack(spacing: 6) {
                    ForEach(DeliverySlot.allCases) { option in
                        SlotChip(
                            title: option.rawValue,
                            selected: slot == option,
                            still: still
                        ) {
                            guard slot != option else { return }
                            Haptics.tap()
                            withAnimation(anim) { slot = option }
                        }
                    }
                }
            }

            VStack(spacing: 6) {
                Button {
                    confirm()
                } label: {
                    Text("确认配送 · \(scheduledDate.dayTitle) \(slot.rawValue)")
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(InkSolidButtonStyle())
                .accessibilityLabel("确认配送，\(scheduledDate.dayTitle) \(slot.rawValue)")

                Text("排好会写进配送列表，今天页也能看到这一单。")
                    .font(.caption2)
                    .foregroundStyle(Ink.tertiary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 2)
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(Ink.tertiary)
    }

    private func dayPillTitle(_ index: Int, _ day: Date) -> String {
        if index == 0 { return "今天" }
        if index == 1 { return "明天" }
        return day.weekdayShort
    }

    // MARK: 动作

    private func openScheduler() {
        guard !scheduling, !busy else { return }
        busy = true
        Haptics.tap()
        withAnimation(anim) { scheduling = true }
        releaseBusy()
    }

    private func closeScheduler() {
        guard scheduling, !busy else { return }
        busy = true
        Haptics.soft()
        withAnimation(anim) { scheduling = false }
        releaseBusy()
    }

    private func confirm() {
        guard !busy else { return }
        busy = true
        Haptics.success()

        let delivery = Delivery(
            guestName: customer.nameLine,
            phone: customer.phone ?? "",
            address: customer.addressLine ?? "",
            items: "",
            amount: 0,
            orderedAt: .now,
            expectedAt: scheduledDate
        )
        context.insert(delivery)
        guard SaveHelper.save(context, "这一单配送") else {
            // 没写进去就别挂在客户卡上：退回排期器，选好的日子还在
            context.delete(delivery)
            releaseBusy()
            return
        }

        withAnimation(anim) {
            scheduled = delivery
            scheduling = false
        }
        releaseBusy()
    }

    /// 只锁一小段时间：形变中途再点也能改方向，不做队列
    private func releaseBusy() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(still ? 120 : 260))
            busy = false
        }
    }

    // MARK: 电话

    private func call() {
        let digits = (customer.phone ?? "").filter(\.isNumber)
        guard digits.count >= 3, let url = URL(string: "tel://" + digits) else {
            phoneDraft = customer.phone ?? ""
            askingPhone = true
            return
        }
        Haptics.tap()
        openURL(url)
    }

    private func savePhoneAndCall() {
        let text = phoneDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = text.filter(\.isNumber)
        guard digits.count >= 3 else {
            Haptics.warning()
            return
        }
        guard SaveHelper.transaction(context, "保存电话", change: { customer.phone = text }) else { return }
        if let url = URL(string: "tel://" + digits) {
            openURL(url)
        }
    }
}

// MARK: - 日期药丸

/// 一天一颗：上面「今天 / 明天 / 周四」，下面那个日号。
/// 选中是品牌绿实底（固定用浅色档的深绿，白字两套外观下都够 4.5:1）。
private struct DatePill: View {
    let title: String
    let number: String
    let selected: Bool
    let still: Bool
    let action: () -> Void

    @State private var pop = false

    var body: some View {
        Button {
            action()
            bounce()
        } label: {
            VStack(spacing: 2) {
                Text(title)
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Text(number)
                    .font(PaperType.action)
                    .monospacedDigit()
            }
            .foregroundStyle(selected ? Color.white : Color.primary)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background {
                RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                    .fill(selected ? AnyShapeStyle(Brand.light) : AnyShapeStyle(Color.primary.opacity(0.05)))
            }
            .overlay {
                RoundedRectangle(cornerRadius: Radius.base, style: .continuous)
                    .strokeBorder(Color.primary.opacity(selected ? 0 : 0.10), lineWidth: 0.75)
            }
            .contentShape(RoundedRectangle(cornerRadius: Radius.base, style: .continuous))
        }
        .buttonStyle(.pressScale)
        .scaleEffect(pop ? 1.06 : 1)
        .animation(still ? Motion.fade : Motion.cardMorph, value: pop)
        .accessibilityLabel(selected ? "\(title) \(number) 日，已选中" : "\(title) \(number) 日")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func bounce() {
        guard !still else { return }
        pop = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            pop = false
        }
    }
}

// MARK: - 时段片

/// 上午 / 中午 / 下午 / 傍晚：选中的那颗弹一下（1 → 1.07 → 1），外面的调用点给轻震动。
/// 每个片子自己的弹跳状态，连点只重播自己那一下，不排队、不互相带。
private struct SlotChip: View {
    let title: String
    let selected: Bool
    let still: Bool
    let action: () -> Void

    @State private var pop = false

    var body: some View {
        Button {
            action()
            bounce()
        } label: {
            Text(title)
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .foregroundStyle(selected ? Color.white : Color.primary)
                .frame(maxWidth: .infinity, minHeight: 42)
                .background {
                    Capsule(style: .continuous)
                        .fill(selected ? AnyShapeStyle(Brand.light) : AnyShapeStyle(Color.primary.opacity(0.05)))
                }
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(Color.primary.opacity(selected ? 0 : 0.10), lineWidth: 0.75)
                }
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.pressScale)
        .scaleEffect(pop ? 1.07 : 1)
        .animation(still ? Motion.fade : Motion.cardMorph, value: pop)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func bounce() {
        guard !still else { return }
        pop = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            pop = false
        }
    }
}
