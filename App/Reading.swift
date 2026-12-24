import Foundation
import SwiftUI
import UIKit

// MARK: - 频道

/// 频道页的分类：文章（深度）/ 资讯（快讯）/ 社区（论坛）
enum ReadingCategory: String, Codable, CaseIterable, Identifiable {
    case article
    case news
    case community

    var id: String { rawValue }

    var title: String {
        switch self {
        case .article: "文章"
        case .news: "资讯"
        case .community: "社区"
        }
    }
}

// MARK: - 订阅源

struct ReadingSource: Codable, Identifiable, Equatable, Hashable {
    var name: String
    var feedURL: String
    var category: ReadingCategory
    /// 内置源：可以删，删了在「添加源」里能手动加回来
    var builtin: Bool
    var addedAt: Date

    var id: String { feedURL }

    /// 首字图标上的那个字
    var initial: String { String(name.trimmingCharacters(in: .whitespaces).prefix(1)) }

    /// 首字图标的颜色：按名字算，刷新前后不会换色（不用 hashValue：每次启动都不一样）
    var tint: Color {
        let sum = name.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return ReadingPalette.colors[sum % ReadingPalette.colors.count]
    }
}

enum ReadingPalette {
    /// 六种低饱和色（绿、青蓝、紫、酒红、橄榄、棕）：只用在首字图标上，
    /// 不铺底、不染正文；金色系一律不出现（和 App 的「无金」一致）
    static let colors: [Color] = [
        Color(rgb: 0x146B52),
        Color(rgb: 0x2F6E8F),
        Color(rgb: 0x5B4B8A),
        Color(rgb: 0x8C3B45),
        Color(rgb: 0x3F5E3A),
        Color(rgb: 0x7A4B2A)
    ]
}

// MARK: - 一篇文章（也存正文，收藏后离线可读）

struct ReadingArticle: Codable, Identifiable, Equatable {
    var id: String
    var sourceID: String
    var sourceName: String
    var category: ReadingCategory
    var title: String
    /// 列表里的两行摘要
    var summary: String
    var link: String
    var publishedAt: Date
    var imageURL: String?
    /// 正文段落（源里给的，或抓回来的）：收藏也带它，离线能读
    var paragraphs: [String]
    /// 有没有去原文抓过正文（只抓一次，失败也记下，别每次打开都重来）
    var fetchedBody: Bool
    var readAt: Date?
    var favoriteAt: Date?
    var fetchedAt: Date

    var isRead: Bool { readAt != nil }
    var isFavorite: Bool { favoriteAt != nil }

    /// 列表里那一行相对时间：3 小时前 / 昨天 / 3月12日
    var relativeText: String {
        let seconds = Date.now.timeIntervalSince(publishedAt)
        if seconds < 60 { return "刚刚" }
        if seconds < 3600 { return "\(Int(seconds / 60)) 分钟前" }
        if seconds < 86_400 { return "\(Int(seconds / 3600)) 小时前" }
        if seconds < 7 * 86_400 { return "\(Int(seconds / 86_400)) 天前" }
        return publishedAt.shortDay
    }

    /// 朗读用：标题 + 正文
    var speechText: String {
        ([title] + paragraphs).joined(separator: "。")
    }

    var bodyText: String {
        paragraphs.joined(separator: "\n")
    }
}

// MARK: - 内置源

enum ReadingBuiltins {
    /// 只列已经批准联网的六个源；其余（InfoQ 中文、开源中国、V2EX）等域名批下来再加。
    static let all: [ReadingSource] = [
        source("IT之家", "https://www.ithome.com/rss/", .news),
        source("虎嗅", "https://rss.huxiu.com/", .news),
        source("少数派", "https://sspai.com/feed", .article),
        source("爱范儿", "https://www.ifanr.com/feed", .article),
        source("小众软件", "https://feeds.appinn.com/appinns/", .article),
        source("阮一峰", "https://www.ruanyifeng.com/blog/atom.xml", .article)
    ]

    private static func source(_ name: String, _ url: String, _ category: ReadingCategory) -> ReadingSource {
        ReadingSource(
            name: name,
            feedURL: url,
            category: category,
            builtin: true,
            addedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
    }
}

// MARK: - 源地址校正（第 68 轮）

/// RSS 的地址归一：内置源一律用最新地址（小众软件的旧存值是 `http://feeds.appinn.com...`，
/// ATS 会直接拒），自己添加的源若写的是 http 也升到 https（本机 / 局域网地址不动）。
enum ReadingSources {
    /// 已知的内置源按**名字**对应到最新地址；认不出来的源只把 http 换成 https。
    static func reconciled(_ list: [ReadingSource]) -> [ReadingSource] {
        list.map { source in
            var fixed = source
            if let builtin = ReadingBuiltins.all.first(where: { $0.name == source.name }) {
                fixed.feedURL = builtin.feedURL
                fixed.category = builtin.category
            } else if let secure = secureURL(source.feedURL) {
                fixed.feedURL = secure
            }
            return fixed
        }
    }

