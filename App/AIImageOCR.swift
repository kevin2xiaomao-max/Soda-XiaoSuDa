import Foundation
import UIKit
@preconcurrency import Vision

/// 本地识字：用 Vision 在这台手机上把图片里的字认出来，图不出手机。
/// 只把认出来的那段文字交给后面的解析（规则或 AI），图片本身不上传。
enum ImageText {
    struct Result {
        /// 按阅读顺序排好的行
        var lines: [String]
        /// 拼成一段，喂给解析
        var joined: String
        /// 识别用时（毫秒），只用于给用户一句「大概多久」
        var milliseconds: Int

        var isEmpty: Bool { lines.isEmpty }
    }

    enum Failure: LocalizedError {
        case noImage
        case noText
        case vision(String)

        var errorDescription: String? {
            switch self {
            case .noImage: "这张图读不出来，换一张试试。"
            case .noText: "图里没认出文字：太糊、太暗，或者只有画面没有字。"
            case .vision(let message): "识字出错：\(message)"
            }
        }
    }

    /// 能不能认中文：随系统一起给，不用单独申请权限
    static func recognize(image: UIImage) async throws -> Result {
        guard let cgImage = image.cgImage else { throw Failure.noImage }
        return try await recognize(cgImage: cgImage)
    }

    /// OCR 前降采样上限（长边像素）：48MP 原图全解码峰值过高（P1-04）；
    /// 2500px 对小票字号仍足够，识别率真机复核（NOT RUN）。
    static let maxLongEdge = 2500

    /// 长边超过上限就等比缩到上限；缩失败退回原图（不让降采样把识别弄挂）
    static func downsampled(_ image: CGImage, maxLongEdge: Int = maxLongEdge) -> CGImage {
        let width = image.width
        let height = image.height
        let longEdge = max(width, height)
        guard longEdge > maxLongEdge, width > 0, height > 0 else { return image }
        let scale = Double(maxLongEdge) / Double(longEdge)
        let targetWidth = max(1, Int((Double(width) * scale).rounded()))
        let targetHeight = max(1, Int((Double(height) * scale).rounded()))
        guard let context = CGContext(
            data: nil,
            width: targetWidth,
            height: targetHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return image }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
        return context.makeImage() ?? image
    }

    static func recognize(cgImage: CGImage) async throws -> Result {
        let started = Date()
        let cgImage = downsampled(cgImage)

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        // 单据、手写备注多是简体中文，顺带认英文和数字
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        request.usesLanguageCorrection = true
        // 小票字号小：多给一点耐心
        request.minimumTextHeight = 0.008

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up)
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try handler.perform([request])
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: Failure.vision(error.localizedDescription))
                }
            }
        }

        // 同一行常被切成几块：按纵向位置归行，再按横向顺序拼回去
        let observations = request.results ?? []
        let lines = groupLines(observations)
        guard !lines.isEmpty else { throw Failure.noText }

        let elapsed = Int(Date().timeIntervalSince(started) * 1000)
        return Result(lines: lines, joined: lines.joined(separator: "\n"), milliseconds: elapsed)
    }

    /// 把识别块按基线归行：y 相差不到「一个字高的一半」就算同一行
    private static func groupLines(_ observations: [VNRecognizedTextObservation]) -> [String] {
        struct Piece {
            let text: String
            let midY: CGFloat
            let minX: CGFloat
            let height: CGFloat
        }

        let pieces: [Piece] = observations.compactMap { observation in
            guard let top = observation.topCandidates(1).first else { return nil }
            let box = observation.boundingBox
            return Piece(text: top.string, midY: box.midY, minX: box.minX, height: box.height)
        }
        guard !pieces.isEmpty else { return [] }

        // 从上往下：Vision 的 y 轴原点在左下
        let sorted = pieces.sorted { $0.midY > $1.midY }

        var rows: [[Piece]] = []
        for piece in sorted {
            if var last = rows.last, let anchor = last.first,
               abs(anchor.midY - piece.midY) < max(anchor.height, piece.height) * 0.5 {
                last.append(piece)
                rows[rows.count - 1] = last
            } else {
                rows.append([piece])
            }
        }

        return rows.map { row in
            row.sorted { $0.minX < $1.minX }
                .map(\.text)
                .joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        .filter { !$0.isEmpty }
    }
}

/// 多行文字 → 一笔笔：OCR 出来的东西常常是一行一笔，
/// 但也可能是「合计 ¥320」这种汇总行，交给规则和 AI 各自判断。
enum OCRText {
    /// 明显是合计/找零/单价这些行，不当作一笔账（否则会多记一笔）
    static let skipMarks = ["合计", "总计", "小计", "应付", "实付", "找零", "优惠", "折后", "金额合计", "共"]

    /// 给小票类文本做一次轻整理：去掉行首的序号和星号，保持原有换行
    static func tidy(_ text: String) -> String {
        let lines = text
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { line -> String in
                var value = line.trimmingCharacters(in: .whitespacesAndNewlines)
                for mark in ["*", "·", "•", "-", "—"] where value.hasPrefix(mark) {
                    value.removeFirst()
                    value = value.trimmingCharacters(in: .whitespaces)
                }
                return value
            }
            .filter { !$0.isEmpty }
        return lines.joined(separator: "\n")
    }

    /// 只留一行行「像钱」的片段给规则兜底：没配 Key 时也能认出几笔
    static func entryLines(_ text: String) -> [String] {
        text
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { line in
                guard !line.isEmpty else { return false }
                guard VoiceEntryParser.firstAmount(in: line) != nil else { return false }
                return !skipMarks.contains { line.contains($0) }
            }
    }
}
