import SwiftUI

// MARK: - 阅读（今日 / 频道 / 文章 / 外观）

enum ReadingSection: String, CaseIterable, Identifiable {
    case today
    case channels

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: "今日"
        case .channels: "频道"
        }
    }
}

/// 今日页顶上的分类胶囊：全部 / 精选 / 收藏
enum FeedFilter: String, CaseIterable, Identifiable {
    case all
    case featured
    case favorites

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "全部"
        case .featured: "精选"
        case .favorites: "收藏"
        }
    }
}

enum ReadingDetail: Equatable {
    case article(String)
    case source(String)
    case appearance
}

struct ReadingView: View {
    var asPage: Bool = true

    @Environment(\.dismiss) private var dismiss

    @State private var store = ReadingStore.shared
    @State private var section: ReadingSection = .today
    @State private var filter: FeedFilter = .all
    @State private var channelFilter: ReadingCategory?
    @State private var detail: ReadingDetail?
    @State private var adding = false

    @AppStorage(ReadingAppearance.Keys.preset) private var presetRaw = ""
    @AppStorage(ReadingAppearance.Keys.size) private var storedSize = 0.0

    /// 横滑卡容器的明确高度：调大字号时容器和卡片一起长
    @ScaledMetric(relativeTo: .body) private var focusCardHeight: CGFloat = 214
    @ScaledMetric(relativeTo: .body) private var channelCardHeight: CGFloat = 132
    /// 卡片和容器之间上下各让出的 4pt：卡片阴影不被 ScrollView 截掉，卡片也永远不会顶满容器
    private let cardInset: CGFloat = 4

    private var appearance: ReadingAppearance {
        let preset = ReadingPreset(rawValue: presetRaw)
            ?? (ReadingType.kaiAvailable ? .book : .paper)
        let size = storedSize > 0
            ? min(max(storedSize, ReadingAppearance.minSize), ReadingAppearance.maxSize)
            : preset.baseSize
        return ReadingAppearance(preset: preset, size: size)
    }

    var body: some View {
        Group {
            if let detail {
                detailPage(detail)
            } else {
                listPage
            }
        }
        .task {
            if presetRaw.isEmpty {
                presetRaw = (ReadingType.kaiAvailable ? ReadingPreset.book : .paper).rawValue
            }
            await store.refreshIfNeeded()
        }
        .sheet(isPresented: $adding) {
            AddSourceSheet { name, url, category in
                await store.addSource(name: name, feedURL: url, category: category)
            }
        }
    }

    // MARK: 列表页

    private var listPage: some View {
        VStack(spacing: 0) {
            sectionSwitch

            if section == .today {
                todayFeed
            } else {
                channelList
            }
        }
        .pageChrome("阅读", enabled: asPage) {
            PageActionButton(icon: "textformat.size", label: "阅读外观") {
                Haptics.tap()
                detail = .appearance
            }
            PageCloseButton(label: "关闭阅读") { dismiss() }
        }
    }

