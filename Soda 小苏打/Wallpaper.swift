import SwiftUI
import PhotosUI
import UIKit

/// 壁纸设置页：改浅色 / 深色各一张，点开先试铺预览，按「用这张」才落盘。
///
/// 第 34 轮只做了拆分：色板在 `WallpaperPalette.swift`、渲染在 `WallpaperRenderer.swift`、
/// 照片与开关存在 `WallpaperStore.swift`、页面底在 `WallpaperBackground.swift`，这里只剩这一页。
struct WallpaperView: View {
    /// 从侧边栏整屏打开时走页眉制；从设置推入时仍用系统导航栏（带返回）
    var asPage: Bool = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.visualQuality) private var quality
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var store = WallpaperStore.shared
    /// 节日主题包：手动挑的那三张 + 「自动跟节日」
    @State private var themes = FestivalThemeStore.shared

    /// 正在编辑哪一套（浅色 / 深色各存一份）
    @State private var editing: ColorScheme = .light
    @State private var picked: PhotosPickerItem?
    @State private var busy = false
    @State private var failed = false
    /// 正在「试铺」的那一张（未确认）：整页背景、页眉标题带都跟着它走
    @State private var draft = WallpaperDraft.shared
    /// 点开预览的那一张；nil = 还在挑选。预览时整页铺着它，底部给确认按钮
    @State private var previewing: WallpaperKind?

    private var target: ColorScheme { editing }
    private var light: Bool { target != .dark }
    /// 已存下来的那张
    private var current: WallpaperKind { store.kind(for: target) }
    /// 换阶段的动画：省电档不插值，减弱动效只淡入
    private var stageAnimation: Animation? {
        Motion.fx(reduceMotion ? Motion.fade : Motion.spring, quality)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                if let kind = previewing {
                    previewStage(kind)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                } else {
                    picker
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // 整页铺着正在试铺的那张：预览时看到的就是铺上去之后的样子
            .background { WallpaperBackground(lightOverride: light) }
            .navigationTitle(asPage ? "" : "壁纸")
            .navigationBarTitleDisplayMode(.inline)
            // 预览时页眉那颗圆钮先退预览，再退整页
            .pageChrome("壁纸", enabled: asPage, closeLabel: previewing == nil ? "关闭壁纸" : "先不换这张") {
                if previewing == nil {
                    dismiss()
                } else {
                    cancelPreview()
                }
            }
            .toolbar {
                if !asPage {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭") { dismiss() }
                    }
                }
            }
            .onAppear { editing = scheme }
            .onChange(of: editing) { _, _ in
                // 换一套就从头选：没确认的选择和预览都不带过去
                draft.kind = nil
                withAnimation(stageAnimation) { previewing = nil }
            }
            .onDisappear {
                // 没按确认就离开：什么都不存，回来还是原来那张
                draft.kind = nil
                previewing = nil
            }
            // 分段控件切到哪一套，整页就按哪一套的外观渲染：
            // preferredColorScheme 跟随 editing——选浅色就是白底墨字 + 浅色壁纸，选深色同理，
            // 预览、缩略图、玻璃卡的对比度全部跟真机铺上去的那一套一致。
            .preferredColorScheme(editing)
            .onChange(of: picked) { _, item in
                guard let item else { return }
                busy = true
                Task { @MainActor in
                    defer { busy = false }
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        if store.setPhoto(data, for: target) {
                            // 照片在选中那一刻就已经存下：直接打开预览看一眼效果
                            withAnimation(stageAnimation) {
                                draft.kind = .photo
                                previewing = .photo
                            }
                        } else {
                            failed = true
                        }
                    } else {
                        failed = true
                    }
                    picked = nil
                }
            }
            .alert("这张照片读不出来", isPresented: $failed) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text("换一张试试，或者先用内置网格。")
            }
        }
    }

    // MARK: 挑选

    /// 挑选阶段：改哪一套 + 两列大预览 + 底部（照片 / 恢复默认 / 说明）
    private var picker: some View {
        ScrollView {
            VStack(spacing: Radius.gap) {
                schemeCard
                grid
                festivalSection
                sceneSection
                footer
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .scrollEdgeEffectHidden(true, for: .top)
        .scrollEdgeEffectHidden(true, for: .bottom)
    }

    // MARK: 预览（点开一张卡）

    /// 点开一张之后整页变成预览：壁纸铺满整屏，中间是「今天页」的实尺寸样张，
    /// 底部一颗确认按钮——按下去才真的存下。
    private func previewStage(_ kind: WallpaperKind) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Text("预览")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Ink.secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Neutral.rowFill, in: Capsule())

                Text(kind.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)

                Text(light ? "浅色" : "深色")
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)

                Spacer(minLength: 8)
            }
            .padding(.horizontal, 4)

            GeometryReader { geo in
                let size = mockSize(in: geo.size)
                mockPage(kind)
                    .frame(width: size.width, height: size.height)
                    .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 34, style: .continuous)
                            .strokeBorder(Color.white.opacity(light ? 0.55 : 0.24), lineWidth: 1)
                    }
                    .shadow(color: .black.opacity(light ? 0.16 : 0.40), radius: 18, y: 10)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(kind.title)预览：\(light ? "浅色" : "深色")壁纸下的今天页")
            }

            confirmPanel(kind)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    /// 样张的尺寸：按 1:2 竖屏比例，高度封在 440 以内（再高就只剩一片空壁纸）
    private func mockSize(in available: CGSize) -> CGSize {
        let ratio: CGFloat = 2.0
        let cap = min(max(available.height, 180), 440)
        var width = min(max(available.width - 24, 120), 300)
        var height = width * ratio
        if height > cap {
            height = cap
            width = height / ratio
        }
        return CGSize(width: width, height: height)
    }

    /// 样张：真的壁纸 + 真的玻璃卡，按今天页的版式缩一版
    private func mockPage(_ kind: WallpaperKind) -> some View {
        GeometryReader { geo in
            ZStack {
                WallpaperFill(size: geo.size, kindOverride: kind, lightOverride: light)
                mockContent
            }
        }
    }

    private var mockContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("今天")
                    .font(.system(size: 24, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)

                Spacer(minLength: 4)

                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                    Image(systemName: "line.3.horizontal")
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 11)
                .frame(height: 30)
                .glassControl(Capsule())
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("今日收款")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Ink.secondary)
                Text("¥8,400.00")
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text("已收 3 笔 · 微信 2 笔")
                    .font(.system(size: 10))
                    .foregroundStyle(Ink.secondary)
                    .lineLimit(1)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(.strong)

            HStack(spacing: 8) {
                mockStat(label: "待收", value: "¥42,800", note: "3 笔未结")
                mockStat(label: "待办", value: "3 件", note: "1 件今天到期")
            }

            VStack(spacing: 9) {
                HStack(spacing: 6) {
                    Text("今天要送")
                        .font(.system(size: 11, weight: .semibold))
                    Spacer(minLength: 4)
                    Text("2 单")
                        .font(.system(size: 10))
                        .foregroundStyle(Ink.secondary)
                }

                mockDelivery(name: "老周烟酒", pill: "晚了 6 小时", tone: .warning, amount: "¥96.00")
                mockDelivery(name: "王姐（3 号楼）", pill: "待送", tone: .neutral, amount: "¥38.00")
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(.strong)

            Spacer(minLength: 0)

            HStack(spacing: 16) {
                Text("今天")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Brand.color)
                Image(systemName: "checkmark.circle")
                Image(systemName: "calendar")
                Image(systemName: "chart.bar.fill")
            }
            .font(.system(size: 12))
            .foregroundStyle(Ink.secondary)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .glassControl(Capsule())
        }
        .padding(.horizontal, 12)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    private func mockStat(label: String, value: String, note: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Ink.secondary)
            Text(value)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(note)
                .font(.system(size: 10))
                .foregroundStyle(Ink.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    /// 样张里的一条配送：名字 + 小胶囊 + 金额
    private func mockDelivery(name: String, pill: String, tone: StatusTone, amount: String) -> some View {
        HStack(spacing: 6) {
            Text(name)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Text(pill)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(tone.ink)
                .lineLimit(1)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(tone.fill, in: Capsule())

            Spacer(minLength: 4)

            Text(amount)
                .font(.system(size: 10))
                .monospacedDigit()
                .foregroundStyle(Ink.secondary)
                .lineLimit(1)
        }
    }

    /// 底部一条：这张叫什么 + 确认按钮（确认是唯一落盘的动作）
    private func confirmPanel(_ kind: WallpaperKind) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(kind.title)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Spacer(minLength: 8)

                if kind == current {
                    StatusPill(text: "正在使用", tone: .success, icon: "checkmark")
                }
            }

            Text(kind == current ? "整页背景和页眉标题带就是这张。" : "整页背景和页眉标题带会一起换成这张。")
                .font(.caption)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Button {
                    cancelPreview()
                } label: {
                    Text("换一张")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.outlineCapsule)

                Button {
                    commit(kind)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                        Text(kind == current ? "正在使用" : "用这张")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.solidCapsule)
                .disabled(kind == current)
                .opacity(kind == current ? 0.45 : 1)
            }
        }
        .padding(14)
        .glassCard(.strong)
    }

    // MARK: 改哪一套

    private var schemeCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("改哪一套")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Ink.secondary)

                Picker("外观", selection: $editing) {
                    Text("浅色").tag(ColorScheme.light)
                    Text("深色").tag(ColorScheme.dark)
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("改哪一套壁纸")
                .accessibilityHint("浅色和深色各存一张")

                Text("点一张卡就打开预览：整页背景和页眉标题带立刻换成它，底部按「用这张」才存下来。现在用的是\(light ? "浅色" : "深色")：\(current.title)。")
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: 材质选择器（两列大预览）

    private var grid: some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: 12),
                GridItem(.flexible(), spacing: 12)
            ],
            spacing: 14
        ) {
            ForEach(WallpaperKind.builtIns) { kind in
                Button {
                    select(kind)
                } label: {
                    WallpaperTile(kind: kind, light: light, selected: current == kind)
                }
                .buttonStyle(.pressScale)
                .accessibilityLabel(kind.title)
                .accessibilityValue(current == kind ? "正在使用" : "点开预览")
                .accessibilityAddTraits(current == kind ? [.isSelected] : [])
            }

            photoTile
        }
    }

    @ViewBuilder
    private var photoTile: some View {
        if store.photo(for: target) == nil {
            // 还没照片：这个格子本身就是相册入口
            PhotosPicker(selection: $picked, matching: .images, photoLibrary: .shared()) {
                WallpaperTile(kind: .photo, light: light, selected: false, busy: busy)
            }
            .buttonStyle(.pressScale)
            .accessibilityLabel("从相册选一张照片")
        } else {
            // 已经有照片：点了看预览，换照片在页底那一排
            Button {
                select(.photo)
            } label: {
                WallpaperTile(kind: .photo, light: light, selected: current == .photo, photo: store.photo(for: target))
            }
            .buttonStyle(.pressScale)
            .accessibilityLabel("照片壁纸")
            .accessibilityValue(current == .photo ? "正在使用" : "点开预览")
        }
    }

    // MARK: 节日主题包

    /// 三张节日壁纸 + 「自动跟节日」开关。
    /// 节日主题 = 壁纸 + 强调色：选了它，全 App 的绿就换成这个节日的色，平时仍是绿。
    private var festivalSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("节日主题")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Ink.secondary)

                Spacer(minLength: 8)

                Text("换壁纸也换强调色")
                    .font(.caption2)
                    .foregroundStyle(Ink.tertiary)
            }

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12)
                ],
                spacing: 14
            ) {
                ForEach(WallpaperKind.festivalPack) { kind in
                    Button {
                        select(kind)
                    } label: {
                        WallpaperTile(kind: kind, light: light, selected: current == kind)
                    }
                    .buttonStyle(.pressScale)
                    .accessibilityLabel(kind.title + "，" + (kind.festivalTheme?.note ?? "节日主题"))
                    .accessibilityValue(current == kind ? "正在使用" : "点开预览")
                    .accessibilityAddTraits(current == kind ? [.isSelected] : [])
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: Binding(
                    get: { themes.follow },
                    set: { themes.setFollow($0) }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("自动跟节日")
                            .font(.subheadline.weight(.semibold))

                        Text("到日子自己换，节过切回晨光 / 墨绿光")
                            .font(.caption2)
                            .foregroundStyle(Ink.tertiary)
                    }
                }
                .tint(Brand.color)
                .frame(minHeight: 44)
                .accessibilityLabel("自动跟节日")
                .accessibilityHint("节日到了换主题，节日过了切回默认壁纸")

                Text(autoLine)
                    .font(.caption2)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(.light, radius: Radius.card)

            Text("节日主题一次换两张（浅色和深色都换成这个节），用的还是同一套壁纸渲染；四套都不吃金：圣诞深松绿 + 酒红、春节朱砂红、端午艾草绿、中秋月色蓝灰。自动跟节日在节前 3 天起、节后 2 天止。")
                .formNote()
                .padding(.horizontal, 4)
        }
    }

    private var autoLine: String {
        if let active = FestivalTheme.active() {
            return "现在正过节：\(active.title)。铺上「\(active.title)」壁纸，强调色也一起换。"
        }
        if let next = FestivalTheme.upcoming() {
            return "现在不在节日窗口里，最近的是「\(next.theme.title)」（\(next.day.shortDay)）。"
        }
        return "现在不在节日窗口里。"
    }

    // MARK: 场景壁纸

    /// 冬日雪景这一张：只换壁纸，不跟日子自动上、也不换强调色（品牌绿照旧）。
    /// 和节日主题分成两节，是因为点它之后全 App 的颜色不会变——这件事得先说清楚。
    private var sceneSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("场景壁纸")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Ink.secondary)

                Spacer(minLength: 8)

                Text("只换壁纸")
                    .font(.caption2)
                    .foregroundStyle(Ink.tertiary)
            }

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12)
                ],
                spacing: 14
            ) {
                ForEach(WallpaperKind.scenePack) { kind in
                    Button {
                        select(kind)
                    } label: {
                        WallpaperTile(kind: kind, light: light, selected: current == kind)
                    }
                    .buttonStyle(.pressScale)
                    .accessibilityLabel(kind.title + "，场景壁纸")
                    .accessibilityValue(current == kind ? "正在使用" : "点开预览")
                    .accessibilityAddTraits(current == kind ? [.isSelected] : [])
                }
            }

            Text("场景壁纸只有这一张，只能手动选：不会跟日子自己上来，也不改强调色——铺上之后全 App 仍是品牌绿。中秋有自己的月、玉兔和桂花，在上一节「节日主题」里。")
                .formNote()
                .padding(.horizontal, 4)
        }
    }

    // MARK: 底部

    private var footer: some View {
        VStack(spacing: 10) {
            if store.photo(for: target) != nil {
                HStack(spacing: 10) {
                    PhotosPicker(selection: $picked, matching: .images, photoLibrary: .shared()) {
                        Text("换一张照片")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.primary)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 44)
                            .contentShape(Capsule(style: .continuous))
                            .glassControl(Capsule(style: .continuous))
                    }
                    .accessibilityLabel("换一张照片")

                    Button {
                        Haptics.soft()
                        store.reset(target)
                        themes.syncAccent()
                        draft.kind = nil
                        previewing = nil
                    } label: {
                        Text("移除照片")
                            .font(.footnote.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassCapsule)
                }
            }

            Button {
                Haptics.soft()
                store.resetAll()
                themes.syncAccent()
                draft.kind = nil
                previewing = nil
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.footnote.weight(.semibold))
                    Text("恢复默认壁纸")
                        .font(.footnote.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassCapsule)
            .disabled(store.isDefault)
            .opacity(store.isDefault ? 0.5 : 1)
            .accessibilityHint("浅色回到晨光网格，深色回到墨绿光")

            Text("照片选好就直接存下，会先模糊、再按平均色压暗或提亮，保证文字对比度。壁纸只存在这台手机里，不联网、不上传。")
                .font(.caption2)
                .foregroundStyle(Ink.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
        }
    }

    // MARK: 动作

    /// 点一张：整页立刻铺上它（不落盘），并进入预览
    private func select(_ kind: WallpaperKind) {
        Haptics.tap()
        withAnimation(stageAnimation) {
            draft.kind = kind
            previewing = kind
        }
    }

    /// 退出预览：页底回到已存的那张
    private func cancelPreview() {
        Haptics.soft()
        draft.kind = nil
        withAnimation(stageAnimation) { previewing = nil }
    }

    /// 确认：这才真的写进 UserDefaults（照片在选相册时就已经存下）
    private func commit(_ kind: WallpaperKind) {
        if kind.spec != nil, kind != current {
            store.setKind(kind, for: target)
            Haptics.success()
        }
        draft.kind = nil
        withAnimation(stageAnimation) { previewing = nil }
        // 选了节日主题就跟着换强调色；选回普通壁纸就回到定版绿
        themes.syncAccent()
    }
}