    /// 地址从 http 换成 https 之后，旧文章还挂在旧 id 上：把 sourceID 一并改到新地址。
    static func remap(
        _ articles: [ReadingArticle],
        from old: [ReadingSource],
        to new: [ReadingSource]
    ) -> [ReadingArticle] {
        var changed: [String: ReadingSource] = [:]
        for source in old {
            guard let current = new.first(where: { $0.name == source.name }),
                  current.feedURL != source.feedURL else { continue }
            changed[source.id] = current
        }
        guard !changed.isEmpty else { return articles }
        return articles.map { article in
            guard let current = changed[article.sourceID] else { return article }
            var moved = article
            moved.sourceID = current.id
            moved.sourceName = current.name
            moved.category = current.category
            return moved
        }
    }

    /// http → https。局域网 / 本机地址不动（那些本来就没有证书）。
    static func secureURL(_ text: String) -> String? {
        guard let url = URL(string: text),
              url.scheme?.lowercased() == "http",
              let host = url.host?.lowercased(),
              !host.hasPrefix("192.168."),
              !host.hasPrefix("10."),
              !host.hasPrefix("172.16."),
              !host.hasPrefix("127."),
              host != "localhost" else { return nil }
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.scheme = "https"
        return components?.url?.absoluteString
    }
}

// MARK: - HTML / 源文里的字

enum FeedText {
    /// 把一段 HTML 拆成段落：块级标签当换行，其余标签直接去掉，实体还原
    static func paragraphs(_ html: String) -> [String] {
        guard !html.isEmpty else { return [] }
        var text = html
        text = replacingPattern("<(script|style)[^>]*>.*?</\\1>", in: text, with: " ", options: [.caseInsensitive, .dotMatchesLineSeparators])
        // 块级标签换行，<br> 也换行
        text = replacingPattern("<\\s*(br|/p|/div|/li|/h[1-6]|/blockquote|/tr)[^>]*>", in: text, with: "\n")
        text = replacingPattern("<[^>]+>", in: text, with: " ")
        text = decodeEntities(text)

        let lines = text
            .components(separatedBy: .newlines)
            .map { line in
                line.replacingOccurrences(of: "[ \t\u{00A0}\u{3000}]+", with: " ", options: .regularExpression)
                    .trimmingCharacters(in: .whitespaces)
            }
            .filter { !$0.isEmpty }

        // 太短的行多半是「阅读原文」「广告」这类残留：拼到上一段后面，别让它单独成段
        var result: [String] = []
        for line in lines {
            if line.count <= 4, let last = result.last, last.count + line.count < 400 {
                result[result.count - 1] = last + line
            } else {
                result.append(line)
            }
        }
        return result
    }

    /// 一行摘要：段落拼起来，限长
    static func oneLine(_ html: String, limit: Int = 120) -> String {
        let joined = paragraphs(html).joined(separator: " ")
        if joined.count <= limit { return joined }
        return String(joined.prefix(limit)) + "…"
    }

    /// HTML 里的图片地址（http/https，去掉 data: 和 1px 追踪图）
    static func images(_ html: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: "<img[^>]+src=[\"']([^\"']+)[\"']", options: [.caseInsensitive]) else {
            return []
        }
        let ns = html as NSString
        return regex.matches(in: html, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            guard match.numberOfRanges > 1 else { return nil }
            let url = ns.substring(with: match.range(at: 1))
            guard url.hasPrefix("http") else { return nil }
            return url
        }
    }

    /// 正文够不够长：不够就去原文抓一次
    static func isThin(_ paragraphs: [String]) -> Bool {
        paragraphs.joined().count < 180
    }

    private static func replacingPattern(
        _ pattern: String,
        in text: String,
        with template: String,
        options: NSRegularExpression.Options = []
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return text }
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
    }

    private static func decodeEntities(_ text: String) -> String {
        var out = text
        let named: [(String, String)] = [
            ("&nbsp;", " "), ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"),
            ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"),
            ("&ldquo;", "「"), ("&rdquo;", "」"), ("&hellip;", "…"),
            ("&mdash;", "—"), ("&ndash;", "–"), ("&middot;", "·")
        ]
        for (key, value) in named { out = out.replacingOccurrences(of: key, with: value) }

        // 数字实体：&#123; / &#x1F600;
        guard let regex = try? NSRegularExpression(pattern: "&#(x?)([0-9a-fA-F]{1,6});") else { return out }
        let ns = out as NSString
        let matches = regex.matches(in: out, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return out }
        var result = ""
        var cursor = 0
        for match in matches {
            result += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            let hex = ns.substring(with: match.range(at: 1))
            let digits = ns.substring(with: match.range(at: 2))
            if let value = UInt32(digits, radix: hex.isEmpty ? 10 : 16), let scalar = UnicodeScalar(value) {
                result.append(Character(scalar))
            } else {
                result += ns.substring(with: match.range)
            }
            cursor = match.range.location + match.range.length
        }
        if cursor < ns.length { result += ns.substring(from: cursor) }
        return result
    }
}