    private var sectionSwitch: some View {
        HStack(spacing: 2) {
            ForEach(ReadingSection.allCases) { option in
                Button {
                    Haptics.tap()
                    section = option
                } label: {
                    Text(option.title)
                        .font(.subheadline.weight(section == option ? .semibold : .regular))
                        .foregroundStyle(section == option ? Color.primary : Ink.secondary)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 34)
                        .background(
                            section == option ? Color.primary.opacity(0.10) : Color.clear,
                            in: Capsule(style: .continuous)
                        )
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.pressScale)
                .accessibilityLabel(option.title)
                .accessibilityAddTraits(section == option ? [.isSelected] : [])
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }

    // MARK: 今日

    private var todayFeed: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                titleBlock
                filterChips

                if !failureLine.isEmpty {
                    failureBanner
                }

                if filter == .favorites {
                    favoritesBlock
                } else {
                    if !focusArticles.isEmpty {
                        focusCarousel
                    }
                    if !channelCards.isEmpty {
                        channelCarousel
                    }
                    articleListBlock
                }
            }
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .refreshable {
            await store.refresh()
            if store.failures.isEmpty { Haptics.success() } else { Haptics.warning() }
        }
    }

    /// 衬线大标题 + 日期
    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(filter == .favorites ? "收藏" : "今日")
                .font(.system(size: 34, weight: .bold, design: .serif))
                .foregroundStyle(.primary)

            Text(subtitleLine)
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(Ink.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.top, 2)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var subtitleLine: String {
        let day = Date.now.fullDayText
        if filter == .favorites {
            return "\(day) · 存了 \(store.favorites.count) 篇，断网也能读"
        }
        let fresh = filteredArticles.count
        return "\(day) · \(store.sources.count) 个源 · \(fresh) 篇"
    }

    private var filterChips: some View {
        HStack(spacing: 8) {
            ForEach(FeedFilter.allCases) { option in
                Button {
                    Haptics.tap()
                    filter = option
                } label: {
                    HStack(spacing: 5) {
                        Text(option.title)
                            .font(.footnote.weight(filter == option ? .semibold : .regular))

                        if option == .favorites, !store.favorites.isEmpty {
                            Text("\(store.favorites.count)")
                                .font(.caption2.weight(.semibold))
                                .monospacedDigit()
                        }
                    }
                    .foregroundStyle(filter == option ? Color(uiColor: .systemBackground) : Color.primary)
                    .padding(.horizontal, 13)
                    .frame(minHeight: 32)
                    .background(
                        filter == option ? Color.primary : Color.primary.opacity(0.07),
                        in: Capsule(style: .continuous)
                    )
                    .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.pressScale)
                .accessibilityLabel(option.title)
                .accessibilityAddTraits(filter == option ? [.isSelected] : [])
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
    }

    // MARK: 今日焦点（横滑 5 张）

    private var focusCarousel: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("今日焦点", trailing: "左右滑")

            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(Array(focusArticles.enumerated()), id: \.element.id) { index, article in
                        FocusCard(
                            article: article,
                            index: index + 1,
                            total: focusArticles.count,
                            // 卡片高度 = 容器 − 上下各让的 4
                            height: focusCardHeight - cardInset * 2
                        ) {
                            open(article)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, cardInset)
            }
            .scrollIndicators(.hidden)
            // 容器给死高度：横向滚动区的高度不再由卡片自己决定（大字号时跟着长）
            .frame(height: focusCardHeight)
        }
    }

    private var focusArticles: [ReadingArticle] {
        let pool = filteredArticles
        var seen = Set<String>()
        var picks: [ReadingArticle] = []

        for article in pool where !seen.contains(article.sourceID) {
            seen.insert(article.sourceID)
            picks.append(article)
            if picks.count == 5 { break }
        }
        if picks.count < 5 {
            let used = Set(picks.map(\.id))
            for article in pool where !used.contains(article.id) {
                picks.append(article)
                if picks.count == 5 { break }
            }
        }
        return picks
    }

    // MARK: 焦点专栏（频道卡横滑）

    private var channelCards: [ReadingSource] {
        store.sources.sorted { lhs, rhs in
            let left = latest(of: lhs.id)?.publishedAt ?? .distantPast
            let right = latest(of: rhs.id)?.publishedAt ?? .distantPast
            return left > right
        }
    }

    private var channelCarousel: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("焦点专栏", trailing: "\(store.sources.count) 个频道")

            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(channelCards) { source in
                        ChannelCard(
                            source: source,
                            unread: store.unreadCount(for: source.id),
                            latest: latest(of: source.id)?.title,
                            failed: store.failures[source.id] != nil,
                            height: channelCardHeight - cardInset * 2
                        ) {
                            Haptics.tap()
                            detail = .source(source.id)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, cardInset)
            }
            .scrollIndicators(.hidden)
            .frame(height: channelCardHeight)
        }
    }

    // MARK: 今天文章

    private var articleListBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionTitle("今天文章", trailing: "\(filteredArticles.count) 篇")

            if filteredArticles.isEmpty {
                EmptyStateView(
                    icon: "text.book.closed",
                    title: store.refreshing ? "正在拉取…" : "还没有文章",
                    message: store.refreshing
                        ? nil
                        : "下拉刷新一次；要是某个源一直不回来，到「频道」里看它为什么失败。"
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(filteredArticles.enumerated()), id: \.element.id) { index, article in
                        Button {
                            open(article)
                        } label: {
                            ReadingArticleRow(article: article)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(rowLabel(article))

                        if index < filteredArticles.count - 1 {
                            Rectangle()
                                .fill(Paper.hairline.opacity(0.7))
                                .frame(height: 0.5)
                                .padding(.leading, 68)
                        }
                    }
                }
                .glassCard(.light)
                .padding(.horizontal, 16)
            }
        }
    }

    private var favoritesBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionTitle("我的收藏", trailing: "\(store.favorites.count) 篇")

            if store.favorites.isEmpty {
                EmptyStateView(
                    icon: "bookmark",
                    title: "还没收藏",
                    message: "文章页右上角的书签点一下，就存到这儿；正文一起存下来，断网也能读。"
                )
            } else {
                contextNote("左滑取消收藏。正文和图片都在这台手机里，不用联网。")

                List {
                    ForEach(store.favorites) { article in
                        Button {
                            open(article)
                        } label: {
                            ReadingArticleRow(article: article, showSource: true)
                        }
                        .buttonStyle(.plain)
                        .cardRow()
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                Haptics.soft()
                                store.setFavorite(article.id, on: false)
                            } label: {
                                Label("取消收藏", systemImage: "bookmark.slash")
                            }
                        }
                        .accessibilityLabel(rowLabel(article) + "，收藏")
                    }
                }
                .listStyle(.plain)
                .listRowSpacing(0)
                .scrollContentBackground(.hidden)
                .frame(height: min(CGFloat(store.favorites.count) * 104 + 20, 560))
                .scrollIndicators(.hidden)
            }
        }
    }

    private func contextNote(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(Ink.tertiary)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
    }

    // MARK: 失败提示

    private var failureLine: String {
        guard !store.failures.isEmpty else { return "" }
        let names = store.sources
            .filter { store.failures[$0.id] != nil }
            .map(\.name)
        return names.isEmpty ? "" : names.joined(separator: "、")
    }

    private var failureBanner: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Warning.color)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text("\(failureLine) 这次没拉回来")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.primary)

                Text(failureLineDetail)
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Warning.color.opacity(0.10), in: RoundedRectangle(cornerRadius: Radius.base, style: .continuous))
        .padding(.horizontal, 16)
        .accessibilityElement(children: .combine)
    }

    private var failureLineDetail: String {
        store.sources
            .compactMap { source -> String? in
                guard let message = store.failures[source.id] else { return nil }
                return message
            }
            .prefix(3)
            .joined(separator: "\n")
    }

    // MARK: 频道页

    private var channelList: some View {
        List {
            if !failureLine.isEmpty {
                Section {
                    Text(failureLineDetail)
                        .font(.footnote)
                        .foregroundStyle(Warning.color)
                        .fixedSize(horizontal: false, vertical: true)
                        .cardRow()
                } header: {
                    Text("拉取失败").pinnedHeader()
                }
            }

            ForEach(ReadingCategory.allCases) { category in
                let items = store.sources.filter { $0.category == category }
                if !items.isEmpty, channelFilter == nil || channelFilter == category {
                    Section {
                        ForEach(items) { source in
                            Button {
                                Haptics.tap()
                                detail = .source(source.id)
                            } label: {
                                sourceRow(source)
                            }
                            .buttonStyle(.plain)
                            .cardRow(top: source.id == items.first?.id, bottom: source.id == items.last?.id)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    Haptics.soft()
                                    store.removeSource(source)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                            .accessibilityLabel("\(source.name)，\(category.title)，未读 \(store.unreadCount(for: source.id)) 条")
                        }
                    } header: {
                        Text("\(category.title) · \(items.count) 个源").pinnedHeader()
                    }
                }
            }

            Section {
                Button {
                    Haptics.tap()
                    adding = true
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "plus.circle")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(Brand.color)
                            .frame(width: 40, height: 40)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("添加订阅源")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text("名字 + RSS / Atom 地址，加之前先拉一次验证")
                                .font(.caption)
                                .foregroundStyle(Ink.secondary)
                        }

                        Spacer(minLength: 8)

                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Ink.tertiary)
                    }
                    .frame(minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .cardRow()
                .accessibilityLabel("添加订阅源")
            } footer: {
                Text("内置的源都能删；删错了再手动加回来就行。拉不到会写明是哪个源、什么原因，不会悄悄空着。")
                    .sectionNote()
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(Radius.gap)
        .paperBackground()
        .refreshable {
            await store.refresh()
            if store.failures.isEmpty { Haptics.success() } else { Haptics.warning() }
        }
    }

    private func sourceRow(_ source: ReadingSource) -> some View {
        let unread = store.unreadCount(for: source.id)
        let failed = store.failures[source.id]

        return HStack(spacing: 12) {
            SourceBadge(source: source, size: 40)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(source.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)

                    if source.builtin {
                        Text("内置")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Ink.tertiary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .strokeBorder(Paper.hairline, lineWidth: 0.75)
                            )
                    }
                }

                if let failed {
                    Text(failed)
                        .font(.caption)
                        .foregroundStyle(Warning.color)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(latest(of: source.id)?.title ?? "还没拉到文章")
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            if unread > 0 {
                Text("\(unread)")
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Neutral.badgeFill, in: Capsule())
                    .accessibilityLabel("\(unread) 条未读")
            }

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Ink.tertiary)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }

    // MARK: 明细页

    @ViewBuilder
    private func detailPage(_ detail: ReadingDetail) -> some View {
        switch detail {
        case .article(let id):
            ArticleReadingPage(
                articleID: id,
                appearance: appearance,
                onBack: { self.detail = nil }
            )
        case .source(let id):
            SourcePage(
                sourceID: id,
                onBack: { self.detail = nil },
                onOpen: { article in self.detail = .article(article.id) }
            )
        case .appearance:
            ReadingAppearancePage(
                preset: Binding(
                    get: { appearance.preset },
                    set: { presetRaw = $0.rawValue; storedSize = $0.baseSize }
                ),
                size: Binding(
                    get: { appearance.size },
                    set: { storedSize = $0 }
                ),
                onBack: { self.detail = nil }
            )
        }
    }

    // MARK: 小件

    private var filteredArticles: [ReadingArticle] {
        var list = store.articles
        switch filter {
        case .all:
            break
        case .featured:
            let cutoff = Date.now.addingTimeInterval(-3 * 86_400)
            let recent = list.filter { $0.publishedAt >= cutoff && $0.category == .article }
            list = recent.isEmpty ? Array(list.prefix(20)) : recent
        case .favorites:
            list = store.favorites
        }
        return list
    }

    private func latest(of sourceID: String) -> ReadingArticle? {
        store.articles.first { $0.sourceID == sourceID }
    }

    private func sectionTitle(_ title: String, trailing: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 8)

            if let trailing {
                Text(trailing)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Ink.tertiary)
            }
        }
        .padding(.horizontal, 16)
    }

    private func rowLabel(_ article: ReadingArticle) -> String {
        var parts = [article.sourceName, article.title]
        if !article.summary.isEmpty { parts.append(article.summary) }
        parts.append(article.relativeText)
        if article.isRead { parts.append("已读") }
        if article.isFavorite { parts.append("已收藏") }
        return parts.joined(separator: "，")
    }

    private func open(_ article: ReadingArticle) {
        Haptics.tap()
        store.markRead(article.id)
        detail = .article(article.id)
    }
}

