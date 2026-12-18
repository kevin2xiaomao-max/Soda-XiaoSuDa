import Foundation

// MARK: - 一条搜索结果

/// 搜索回来的一条：标题、网址、摘要。回答只拿这三样做依据，网址也原样摆出来给人点。
struct WebHit: Identifiable, Equatable {
    let id: UUID
    var title: String
    var link: String
    var snippet: String

    init(title: String, link: String, snippet: String) {
        self.id = UUID()
        self.title = title
        self.link = link
        self.snippet = snippet
    }

    /// 界面上显示的来源（去掉 www.）
    var host: String {
        guard let host = URL(string: link)?.host else { return "" }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    var url: URL? { URL(string: link) }
}

// MARK: - 失败

enum SearchError: LocalizedError {
    case emptyQuery
    case offline
    case blocked
    case http(Int)
    case noResults
    case unreadable

    var errorDescription: String? {
        switch self {
        case .emptyQuery:
            return "没有能搜的内容：这句里去掉电话和地址之后就没剩下什么了。"
        case .offline:
            return "这台设备现在没网，搜索没做。"
        case .blocked:
            return "搜索被挡住了（对方要人机验证），这次没拿到结果。"
        case .http(let code):
            return "搜索服务回了 \(code)，过一会儿再试。"
        case .noResults:
            return "搜了一下，没找到相关结果。换个说法：带上具体名字、城市或日期。"
        case .unreadable:
            return "搜索页读不懂（页面可能改版了），这次没结果。"
        }
    }
}

// MARK: - 搜之前先脱敏

/// 搜索词只带「要查的那件事」：客户电话、门牌、长单号一律先抹掉。
/// 账本内容本来就不在搜索词里——这里防的是老板顺嘴把电话地址打进问题里。
enum SearchPrivacy {
    static let maxChars = 80

    static func scrub(_ raw: String) -> String {
        var text = raw

        // 「电话 139…」「地址 xx 路 12 号」：连标签一起抹掉
        text = replace("(电话|手机号|手机|地址|住址|门牌)\\s*[:：]?\\s*[^，。；,;\\s]*", in: text)
        // 手机号、座机
        text = replace("1[3-9]\\d{9}", in: text)
        text = replace("0\\d{2,3}-?\\d{7,8}", in: text)
        // 长的数字串（单号、门牌、身份证）
        text = replace("\\d{7,}", in: text)

        var clean = text
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while let first = clean.first, "，,。；;、 ".contains(first) {
            clean.removeFirst()
        }
        if clean.count > maxChars { clean = String(clean.prefix(maxChars)) }
        return clean.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func replace(_ pattern: String, in text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: " ")
    }
}

// MARK: - 免 Key 搜索

/// 不填 Key 也能用：直接读必应的公开结果页，把标题 / 网址 / 摘录取出来。
/// 只取这几样，页面上的脚本一律不执行；取不到就抛错，界面上明说，绝不用模型记忆顶上。
enum WebSearch {
    static let timeout: TimeInterval = 20
    static let maxHits = 5

    /// 先 cn.bing.com（境内直连），不行再 www.bing.com（会自己按地区跳）
    private static let hosts = ["cn.bing.com", "www.bing.com"]