// MARK: - 解析 RSS 2.0 / Atom

final class FeedXML: NSObject, XMLParserDelegate {
    struct Item {
        var title = ""
        var link = ""
        var summary = ""
        var content = ""
        var dateText = ""
        var guid = ""
        var image: String?
    }

    private(set) var channelTitle = ""
    private(set) var items: [Item] = []

    private var current: Item?
    private var buffer = ""

    func parse(_ data: Data) -> (title: String, items: [Item]) {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.shouldProcessNamespaces = false
        parser.parse()
        return (channelTitle, items)
    }

    // MARK: 委托

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName: String?,
        attributes: [String: String] = [:]
    ) {
        buffer = ""
        let name = qualifiedName ?? elementName

        switch name {
        case "item", "entry":
            current = Item()
        case "link":
            // Atom 的链接是一个空标签，地址在属性里
            if let href = attributes["href"], current != nil {
                let rel = attributes["rel"] ?? "alternate"
                if rel == "alternate" || current?.link.isEmpty == true {
                    if current?.link.isEmpty ?? false { current?.link = href }
                }
            }
        case "enclosure", "media:content", "media:thumbnail":
            if current != nil, current?.image == nil {
                if let url = attributes["url"] ?? attributes["href"], url.hasPrefix("http") {
                    current?.image = url
                }
            }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        buffer += string
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        if let text = String(data: CDATABlock, encoding: .utf8) { buffer += text }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName: String?
    ) {
        let name = qualifiedName ?? elementName
        let text = buffer.trimmingCharacters(in: .whitespacesAndNewlines)

        if current == nil {
            if name == "title", channelTitle.isEmpty {
                channelTitle = FeedText.oneLine(text, limit: 30)
            }
            buffer = ""
            return
        }

        switch name {
        case "item", "entry":
            if let item = current { items.append(item) }
            current = nil
        case "title":
            if current?.title.isEmpty ?? false { current?.title = FeedText.oneLine(text, limit: 160) }
        case "link":
            if current?.link.isEmpty ?? false, text.hasPrefix("http") { current?.link = text }
        case "description", "summary":
            if current?.summary.isEmpty ?? false { current?.summary = text }
        case "content", "content:encoded", "encoded":
            if current?.content.isEmpty ?? false { current?.content = text }
        case "pubDate", "published", "updated", "dc:date", "date":
            if current?.dateText.isEmpty ?? false { current?.dateText = text }
        case "guid", "id":
            if current?.guid.isEmpty ?? false { current?.guid = text }
        default:
            break
        }
        buffer = ""
    }
}

// MARK: - 日期

enum FeedDate {
    private static let formats = [
        "EEE, dd MMM yyyy HH:mm:ss Z",
        "EEE, d MMM yyyy HH:mm:ss Z",
        "EEE, dd MMM yyyy HH:mm Z",
        "dd MMM yyyy HH:mm:ss Z",
        "yyyy-MM-dd'T'HH:mm:ssZZZZZ",
        "yyyy-MM-dd'T'HH:mm:ss.SSSZZZZZ",
        "yyyy-MM-dd'T'HH:mm:ssZ",
        "yyyy-MM-dd HH:mm:ss",
        "yyyy-MM-dd HH:mm"
    ]

    static func parse(_ text: String) -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        for format in formats {
            formatter.dateFormat = format
            if let date = formatter.date(from: trimmed) { return date }
        }

        // ISO8601（带毫秒的那一档 DateFormatter 认不全，单独再试一次）
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: trimmed) { return date }
        iso.formatOptions = [.withInternetDateTime]
        return iso.date(from: trimmed)
    }
}

// MARK: - 拉一个源

/// 拉源 / AI 摘要失败的原因：一条给人看的中文，源名写在前头。
/// 写成可以用字符串字面量初始化，是为了 `.failure("IT之家：连不上")` 这种地方不用包一层。
struct ReadingFailure: Error, LocalizedError, ExpressibleByStringLiteral {
    var message: String
    var errorDescription: String? { message }