// MARK: - 焦点大卡

struct FocusCard: View {
    let article: ReadingArticle
    let index: Int
    let total: Int
    /// 卡高由外面的容器给（容器高 − 上下 insets），卡自己不再写死 214
    var height: CGFloat = 214
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Text(article.sourceName)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Ink.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.primary.opacity(0.07), in: Capsule())

                    Spacer(minLength: 4)

                    Text(article.relativeText)
                        .font(.system(size: 11))
                        .foregroundStyle(Ink.tertiary)
                }

                Text(article.title)
                    .font(.system(size: 20, weight: .semibold, design: .serif))
                    .foregroundStyle(.primary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                if !article.summary.isEmpty {
                    Text(article.summary)
                        .font(.footnote)
                        .foregroundStyle(Ink.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 0)

                HStack(alignment: .firstTextBaseline) {
                    Text(article.category.title)
                        .font(.system(size: 10))
                        .foregroundStyle(Ink.tertiary)

                    Spacer(minLength: 8)

                    Text(String(format: "%02d/%02d", index, max(total, index)))
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Ink.tertiary)
                }
            }
            .padding(16)
            .frame(width: 288, height: height, alignment: .topLeading)
            .glassCard(.light)
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel("焦点 \(index)，\(article.sourceName)，\(article.title)，\(article.relativeText)")
    }
}

