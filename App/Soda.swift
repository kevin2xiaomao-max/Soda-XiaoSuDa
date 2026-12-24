import Foundation

/// 品牌与版本：显示名一律从这里取，开发候选版 3.7.4。
///
/// 只改「显示名」——数据存储键、钥匙串服务名、备份 JSON 的字段与版本号一个都不动，
/// 老用户升级后账本、Key、备份文件照旧能用。
enum Soda {
    /// 全名：英文在前，中文在后
    static let name = "Soda 小苏打"
    /// 开屏字标：大字英文 + 下面一行中文
    static let mark = "Soda"
    static let markZh = "小苏打"
    /// 开屏副标题
    static let tagline = "经营 · 助手 · RSS 新闻"

    static let version = "3.7.4"
    /// 关于页那一行：Soda 小苏打 1.0.0
    static let versionLine = "\(name) \(version)"

    /// 导出文件名前缀（只是文件名，备份内容与版本号不变）
    static let filePrefix = "Soda"
}