    init(_ message: String) { self.message = message }
    init(stringLiteral value: String) { self.message = value }
}

extension Result where Failure == ReadingFailure {
    /// 一行写法：`.fail("源名：连不上")`
    static func fail(_ message: String) -> Self { .failure(ReadingFailure(message)) }
}

enum FeedFetcher {
    static let timeout: TimeInterval = 15

    static func fetch(_ source: ReadingSource) async -> Result<[ReadingArticle], ReadingFailure> {
        guard let rawURL = URL(string: source.feedURL),
              let scheme = rawURL.scheme?.lowercased(),
              scheme == "https" || scheme == "http" || rawURL.host != nil else {
            return .fail("\(source.name)：地址不像一个网址（要 https:// 开头）")
        }
        // 小众软件这类旧存值是 http：直接升到 https，不靠用户手动重加源
        let url = ReadingSources.secureURL(rawURL.absoluteString).flatMap(URL.init(string:)) ?? rawURL

        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = "GET"
        request.setValue("application/rss+xml, application/atom+xml, application/xml, text/xml, */*", forHTTPHeaderField: "Accept")
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) XiaoZhangFang/1.0", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError {
            return .fail("\(source.name)：\(message(for: error))")
        } catch {
            return .fail("\(source.name)：\(error.localizedDescription)")
        }

        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            return .fail("\(source.name)：服务器回了 HTTP \(http.statusCode)")
        }
        guard !data.isEmpty else {
            return .fail("\(source.name)：返回了空内容")
        }

        let parser = FeedXML()
        let parsed = parser.parse(data)
        guard !parsed.items.isEmpty else {
            return .fail("\(source.name)：这份 XML 里没有条目（可能不是 RSS / Atom）")
        }

        let now = Date()
        let articles = parsed.items.compactMap { item -> ReadingArticle? in
            let title = item.title.isEmpty ? FeedText.oneLine(item.summary, limit: 40) : item.title
            guard !title.isEmpty else { return nil }

            let html = item.content.isEmpty ? item.summary : item.content
            var paragraphs = FeedText.paragraphs(html)
            // 源里只给了标题、连摘要都没有：正文留空，打开时再去原文抓
            if paragraphs.isEmpty, !item.summary.isEmpty {
                paragraphs = FeedText.paragraphs(item.summary)
            }

            let id = StableID.article(link: item.link, fallback: item.guid + "|" + source.feedURL + "|" + title)
            return ReadingArticle(
                id: id,
                sourceID: source.id,
                sourceName: source.name,
                category: source.category,
                title: title,
                summary: FeedText.oneLine(html, limit: 120),
                link: item.link.isEmpty ? source.feedURL : item.link,
                publishedAt: FeedDate.parse(item.dateText) ?? now,
                imageURL: item.image ?? FeedText.images(html).first,
                paragraphs: paragraphs,
                fetchedBody: false,
                readAt: nil,
                favoriteAt: nil,
                fetchedAt: now
            )
        }

        guard !articles.isEmpty else {
            return .fail("\(source.name)：条目都读不出来（标题是空的）")
        }
        return .success(articles)
    }

    static func message(for error: URLError) -> String {
        switch error.code {
        case .notConnectedToInternet: return "这台设备现在没网"
        case .timedOut: return "连接超时，源可能太忙"
        case .cannotFindHost: return "找不到这个域名"
        case .cannotConnectToHost: return "连不上服务器"
        case .secureConnectionFailed, .serverCertificateUntrusted: return "https 握手没过"
        case .appTransportSecurityRequiresSecureConnection: return "只能连 https 地址"
        case .networkConnectionLost: return "连接中途断了"
        default: return error.localizedDescription
        }
    }
}

enum StableID {
    /// 用链接算一个稳定的 id（FNV-1a 64）：重启后同一篇文章还是同一个 id，已读/收藏不会丢
    static func article(link: String, fallback: String) -> String {
        let seed = link.isEmpty ? fallback : link
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in seed.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(hash, radix: 16)
    }
}

// MARK: - 存盘

enum ReadingStorage {
    /// 读坏了的文件名：原文件还在磁盘上，**禁止再往里写**，
    /// 免得拿空列表/内置源把还能抢救的原数据覆盖掉（P0 数据安全）。
    private static var brokenFiles: Set<String> = []

    private static var folder: URL? {
        FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first
    }