// MARK: - 频道小卡

struct ChannelCard: View {
    let source: ReadingSource
    let unread: Int
    let latest: String?
    let failed: Bool
    /// 卡高由外面的容器给（容器高 − 上下 insets）
    var height: CGFloat = 132
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    SourceBadge(source: source, size: 26)

                    Text(source.name)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Spacer(minLength: 0)
                }

                Text(latest ?? (failed ? "这个源拉不到" : "还没有文章"))
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)

                HStack(spacing: 6) {
                    Text(source.category.title)
                        .font(.system(size: 10))
                        .foregroundStyle(Ink.tertiary)

                    Spacer(minLength: 0)

                    if failed {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Warning.color)
                    } else if unread > 0 {
                        Text("\(unread) 未读")
                            .font(.system(size: 10, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(Ink.secondary)
                    }
                }
            }
            .padding(14)
            .frame(width: 168, height: height, alignment: .topLeading)
            .glassCard(.light)
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel("\(source.name)，\(unread) 条未读" + (failed ? "，这次没拉回来" : ""))
    }
}

// MARK: - 列表行

struct ReadingArticleRow: View {
    let article: ReadingArticle
    var showSource: Bool = true

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            SourceBadge(sourceName: article.sourceName, tint: nil, size: 40)

            VStack(alignment: .leading, spacing: 4) {
                Text(article.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(article.isRead ? Ink.secondary : Color.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                if !article.summary.isEmpty {
                    Text(article.summary)
                        .font(.caption)
                        .foregroundStyle(article.isRead ? Ink.tertiary : Ink.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                HStack(spacing: 6) {
                    if showSource {
                        Text(article.sourceName)
                            .font(.system(size: 10))
                            .foregroundStyle(Ink.tertiary)
                        Text("·")
                            .font(.system(size: 10))
                            .foregroundStyle(Ink.tertiary)
                    }

                    Text(article.relativeText)
                        .font(.system(size: 10))
                        .monospacedDigit()
                        .foregroundStyle(Ink.tertiary)

                    if article.isFavorite {
                        Image(systemName: "bookmark.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Brand.color)
                            .accessibilityHidden(true)
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        // 已读的文章整行退一档（标题变次要墨 + 轻一点的不透明度），一眼分得出读没读
        .opacity(article.isRead ? 0.72 : 1)
        .contentShape(Rectangle())
    }
}

// MARK: - 首字图标

struct SourceBadge: View {
    let name: String
    let tint: Color
    let size: CGFloat

    init(source: ReadingSource, size: CGFloat) {
        self.init(name: source.name, tint: source.tint, size: size)
    }

    init(sourceName: String, tint: Color?, size: CGFloat) {
        let seed = ReadingSource(
            name: sourceName,
            feedURL: sourceName,
            category: .article,
            builtin: false,
            addedAt: .now
        )
        self.init(name: sourceName, tint: tint ?? seed.tint, size: size)
    }

    init(name: String, tint: Color, size: CGFloat) {
        self.name = name
        self.tint = tint
        self.size = size
    }

    var body: some View {
        Text(String(name.prefix(1)))
            .font(.system(size: size * 0.42, weight: .semibold, design: .serif))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(tint, in: RoundedRectangle(cornerRadius: size * 0.30, style: .continuous))
            .accessibilityHidden(true)
    }
}

// MARK: - 文章页

struct ArticleReadingPage: View {
    let articleID: String
    let appearance: ReadingAppearance
    let onBack: () -> Void

    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    @State private var store = ReadingStore.shared
    @State private var reader = VoiceReader.shared
    @State private var progress: Double = 0
    @State private var summary: String?
    @State private var summaryError: String?
    @State private var summarizing = false
    @State private var copied = false

    private var article: ReadingArticle? { store.article(articleID) }
    private var speechID: String { "reading-\(articleID)" }
    private var speaking: Bool { reader.isSpeaking(id: speechID) }

    var body: some View {
        Group {
            if let article {
                content(article)
            } else {
                EmptyStateView(icon: "doc.text", title: "这篇找不到了", message: "可能已经从缓存里淘汰，回列表再打开一次。")
            }
        }
        .background { WallpaperBackground().ignoresSafeArea() }
        .toolbar(.hidden, for: .navigationBar)
        .scrollEdgeEffectStyle(.hard, for: .top)
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .task {
            store.markRead(articleID)
            await store.fetchBodyIfNeeded(articleID)
        }
        .onDisappear { if speaking { reader.stop() } }
    }

    // MARK: 顶栏（返回 + 工具条 + 进度条）

    private var topBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    Haptics.tap()
                    reader.stop()
                    onBack()
                } label: {
                    HeaderActionIcon(icon: "chevron.left")
                        .glassControl(Circle())
                }
                .buttonStyle(.pressScale)
                .accessibilityLabel("返回阅读列表")

                Spacer(minLength: 0)

                HStack(spacing: 0) {
                    iconButton(
                        article?.isFavorite == true ? "bookmark.fill" : "bookmark",
                        label: article?.isFavorite == true ? "取消收藏" : "收藏"
                    ) {
                        Haptics.tap()
                        store.toggleFavorite(articleID)
                    }

                    iconButton("sparkles", label: "AI 一句话摘要") {
                        Haptics.tap()
                        Task { await summarize() }
                    }

                    iconButton(speaking ? "stop.fill" : "speaker.wave.2", label: speaking ? "停止朗读" : "朗读这篇") {
                        guard let article else { return }
                        reader.toggle(article.speechText, id: speechID)
                    }

                    ShareLink(item: shareURL) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(Color(uiColor: .label))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("分享这篇")

                    iconButton("safari", label: "看原文") {
                        if let url = article.flatMap({ URL(string: $0.link) }) { openURL(url) }
                    }
                }
                .glassControl(Capsule(style: .continuous))
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 6)
            .background { PageBandBackground() }

            // 阅读进度条：2pt 细线，随滚动走
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color.primary.opacity(0.08))
                    Rectangle()
                        .fill(Brand.color)
                        .frame(width: max(geo.size.width * progress, progress > 0 ? 2 : 0))
                }
            }
            .frame(height: 2)
            .background { PageBandBackground() }
            .accessibilityHidden(true)
        }
    }