    private static let userAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    static func search(_ raw: String) async throws -> [WebHit] {
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { throw SearchError.emptyQuery }

        var lastError: Error = SearchError.unreadable
        for host in hosts {
            do {
                return try await once(query, host: host)
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as SearchError {
                lastError = error
                if case .noResults = error { break }   // 搜到了但没结果：换域名也没用
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    /// 新闻：搜当日热点，不用额外接口
    static func news(_ extra: String = "") async throws -> [WebHit] {
        let tail = extra.trimmingCharacters(in: .whitespacesAndNewlines)
        let day = Date.now.formatted(.dateTime.month().day().locale(AppLocale.zh))
        let query = ("今日新闻热点 " + day + " " + tail).trimmingCharacters(in: .whitespacesAndNewlines)
        return try await search(query)
    }

    // MARK: 一次请求

    private static func once(_ query: String, host: String) async throws -> [WebHit] {
        guard let server = URL(string: "https://" + host),
              let safe = await PrivateTransport.prepare(query, to: server, purpose: "联网搜索", search: true) else { throw CancellationError() }
        guard let url = endpoint(host: host, query: safe) else { throw SearchError.unreadable }

        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = "GET"
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "Accept-Language")
        request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await PrivateTransport.session.data(for: request)
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            if error.code == .notConnectedToInternet || error.code == .networkConnectionLost {
                throw SearchError.offline
            }
            throw SearchError.unreadable
        }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw SearchError.http(http.statusCode)
        }

        let html = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
        if html.contains("captcha") || html.contains("人机验证") { throw SearchError.blocked }

        let hits = parse(html)
        guard !hits.isEmpty else { throw SearchError.noResults }
        return Array(hits.prefix(maxHits))
    }

    private static func endpoint(host: String, query: String) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = "/search"
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "setlang", value: "zh-Hans"),
            URLQueryItem(name: "ensearch", value: "0"),
            URLQueryItem(name: "form", value: "QBLH")
        ]
        return components.url
    }

    // MARK: 读页面

    private static func parse(_ html: String) -> [WebHit] {
        var hits: [WebHit] = []

        // 每条结果都是一个 class="b_algo" 的块：切块比整页递归匹配稳
        let chunks = html.components(separatedBy: "class=\"b_algo\"")
        for chunk in chunks.dropFirst() {
            let block = String(chunk.prefix(6000))

            guard let rawLink = firstCapture("<a[^>]*href=\"([^\"]+)\"", in: block) else { continue }
            let link = unwrap(rawLink)
            guard link.hasPrefix("http"),
                  !link.contains("bing.com/ck"),
                  URL(string: link)?.host != nil else { continue }

            let titleHTML = firstCapture("<h2[^>]*>[\\s\\S]*?<a[^>]*>([\\s\\S]*?)</a>", in: block) ?? ""
            let title = tidy(titleHTML)
            guard !title.isEmpty else { continue }

            let snippet = tidy(firstCapture("<p[^>]*>([\\s\\S]*?)</p>", in: block) ?? "")
            hits.append(WebHit(title: title, link: link, snippet: snippet))
        }

        // 同一个网址只留第一条
        var seen = Set<String>()
        return hits.filter { seen.insert($0.link).inserted }
    }

    /// 必应有时把结果包一层 ck/a 跳转，里面 u=a1<base64url> 才是真网址
    private static func unwrap(_ link: String) -> String {
        guard link.contains("bing.com/ck"), let marker = link.range(of: "u=a1") else { return link }
        let token = link[marker.upperBound...].prefix { $0 != "&" }
        var base64 = String(token)
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while base64.count % 4 != 0 { base64 += "=" }
        guard let data = Data(base64Encoded: base64),
              let text = String(data: data, encoding: .utf8),
              text.hasPrefix("http") else { return link }
        return text
    }

    private static func firstCapture(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else {
            return nil
        }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1,
              match.range(at: 1).location != NSNotFound else { return nil }
        return ns.substring(with: match.range(at: 1))
    }

    private static func tidy(_ html: String) -> String {
        guard !html.isEmpty else { return "" }
        var text = html
        text = text.replacingOccurrences(of: "<[^>]+>", with: " ", options: [.regularExpression])
        text = decode(text)
        text = text.replacingOccurrences(of: "\\s+", with: " ", options: [.regularExpression])
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func decode(_ text: String) -> String {
        var out = text
        let named = [
            "&nbsp;": " ", "&ensp;": " ", "&emsp;": " ", "&thinsp;": " ",
            "&amp;": "&", "&quot;": "\"", "&#39;": "'", "&apos;": "'",
            "&lt;": "<", "&gt;": ">", "&middot;": "·", "&hellip;": "…",
            "&mdash;": "—", "&ndash;": "–", "&ldquo;": "“", "&rdquo;": "”",
            "&lsquo;": "‘", "&rsquo;": "’"
        ]
        for (key, value) in named {
            out = out.replacingOccurrences(of: key, with: value)
        }

        guard let regex = try? NSRegularExpression(pattern: "&#(\\d{2,5});") else { return out }
        let ns = out as NSString
        let matches = regex.matches(in: out, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return out }

        var result = ""
        var cursor = 0
        for match in matches {
            result += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            let code = Int(ns.substring(with: match.range(at: 1))) ?? 0
            if let scalar = UnicodeScalar(code) { result.append(Character(scalar)) }
            cursor = match.range.location + match.range.length
        }
        if cursor < ns.length { result += ns.substring(from: cursor) }
        return result
    }
}