    private static func url(_ name: String) -> URL? {
        guard let folder else { return nil }
        if !FileManager.default.fileExists(atPath: folder.path) {
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            } catch {
                SaveHelper.report(what: "阅读数据目录", error: error)
                return nil
            }
        }
        return folder.appendingPathComponent(name)
    }

    /// 读一份 JSON：文件不存在 = 首次使用，返回 nil 不报错；
    /// 文件在但读不出/解析不了 = 损坏，弹提示、标记 broken（后续保存被拦），返回 nil。
    private static func load<T: Decodable>(_ name: String, _ what: String) -> T? {
        guard let url = url(name) else { return nil }
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            brokenFiles.insert(name)
            AlertPresenter.present(
                title: "阅读数据读不出来",
                message: "\(what)文件损坏或读取失败：\(error.localizedDescription)\n原文件没有被覆盖，先用默认内容显示；为保护原数据，\(what)的保存已暂停。"
            )
            return nil
        }
    }

    private static func save<T: Encodable>(_ list: T, _ name: String, _ what: String) {
        guard !brokenFiles.contains(name) else {
            AlertPresenter.present(
                title: "没能保存",
                message: "\(what)原文件已损坏，为保护原数据没有覆盖写入。刚才的改动只在本次打开期间有效。"
            )
            return
        }
        guard let url = url(name) else {
            SaveHelper.report(what: what, error: CocoaError(.fileNoSuchFile))
            return
        }
        do {
            let data = try JSONEncoder().encode(list)
            try data.write(to: url, options: .atomic)
        } catch {
            SaveHelper.report(what: what, error: error)
        }
    }

    static func loadSources() -> [ReadingSource] {
        // 老存值里的 http 地址（小众软件）在这里就纠正掉，界面和拉源都用新地址
        ReadingSources.reconciled(loadSourcesRaw())
    }

    /// 磁盘上的原值（不校正地址）：迁移要把旧 id 对到新 id，得先看原值。
    static func loadSourcesRaw() -> [ReadingSource] {
        load("reading-sources.json", "阅读源") ?? ReadingBuiltins.all
    }

    static func saveSources(_ list: [ReadingSource]) {
        save(list, "reading-sources.json", "阅读源")
    }

    static func loadArticles() -> [ReadingArticle] {
        load("reading-articles.json", "阅读文章") ?? []
    }

    static func saveArticles(_ list: [ReadingArticle]) {
        save(list, "reading-articles.json", "阅读文章")
    }
}

// MARK: - 阅读外观

/// 三档预设：清晰宋体 18 / 报刊宋体 19 / 书页文楷 20（没有文楷就退回系统衬线）
enum ReadingPreset: String, CaseIterable, Identifiable {
    case clear
    case paper
    case book

    var id: String { rawValue }

    var title: String {
        switch self {
        case .clear: "清晰宋体"
        case .paper: "报刊宋体"
        case .book: "书页文楷"
        }
    }

    var baseSize: Double {
        switch self {
        case .clear: 18
        case .paper: 19
        case .book: 20
        }
    }

    var note: String {
        switch self {
        case .clear: "字小一点、行最松，刷得快"
        case .paper: "正文 19，像看报纸"
        case .book: "楷体，像看书"
        }
    }

    /// 文楷要用楷体家族；没有这个字体就退回系统衬线（宋体）
    var usesKai: Bool { self == .book }
}

enum ReadingType {
    /// 楷体的候选名：iOS 上常见的是 Kaiti SC / STKaiti
    private static let kaiNames = ["Kaiti SC", "STKaiti", "KaiTi", "Kaiti-SC-Regular"]

    static var kaiAvailable: Bool { kaiName != nil }

    private static var kaiName: String? {
        for name in kaiNames where UIFont(name: name, size: 16) != nil { return name }
        return nil
    }

    /// 正文 / 标题字体：楷体优先（书页档），否则系统衬线
    static func font(size: Double, weight: Font.Weight = .regular, kai: Bool) -> Font {
        if kai, let name = kaiName {
            return .custom(name, size: size, relativeTo: .body)
        }
        return .system(size: UIFontMetrics(forTextStyle: .body).scaledValue(for: size), weight: weight, design: .serif)
    }

    /// 行距 = 字号 × 1.6（规范里的 1.6 倍行高：行间距是额外的 0.6 倍）
    static func lineSpacing(_ size: Double) -> CGFloat { CGFloat(size * 0.6) }
}

/// 阅读外观的最终样子：预设 + 字号滑杆（16…22）
struct ReadingAppearance: Equatable {
    var preset: ReadingPreset
    var size: Double

    static let minSize: Double = 16
    static let maxSize: Double = 22

    var bodySize: Double { size }
    var titleSize: Double { size + 8 }
    var usesKai: Bool { preset.usesKai }

    var headingFont: Font { ReadingType.font(size: titleSize, weight: .bold, kai: usesKai) }
    var bodyFont: Font { ReadingType.font(size: bodySize, kai: usesKai) }
    var lineSpacing: CGFloat { ReadingType.lineSpacing(bodySize) }