    private var shareURL: URL {
        article.flatMap { URL(string: $0.link) } ?? URL(string: "https://sspai.com")!
    }

    private func iconButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(icon == "bookmark.fill" ? Brand.color : Color(uiColor: .label))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressScale)
        .accessibilityLabel(label)
    }

    // MARK: 正文

    private func content(_ article: ReadingArticle) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(article.sourceName) · \(article.publishedAt.shortDay) \(article.publishedAt.clockText)")
                    .font(.system(size: 12))
                    .foregroundStyle(Ink.tertiary)
                    .monospacedDigit()
                    .padding(.bottom, 10)

                Text(article.title)
                    .font(appearance.headingFont)
                    .foregroundStyle(.primary)
                    .lineSpacing(CGFloat(appearance.titleSize * 0.16))
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .padding(.bottom, 14)

                summaryBlock

                if let image = article.imageURL, let url = URL(string: image) {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFit()
                                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                        case .failure:
                            EmptyView()
                        default:
                            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                                .frame(height: 160)
                                .overlay { ProgressView() }
                        }
                    }
                    .padding(.bottom, 18)
                    .accessibilityLabel("配图")
                }

                if article.paragraphs.isEmpty {
                    Text("这个源没给正文。点右上角「原文」，去网页上看。")
                        .font(appearance.bodyFont)
                        .foregroundStyle(Ink.secondary)
                } else {
                    ForEach(Array(article.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                        Text(paragraph)
                            .font(appearance.bodyFont)
                            .foregroundStyle(.primary)
                            .lineSpacing(appearance.lineSpacing)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                            .padding(.bottom, 18)
                    }
                }

                if FeedText.isThin(article.paragraphs) {
                    Text("源里只给了摘要，完整正文点右上角「原文」。")
                        .font(.footnote)
                        .foregroundStyle(Ink.tertiary)
                        .padding(.top, 2)
                }

                Rectangle()
                    .fill(Paper.hairline)
                    .frame(height: 0.5)
                    .padding(.vertical, 18)

                HStack(spacing: 10) {
                    Button {
                        Haptics.tap()
                        store.toggleFavorite(articleID)
                    } label: {
                        Label(
                            article.isFavorite ? "已收藏" : "收藏这篇",
                            systemImage: article.isFavorite ? "bookmark.fill" : "bookmark"
                        )
                        .font(.footnote.weight(.semibold))
                    }
                    .buttonStyle(.outlineCapsule(compact: true))

                    Button {
                        openURL(URL(string: article.link) ?? shareURL)
                    } label: {
                        Label("原文", systemImage: "safari")
                            .font(.footnote.weight(.semibold))
                    }
                    .buttonStyle(.outlineCapsule(compact: true))

                    Spacer(minLength: 0)
                }

                Text("正文来自 \(article.sourceName) 的订阅源；只有点「AI 摘要」时才把这篇正文发给设置里的 AI，别的账目不上传。")
                    .font(.caption)
                    .foregroundStyle(Ink.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: Double.self) { geometry in
            let scrollable = max(geometry.contentSize.height - geometry.containerSize.height, 1)
            return min(max(geometry.contentOffset.y / scrollable, 0), 1)
        } action: { _, newValue in
            progress = newValue
        }
    }

    @ViewBuilder
    private var summaryBlock: some View {
        if summarizing {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("AI 正在读这一篇…")
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
            }
            .padding(.bottom, 14)
        } else if let summary {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Brand.color)
                    Text("一句话摘要")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Ink.secondary)
                }

                Text(summary)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)


                HStack(spacing: 10) {
                    Button {
                        UIPasteboard.general.string = summary
                        copied = true
                        Haptics.success()
                    } label: {
                        Text(copied ? "已复制" : "复制")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(Ink.secondary)

                    Button {
                        reader.toggle(summary, id: speechID + "-summary")
                    } label: {
                        Text(reader.isSpeaking(id: speechID + "-summary") ? "停止" : "读这句")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(Ink.secondary)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: Radius.base, style: .continuous))
            .padding(.bottom, 16)
            .accessibilityElement(children: .combine)
        } else if let summaryError {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Warning.color)
                Text("摘要没出来：\(summaryError)")
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Warning.color.opacity(0.10), in: RoundedRectangle(cornerRadius: Radius.base, style: .continuous))
            .padding(.bottom, 14)
        }
    }

    private func summarize() async {
        guard let article, !summarizing else { return }
        summarizing = true
        summaryError = nil
        let config = AISettingsSnapshot.load()
        let result = await ReadingDigest.summarize(article: article, config: config)
        summarizing = false
        switch result {
        case .success(let text):
            summary = text
            Haptics.success()
        case .failure(let message):
            summary = nil
            summaryError = message.message
            Haptics.warning()
        }
    }
}