/// 材质选择器里的一张：大预览 + 名字，选中的描一圈品牌绿 + 右上角勾。
/// 预览用的是**真正铺上去的那套网格和光晕**，不是示意色块。
struct WallpaperTile: View {
    let kind: WallpaperKind
    var light: Bool
    var selected: Bool
    var photo: UIImage? = nil
    var busy: Bool = false

    private var placeholder: Bool { kind == .photo && photo == nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                // 尺寸完全由白噪声底（Color.clear + 固定高度）定：
                // 里面的预览是 GeometryReader / 照片，都不该影响格子高度
                Color.clear
                    .frame(height: 116)
                    .overlay {
                        if placeholder {
                            ZStack {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(Color.primary.opacity(0.05))

                                VStack(spacing: 6) {
                                    if busy {
                                        ProgressView()
                                    } else {
                                        Image(systemName: "photo.badge.plus")
                                            .font(.system(size: 22, weight: .regular))
                                            .foregroundStyle(Ink.secondary)
                                        Text("从相册选")
                                            .font(.caption2)
                                            .foregroundStyle(Ink.secondary)
                                    }
                                }
                            }
                        } else {
                            WallpaperPreview(kind: kind, light: light, photo: photo)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(
                                selected ? Brand.color : Color.primary.opacity(0.16),
                                lineWidth: selected ? 2.5 : 1
                            )
                    }

                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Brand.color, Color.white)
                        .padding(8)
                }
            }

            Text(kind.title)
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.primary : Ink.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
    }
}