    static func load(_ defaults: UserDefaults = .standard) -> ReadingAppearance {
        let preset = ReadingPreset(rawValue: defaults.string(forKey: Keys.preset) ?? "")
            ?? (ReadingType.kaiAvailable ? .book : .paper)
        let stored = defaults.double(forKey: Keys.size)
        let size = stored > 0 ? min(max(stored, minSize), maxSize) : preset.baseSize
        return ReadingAppearance(preset: preset, size: size)
    }

    enum Keys {
        static let preset = "reading.preset"
        static let size = "reading.size"
    }
}

// MARK: - 阅读的账（源 + 文章）

@MainActor
@Observable
final class ReadingStore {
    static let shared = ReadingStore()

    private(set) var sources: [ReadingSource]
    private(set) var articles: [ReadingArticle]
    /// 每个源最后一次拉失败的原因（成功就清掉）：频道页逐条显示，不静默
    private(set) var failures: [String: String] = [:]
    private(set) var refreshing = false
    private(set) var lastRefresh: Date?

    /// 拉太勤没意义，也没礼貌：10 分钟内不重复拉
    static let staleInterval: TimeInterval = 10 * 60
    /// 缓存上限（收藏的不计入淘汰）
    private static let keepCount = 320

    private init() {
        let raw = ReadingStorage.loadSourcesRaw()
        let fixed = ReadingSources.reconciled(raw)
        let loaded = ReadingStorage.loadArticles()
        // 源地址校正（http → https）之后，旧文章挂的 sourceID 一并跟过去，
        // 再按标题去重：同一篇被多个源转来转去时，列表里只留一条。
        let remapped = ReadingSources.remap(loaded, from: raw, to: fixed)
        let deduped = ReadingStore.dedupedByTitle(remapped)

        sources = fixed
        articles = deduped

        if fixed != raw { ReadingStorage.saveSources(fixed) }
        if deduped != remapped { ReadingStorage.saveArticles(deduped) }
    }

    // MARK: 拉

    func refreshIfNeeded() async {
        guard !refreshing else { return }
        if let lastRefresh, Date.now.timeIntervalSince(lastRefresh) < Self.staleInterval { return }
        await refresh()
    }

    func refresh() async {
        guard !refreshing else { return }
        refreshing = true
        let list = sources
        var fresh: [ReadingArticle] = []
        var errors: [String: String] = [:]

        await withTaskGroup(of: (String, Result<[ReadingArticle], ReadingFailure>).self) { group in
            for source in list {
                group.addTask {
                    let result = await FeedFetcher.fetch(source)
                    return (source.id, result)
                }
            }
            for await (sourceID, result) in group {
                switch result {
                case .success(let items):
                    fresh.append(contentsOf: items)
                    errors[sourceID] = nil
                case .failure(let message):
                    errors[sourceID] = message.message
                }
            }
        }

        // 已经删掉的源的失败信息不留在界面上
        let alive = Set(sources.map(\.id))
        failures = errors.filter { alive.contains($0.key) }

        merge(fresh)
        lastRefresh = .now
        refreshing = false
    }

    /// 合并：同一篇（同 id）保留原来的已读 / 收藏标记，正文谁长用谁的
    private func merge(_ fresh: [ReadingArticle]) {
        var byID: [String: ReadingArticle] = [:]
        for article in articles { byID[article.id] = article }

        for var article in fresh {
            guard let old = byID[article.id] else {
                byID[article.id] = article
                continue
            }
            article.readAt = old.readAt
            article.favoriteAt = old.favoriteAt
            if old.fetchedBody || old.paragraphs.joined().count > article.paragraphs.joined().count {
                article.paragraphs = old.paragraphs
                article.fetchedBody = old.fetchedBody
            }
            if let image = old.imageURL, article.imageURL == nil { article.imageURL = image }
            byID[article.id] = article
        }

        var list = Array(byID.values).sorted { $0.publishedAt > $1.publishedAt }
        // 同一标题只留一条：不同源转同一篇、或者源自己重复推同一标题时，不占两行
        list = Self.dedupedByTitle(list)
        let favorites = list.filter(\.isFavorite)
        let rest = Array(list.filter { !$0.isFavorite }.prefix(Self.keepCount))
        list = (favorites + rest).sorted { $0.publishedAt > $1.publishedAt }

        articles = list
        ReadingStorage.saveArticles(list)
    }

    // MARK: 标题去重

    /// 标题的比对键：去掉空白、零宽字符，再把收尾的标点吃掉。
    /// 不同源给的同一篇，标题往往只差一个空格或末尾的「…」。
    static func titleKey(_ title: String) -> String {
        let squeezed = title
            .replacingOccurrences(of: "[\\s\u{200B}\u{FEFF}\u{00A0}]", with: "", options: .regularExpression)
            .lowercased()
        return squeezed.trimmingCharacters(in: CharacterSet(charactersIn: "。！？!?…·，,：:；;「」『』【】\"'"))
    }