// MARK: - 单个源的列表页

struct SourcePage: View {
    let sourceID: String
    let onBack: () -> Void
    let onOpen: (ReadingArticle) -> Void

    @State private var store = ReadingStore.shared

    private var source: ReadingSource? { store.source(sourceID) }

    private var items: [ReadingArticle] {
        store.articles.filter { $0.sourceID == sourceID }
    }

    var body: some View {
        List {
            if let failure = store.failures[sourceID] {
                Section {
                    Text(failure)
                        .font(.footnote)
                        .foregroundStyle(Warning.color)
                        .fixedSize(horizontal: false, vertical: true)
                        .cardRow()
                }
            }

            Section {
                ForEach(items) { article in
                    Button {
                        Haptics.tap()
                        store.markRead(article.id)
                        onOpen(article)
                    } label: {
                        ReadingArticleRow(article: article, showSource: false)
                    }
                    .buttonStyle(.plain)
                    .cardRow(top: article.id == items.first?.id, bottom: article.id == items.last?.id)
                    .accessibilityLabel("\(article.title)，\(article.relativeText)")
                }
            } header: {
                Text("\(items.count) 篇").pinnedHeader()
            } footer: {
                Text("这个频道最近拉到的文章都在上面；已读的会淡下去。")
                    .sectionNote()
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(Radius.gap)
        .paperBackground()
        .refreshable { await store.refresh() }
        .pageChrome(source?.name ?? "频道", enabled: true, closeLabel: "返回阅读") { onBack() }
    }
}

// MARK: - 阅读外观

struct ReadingAppearancePage: View {
    @Binding var preset: ReadingPreset
    @Binding var size: Double
    let onBack: () -> Void

    private var appearance: ReadingAppearance {
        ReadingAppearance(preset: preset, size: size)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Radius.gap) {
                Text("外观只影响正文和标题，不改任何文章内容。选好就记住，下次打开还是这一套。")
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)

                VStack(spacing: 0) {
                    ForEach(Array(ReadingPreset.allCases.enumerated()), id: \.element.id) { index, option in
                        Button {
                            Haptics.tap()
                            preset = option
                            size = option.baseSize
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(option.title)
                                        .font(.system(size: 17, weight: .semibold, design: option.usesKai ? .serif : .serif))
                                        .foregroundStyle(.primary)

                                    Text(option.note + " · 正文 \(Int(option.baseSize))pt")
                                        .font(.caption)
                                        .foregroundStyle(Ink.secondary)
                                }

                                Spacer(minLength: 8)

                                if preset == option {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(Brand.color)
                                }
                            }
                            .frame(minHeight: 52)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .accessibilityLabel("\(option.title)，\(option.note)")
                        .accessibilityAddTraits(preset == option ? [.isSelected] : [])

                        if index < ReadingPreset.allCases.count - 1 {
                            Rectangle()
                                .fill(Paper.hairline)
                                .frame(height: 0.5)
                                .padding(.leading, 16)
                        }
                    }
                }
                .glassCard(.light)
                .padding(.horizontal, 16)

                if !ReadingType.kaiAvailable {
                    Text("这台手机没有装文楷（楷体）：书页档会自动用系统衬线（宋体）代替，字一样大、行一样松。")
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("字号")
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                        Spacer(minLength: 8)
                        Text("\(Int(size))pt")
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(Ink.secondary)
                    }

                    Slider(
                        value: $size,
                        in: ReadingAppearance.minSize...ReadingAppearance.maxSize,
                        step: 1
                    ) {
                        Text("正文字号")
                    } minimumValueLabel: {
                        Text("小").font(.caption2).foregroundStyle(Ink.tertiary)
                    } maximumValueLabel: {
                        Text("大").font(.caption2).foregroundStyle(Ink.tertiary)
                    }
                    .tint(.primary)
                    .accessibilityLabel("正文字号")
                    .accessibilityValue("\(Int(size)) 点")

                    Text("16 到 22 之间；标题比正文大 8pt，行距一直是字号的 1.6 倍。")
                        .font(.caption)
                        .foregroundStyle(Ink.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .glassCard(.light)
                .padding(.horizontal, 16)

                previewCard
            }
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .background { WallpaperBackground().ignoresSafeArea() }
        .toolbar(.hidden, for: .navigationBar)
        .scrollEdgeEffectStyle(.hard, for: .top)
        .pageChrome("阅读外观", enabled: true, closeLabel: "返回阅读") { onBack() }
    }

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("预览")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Ink.tertiary)

            Text("一碗面的账")
                .font(appearance.headingFont)
                .foregroundStyle(.primary)

            Text("午后两点，店里只剩最后一碗面。老板把账本合上，说今天收了八百四，还有两笔没收回。")
                .font(appearance.bodyFont)
                .lineSpacing(appearance.lineSpacing)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            Text("这就是正文在文章页里的样子：字号 \(Int(size))、行距 1.6 倍、段与段之间留白。")
                .font(appearance.bodyFont)
                .lineSpacing(appearance.lineSpacing)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(.strong)
        .padding(.horizontal, 16)
    }
}

