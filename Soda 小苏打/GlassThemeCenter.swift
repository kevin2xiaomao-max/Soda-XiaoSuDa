import SwiftUI

// MARK: - Theme Center（一期：关闭 / 大气玻璃）

/// 设置 → 视觉效果 → 玻璃主题。真正能用的主题中心：
/// 两个预设（`off` / `atmos`）、当前壁纸与外观、四级玻璃的实时样张。
///
/// 三条硬约束：
/// 1. 预览用的就是 App 里那一个 `GlassBackdrop` + 同一个 Resolver，看到什么就渲染什么；
/// 2. 切换只写 `GlassThemeStore`（三个新键），**不碰**壁纸 / 节日 / 强调色 / 视觉效果的任何键；
/// 3. 没有本地 `@State` 缓存 `GlassSpec`：主题 / 明暗 / 档位 / 降低透明度一变就重算。
struct GlassThemeCenterView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.visualQuality) private var quality

    @State private var store = GlassThemeStore.shared
    @State private var walls = WallpaperStore.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Radius.gap) {
                    statusCard

                    sectionTitle("主题")
                    ForEach(GlassTheme.allCases) { option in
                        themeRow(option)
                    }

                    sectionTitle("四级玻璃 · 实时样张")
                    controlPreview
                    ForEach(GlassTier.allCases) { tier in
                        TierPreviewCard(tier: tier)
                    }

                    noteCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 28)
            }
            .paperBackground()
            .navigationTitle("")
            .pageChrome("玻璃主题", enabled: true, closeLabel: "关闭玻璃主题") {
                dismiss()
            }
            .navigationBarTitleDisplayMode(.inline)
            .tint(.primary)
        }
    }

    // MARK: 当前状态

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: store.theme.icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Brand.color)
                    .frame(width: 36, height: 36)
                    .background(Brand.color.opacity(0.14), in: Circle())
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(store.theme.title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(store.theme.english)
                        .font(.caption)
                        .foregroundStyle(Ink.tertiary)
                }

                Spacer(minLength: 6)

                Text(store.theme == .atmos ? "已启用" : "未启用")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(store.theme == .atmos ? StatusTone.success.ink : Ink.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        (store.theme == .atmos ? StatusTone.success.fill : Neutral.rowFill),
                        in: Capsule(style: .continuous)
                    )
            }

            VStack(spacing: 0) {
                infoLine("壁纸", "\(walls.kind(for: scheme).title)")
                infoLine("外观", scheme == .dark ? "深色（跟随系统）" : "浅色（跟随系统）")
                infoLine("视觉效果", quality.title)
                infoLine("降低透明度", reduceTransparency ? "已开启 → 全部实色" : "未开启")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.strong)
    }

    private func infoLine(_ title: String, _ value: String) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
            Spacer(minLength: 8)
            Text(value)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(minHeight: 30)
        .accessibilityElement(children: .combine)
    }

    // MARK: 主题选择

    private func themeRow(_ option: GlassTheme) -> some View {
        let isOn = store.theme == option

        return Button {
            guard !isOn else { return }
            Haptics.tap()
            store.select(option)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: option.icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isOn ? Brand.color : Ink.secondary)
                    .frame(width: 30, height: 30)
                    .background(
                        (isOn ? Brand.color.opacity(0.14) : Neutral.rowFill),
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(option.title)
                        .font(.subheadline.weight(isOn ? .semibold : .regular))
                        .foregroundStyle(.primary)
                    Text(option.caption)
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 8)

                if isOn {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Brand.color)
                        .accessibilityHidden(true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard()
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(option.title)，\(option.caption)")
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }

    // MARK: 控件样张（T1）

    private var controlPreview: some View {
        HStack(spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Ink.secondary)
                    .accessibilityHidden(true)
                Text("搜索")
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .frame(height: Radius.control)
            .glassControl(Capsule(style: .continuous))
            .accessibilityHidden(true)

            Image(systemName: "plus")
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(Color(uiColor: .label))
                .frame(width: Radius.control, height: Radius.control)
                .glassControl(Circle())
                .accessibilityHidden(true)
        }
        .padding(.bottom, 2)
    }

    // MARK: 说明

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("说明")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Ink.secondary)
                .accessibilityAddTraits(.isHeader)

            Text("「关闭」就是现在的界面：卡片仍走系统液态玻璃，一个像素都不变。「大气玻璃」把每一层玻璃的填充、描边、高光、内暗边、阴影、圆角交给同一套令牌解析；颜色由壁纸折射提供，不铺大面积白底。")
                .font(.caption)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Text("切换立刻生效：不用退出去、不用重进页面、也不用重启。选过「大气玻璃」再关掉，下次打开还是关着，选择记在本机。")
                .font(.caption)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Text("降低透明度、省电档一律退回实色纸面；精简档关掉 T3 / T4 的实时材质，四级仍靠填充、描边、阴影分得开。")
                .font(.caption)
                .foregroundStyle(Ink.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 4)
        .padding(.horizontal, 2)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.medium))
            .foregroundStyle(Ink.secondary)
            .padding(.top, 4)
            .padding(.horizontal, 2)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - 一级玻璃样张

/// 一个 Tier 的实时样张：圆角、内边距、材质有无都按解析结果来，
/// 所以「关闭」时四张会长得一样（正是现状），开了「大气玻璃」才分得出层级。
private struct TierPreviewCard: View {
    let tier: GlassTier

    @Environment(\.glassTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.visualQuality) private var quality
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var spec: GlassSpec {
        GlassThemeResolver.spec(
            tier: tier,
            theme: theme,
            scheme: scheme,
            quality: quality,
            reduceTransparency: reduceTransparency
        )
    }

    var body: some View {
        let values = spec

        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(tier.code) · \(tier.title)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(tier.cue)
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(summary(values))
                    .font(.caption2)
                    .foregroundStyle(Ink.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 6)

            Text("¥1,280")
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .padding(values.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            GlassBackdrop(
                shape: RoundedRectangle(cornerRadius: values.radius, style: .continuous),
                tier: tier
            )
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(tier.code) \(tier.title)，\(tier.cue)")
    }

    /// 样张下面一行小字：圆角 / 内距 / 材质
    private func summary(_ values: GlassSpec) -> String {
        var parts = ["圆角 \(Int(values.radius))", "内距 \(Int(values.padding))"]
        if values.solid {
            parts.append("实色降级")
        } else if !spec.isAtmos {
            parts.append("主题关闭")
        } else if values.usesMaterial {
            parts.append("带 Material")
        } else {
            parts.append("无 Material")
        }
        return parts.joined(separator: " · ")
    }
}