    /// 按标题去重（传进来的列表已按时间新→旧排序）：留下最新的那条，
    /// 把后面重复项里的已读 / 收藏 / 更长的正文补过来。
    static func dedupedByTitle(_ list: [ReadingArticle]) -> [ReadingArticle] {
        var seen: [String: Int] = [:]
        var out: [ReadingArticle] = []
        for article in list {
            let key = titleKey(article.title)
            guard !key.isEmpty else {
                out.append(article)
                continue
            }
            guard let index = seen[key] else {
                seen[key] = out.count
                out.append(article)
                continue
            }
            var kept = out[index]
            if kept.readAt == nil { kept.readAt = article.readAt }
            if kept.favoriteAt == nil { kept.favoriteAt = article.favoriteAt }
            if kept.fetchedBody == false { kept.fetchedBody = article.fetchedBody }
            if article.paragraphs.joined().count > kept.paragraphs.joined().count {
                kept.paragraphs = article.paragraphs
            }
            if kept.imageURL == nil { kept.imageURL = article.imageURL }
            out[index] = kept
        }
        return out
    }

    // MARK: 源

    func unreadCount(for sourceID: String?) -> Int {
        articles.filter { !$0.isRead && (sourceID == nil || $0.sourceID == sourceID) }.count
    }

    @discardableResult
    func addSource(name: String, feedURL: String, category: ReadingCategory) async -> String? {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var trimmedURL = feedURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return "先给这个源起个名字。" }
        guard !trimmedURL.isEmpty else { return "还要填源地址（https:// 开头的 RSS / Atom）。" }
        if !trimmedURL.lowercased().hasPrefix("http") { trimmedURL = "https://" + trimmedURL }
        guard let url = URL(string: trimmedURL), url.host != nil else {
            return "这个地址不像网址：要 https:// 开头，例如 https://sspai.com/feed"
        }
        if sources.contains(where: { $0.feedURL == trimmedURL }) {
            return "这个地址已经订阅过了。"
        }

        let candidate = ReadingSource(
            name: trimmedName,
            feedURL: trimmedURL,
            category: category,
            builtin: false,
            addedAt: .now
        )

        // 先把源拉一遍：拉不到就不加，界面说明原因（不静默）
        switch await FeedFetcher.fetch(candidate) {
        case .failure(let message):
            return message.message
        case .success(let items):
            sources.append(candidate)
            ReadingStorage.saveSources(sources)
            var normalized = items
            for index in normalized.indices {
                normalized[index].sourceID = candidate.id
                normalized[index].sourceName = candidate.name
                normalized[index].category = candidate.category
            }
            merge(normalized)
            failures[candidate.id] = nil
            return nil
        }
    }

    func removeSource(_ source: ReadingSource) {
        sources.removeAll { $0.id == source.id }
        ReadingStorage.saveSources(sources)
        // 文章一起清掉；收藏的留着（收藏是一份自己的离线剪报）
        articles.removeAll { $0.sourceID == source.id && !$0.isFavorite }
        ReadingStorage.saveArticles(articles)
        failures[source.id] = nil
    }

    func source(_ id: String) -> ReadingSource? {
        sources.first { $0.id == id }
    }

    // MARK: 单篇

    func article(_ id: String) -> ReadingArticle? {
        articles.first { $0.id == id }
    }

    var favorites: [ReadingArticle] {
        articles
            .filter(\.isFavorite)
            .sorted { ($0.favoriteAt ?? .distantPast) > ($1.favoriteAt ?? .distantPast) }
    }

    func markRead(_ id: String) {
        guard let index = articles.firstIndex(where: { $0.id == id }), articles[index].readAt == nil else { return }
        articles[index].readAt = .now
        ReadingStorage.saveArticles(articles)
    }

    func toggleFavorite(_ id: String) {
        guard let index = articles.firstIndex(where: { $0.id == id }) else { return }
        if articles[index].favoriteAt == nil {
            articles[index].favoriteAt = .now
        } else {
            articles[index].favoriteAt = nil
        }
        ReadingStorage.saveArticles(articles)
    }

    func setFavorite(_ id: String, on: Bool) {
        guard let index = articles.firstIndex(where: { $0.id == id }) else { return }
        articles[index].favoriteAt = on ? .now : nil
        ReadingStorage.saveArticles(articles)
    }

    /// 正文太短时去原文抓一次（只抓一次）
    func fetchBodyIfNeeded(_ id: String) async {
        guard let index = articles.firstIndex(where: { $0.id == id }) else { return }
        guard !articles[index].fetchedBody, FeedText.isThin(articles[index].paragraphs) else { return }
        guard let url = URL(string: articles[index].link) else { return }

        articles[index].fetchedBody = true
        let paragraphs = await ArticleReader.fetchParagraphs(url)
        if let index = articles.firstIndex(where: { $0.id == id }),
           !paragraphs.isEmpty,
           paragraphs.joined().count > articles[index].paragraphs.joined().count {
            articles[index].paragraphs = paragraphs
        }
        ReadingStorage.saveArticles(articles)
    }
}