// MARK: - 添加源

struct AddSourceSheet: View {
    let onSubmit: (_ name: String, _ url: String, _ category: ReadingCategory) async -> String?

    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var url = ""
    @State private var category: ReadingCategory = .article
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("添加订阅源")
                    .font(.title3.weight(.semibold))
                Spacer(minLength: 8)
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Ink.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressScale)
                .accessibilityLabel("关闭添加源")
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("名字")
                    .font(.caption)
                    .foregroundStyle(Ink.tertiary)
                TextField("例：少数派", text: $name)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: Radius.base, style: .continuous))
                    .accessibilityLabel("源名称")
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("RSS / Atom 地址")
                    .font(.caption)
                    .foregroundStyle(Ink.tertiary)
                TextField("https://sspai.com/feed", text: $url)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: Radius.base, style: .continuous))
                    .accessibilityLabel("源地址")
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("归到哪个频道")
                    .font(.caption)
                    .foregroundStyle(Ink.tertiary)

                HStack(spacing: 8) {
                    ForEach(ReadingCategory.allCases) { option in
                        Button {
                            Haptics.tap()
                            category = option
                        } label: {
                            Text(option.title)
                                .font(.footnote.weight(category == option ? .semibold : .regular))
                                .foregroundStyle(category == option ? Color(uiColor: .systemBackground) : Color.primary)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 34)
                                .background(
                                    category == option ? Color.primary : Color.primary.opacity(0.07),
                                    in: Capsule(style: .continuous)
                                )
                        }
                        .buttonStyle(.pressScale)
                        .accessibilityLabel(option.title)
                        .accessibilityAddTraits(category == option ? [.isSelected] : [])
                    }
                    Spacer(minLength: 0)
                }
            }

            if let error {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Warning.color)
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Warning.color.opacity(0.10), in: RoundedRectangle(cornerRadius: Radius.base, style: .continuous))
            }

            Button {
                Task { await submit() }
            } label: {
                HStack(spacing: 8) {
                    if busy { ProgressView().controlSize(.small) }
                    Text(busy ? "正在拉一次验证…" : "加进来")
                }
            }
            .buttonStyle(.solidCapsule)
            .disabled(busy)

            Text("加之前会先真拉一次：拉不到就不加，原因写在上面的红框里。")
                .font(.caption)
                .foregroundStyle(Ink.tertiary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Paper.background.ignoresSafeArea())
        .presentationDetents([.height(520), .large])
        .presentationDragIndicator(.visible)
    }

    private func submit() async {
        guard !busy else { return }
        busy = true
        error = nil
        let message = await onSubmit(name, url, category)
        busy = false
        if let message {
            error = message
            Haptics.warning()
        } else {
            Haptics.success()
            dismiss()
        }
    }
}