// MARK: - 去原文抓正文

enum ArticleReader {
    static let timeout: TimeInterval = 12

    static func fetchParagraphs(_ url: URL) async -> [String] {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) XiaoZhangFang/1.0", forHTTPHeaderField: "User-Agent")

        guard let (data, _) = try? await URLSession.shared.data(for: request) else { return [] }
        guard let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            return []
        }

        // 只留 <p> 里的东西：导航、侧栏、推荐位全在 <div>/<span> 里，一网打尽会把噪音当正文
        guard let regex = try? NSRegularExpression(
            pattern: "<p[^>]*>(.*?)</p>",
            options: [.caseInsensitive, .dotMatchesLineSeparators]
        ) else { return [] }

        let ns = html as NSString
        var lines: [String] = []
        for match in regex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let inner = ns.substring(with: match.range(at: 1))
            let text = FeedText.paragraphs(inner).joined(separator: " ")
            guard text.count >= 24 else { continue }
            if !lines.contains(text) { lines.append(text) }
        }
        // 段落太少多半是没抓到正文（或者页面是 JS 渲染的）：不如留着源里的摘要
        guard lines.count >= 3 else { return [] }
        return lines
    }
}

// MARK: - AI 一句话摘要

enum ReadingDigest {
    struct Failure: Error, LocalizedError {
        var message: String
        var errorDescription: String? { message }
    }

    static let timeout: TimeInterval = 40
    /// 最多发这么长的正文：省 token，也避免超长请求被拒
    static let maxBody = 4000

    static func summarize(article: ReadingArticle, config: AISettingsSnapshot) async -> Result<String, ReadingFailure> {
        if let missing = config.missing { return .fail(missing) }
        guard let key = config.key, !key.isEmpty else { return .failure("没填 API Key") }
        guard let url = AIConnection.endpoint(base: config.base, path: "chat/completions") else {
            return .failure("接口地址不像一个网址，去设置页核一下。")
        }

        let body = String(article.bodyText.prefix(maxBody))
        guard !body.isEmpty else { return .failure("这篇没有正文可摘要，先点「原文」看看。") }

        let system = """
        你是「\(Soda.name)」的伙计。把用户给的这篇文章压成一句话，最多 60 个字。
        只说文章自己的事实和结论，不要加评价、不要加「这篇文章」这类套话，不要 Markdown。
        读不出来就直说「这篇看不出一句话结论」。
        """
        let source = "标题：" + article.title + "\n正文：\n" + body
        guard let user = await PrivateTransport.prepare(source, to: url, purpose: "文章摘要", credential: key)
        else { return .fail(SodaCopy.localOnly) }

        let payload: [String: Any] = [
            "model": config.model,
            "temperature": 0.2,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user]
            ]
        ]

        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        do {
            let (data, response) = try await PrivateTransport.session.data(for: request)
            // 花了一次 token：顺手让余额那行数字跟着变
            AIUsage.note()
            guard let http = response as? HTTPURLResponse else { return .failure("对方返回的不是 HTTP 响应") }
            guard (200..<300).contains(http.statusCode) else {
                return .fail(statusText(http.statusCode))
            }
            guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let choices = root["choices"] as? [[String: Any]],
                  let message = choices.first?["message"] as? [String: Any],
                  let text = message["content"] as? String,
                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return .failure("AI 回了空内容")
            }
            let cleaned = text
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "**", with: "")
            return .success(cleaned)
        } catch let error as URLError {
            return .fail(FeedFetcher.message(for: error))
        } catch {
            return .fail(error.localizedDescription)
        }
    }

    private static func statusText(_ status: Int) -> String {
        switch status {
        case 401, 403: return "HTTP \(status)：Key 没被认，去设置页核一下"
        case 402: return "HTTP 402：这个 Key 余额不够了"
        case 404: return "HTTP 404：地址上没这个接口，多半漏了 /v1"
        case 429: return "HTTP 429：被限流了，等一会儿再点"
        case 500..<600: return "HTTP \(status)：对方服务端出问题"
        default: return "HTTP \(status)：请求被拒"
        }
    }
}
