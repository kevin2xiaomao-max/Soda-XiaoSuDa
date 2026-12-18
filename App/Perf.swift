import Foundation
import Dispatch
import Darwin

// MARK: - 阶段

enum PerfStage: String, CaseIterable {
    case appLaunch      = "T0 App 启动"
    case launchGate     = "T1 LaunchGate 启动"
    case splash         = "T2 Splash 出现"
    case storeReady     = "T3 SwiftData 初始化完成"
    case todayMounted   = "T4 Today 首屏挂载完成"
    case todayTasks     = "T5 Today 页面任务完成"
    case briefSync      = "T6 BriefSync 晚到块创建"
    case sidebar        = "T8 侧边栏首次打开"
}

// MARK: - 门面

enum Perf {
    // ⚠️ 采数期间的临时强制开关。正式状态必须是 nil（走启动参数）。
    static let forcedPerf: Bool? = nil
    static let forcedGlass: Bool? = nil
    static let enabled: Bool = forcedPerf ?? ProcessInfo.processInfo.arguments.contains("-perf")

    static func start() {
        guard enabled else { return }
        PerfRecorder.shared.start()
    }

    static func mark(_ stage: PerfStage) {
        guard enabled else { return }
        PerfRecorder.shared.mark(stage)
    }

    /// M 系列事件标记：id 形如 "M1"，note 写清「实际代表什么、是否只是近似」
    static func marker(_ id: String, _ note: String) {
        guard enabled else { return }
        PerfRecorder.shared.marker(id, note)
    }

    /// 卡片进入视图树的计数（只统计 glassCard 兼容入口这一路）
    static func noteGlassCard() {
        guard enabled else { return }
        PerfRecorder.shared.noteGlassCard()
    }

    static func homeWindowStart() {
        guard enabled else { return }
        PerfRecorder.shared.open(.home)
    }

    static func sidebarOpenStart() {
        guard enabled else { return }
        PerfRecorder.shared.open(.sidebar)
    }

    static func sidebarContentShown() {
        guard enabled else { return }
        PerfRecorder.shared.windowEvent("首次内容出现（SidebarView.onAppear，近似）")
    }
}

// MARK: - 实验开关（Batch 3A）

/// 只有 `-perf` 与 `-perf-ab=glass` 同时存在，玻璃隔离实验才生效。
/// 缺任意一个，`solidGlass` 都是 false，正式渲染完全不受影响。
enum PerfExperiment {
    static let abGlass: Bool = {
        if let forced = Perf.forcedGlass { return forced }
        guard Perf.enabled else { return false }
        return ProcessInfo.processInfo.arguments.contains("-perf-ab=glass")
    }()

    /// 历史 AB 隔离实验开关（首页所有卡片统一切实色）。
    /// 新材质体系下正式渲染由 `.themeSurface` 解析，此开关不再影响画面，仅保留启动参数与标签。
    static let solidGlass: Bool = abGlass

    static var label: String {
        abGlass ? "AB=glass 玻璃切实色" : "AB=off 正式玻璃"
    }
}

// MARK: - 窗口类型

enum PerfWindow: String {
    case home = "HOME"
    case sidebar = "SIDEBAR"

    var durationNS: UInt64 {
        switch self {
        case .home: return 1_500_000_000      // 1.5s
        case .sidebar: return 2_000_000_000   // 2s
        }
    }
}

// MARK: - 采样器

final class PerfRecorder: @unchecked Sendable {
    static let shared = PerfRecorder()

    private enum K {
        static let oneSecond: UInt64 = 1_000_000_000
        static let tick: UInt64 = 50_000_000          // 50ms
        static let steadyAt: UInt64 = 10 * oneSecond
        static let summaryAt: UInt64 = 12 * oneSecond
    }

    private struct Sample {
        let bytes: UInt64
        let ns: UInt64
        let label: String
    }

    private struct Event {
        let label: String
        let ns: UInt64
        let bytes: UInt64
        let relativeToWindow: Bool
    }

    private struct WindowResult {
        let name: String
        let base: UInt64
        let peak: UInt64
        let peakNS: UInt64
        let samples: [Sample]
        let events: [Event]
        let spanNS: UInt64
        let minGapNS: UInt64
        let maxGapNS: UInt64
        let targetNS: UInt64
        let glassCount: Int
    }

    let enabled = Perf.enabled

    private let lock = NSLock()
    private let queue = DispatchQueue(label: "soda.perf.sample", qos: .utility)

    private var started = false
    private var windowClosed = false
    private var bootNS: UInt64 = 0

    private var baseline: UInt64?
    private var peak: Sample?
    private var steady: Sample?

    private var stageAt: [PerfStage: UInt64] = [:]
    private var repeats: [PerfStage: Int] = [:]
    private var markerSeen: Set<String> = []
    private var glassCount = 0
    private var ticks = 0
    private var results: [WindowResult] = []

    private var timer: DispatchSourceTimer?
    private var next1HzAbs: UInt64 = 0

    // 当前关键窗口
    private var winKind: PerfWindow?
    private var winBase: UInt64 = 0
    private var winStartAbs: UInt64 = 0
    private var winEndAbs: UInt64 = 0
    private var winNextAbs: UInt64 = 0
    private var winSamples: [Sample] = []
    private var winEvents: [Event] = []
    private var winPeak: UInt64 = 0
    private var winPeakNS: UInt64 = 0
    private var winMinGap: UInt64 = .max
    private var winMaxGap: UInt64 = 0
    private var winLastAbs: UInt64 = 0

    // MARK: 起停

    func start() {
        guard enabled else { return }

        lock.lock()
        if started { lock.unlock(); return }
        started = true
        bootNS = DispatchTime.now().uptimeNanoseconds
        lock.unlock()

        print("[perf] 启动采样：\(PerfExperiment.label)｜窗口 50ms（HOME 1.5s / SIDEBAR 2s）｜1Hz 12s 后自停")

        mark(.appLaunch)   // T0

        let source = DispatchSource.makeTimerSource(queue: queue)
        source.setEventHandler { [weak self] in self?.tick() }

        lock.lock()
        timer = source
        next1HzAbs = DispatchTime.now().uptimeNanoseconds + K.oneSecond
        let first = next1HzAbs
        lock.unlock()

        source.resume()
        lock.lock()
        _ = scheduleLocked(at: first)
        lock.unlock()
    }

    // MARK: 阶段事件

    func mark(_ stage: PerfStage) {
        guard enabled else { return }

        lock.lock()
        if stageAt[stage] != nil {
            repeats[stage, default: 0] += 1
            lock.unlock()
            return
        }
        let now = DispatchTime.now().uptimeNanoseconds
        let ns = relativeLocked(now)
        stageAt[stage] = ns

        let bytes = Self.footprintBytes()
        var isPeak = false
        if let bytes {
            if baseline == nil || stage == .appLaunch { baseline = bytes }
            isPeak = updatePeakLocked(bytes: bytes, ns: ns, label: stage.rawValue)
        }
        let base = baseline
        if let kind = winKind, let bytes {
            winEvents.append(Event(label: stage.rawValue, ns: ns, bytes: bytes, relativeToWindow: false))
            _ = kind
        }
        lock.unlock()

        print(Self.line(stage: stage.rawValue, ns: ns, bytes: bytes, base: base,
                        isPeak: isPeak && stage != .appLaunch))
    }

    /// M 系列：只在第一次出现时打印，避免刷屏
    func marker(_ id: String, _ note: String) {
        guard enabled else { return }

        lock.lock()
        if markerSeen.contains(id) { lock.unlock(); return }
        markerSeen.insert(id)
        let now = DispatchTime.now().uptimeNanoseconds
        let ns = relativeLocked(now)
        let bytes = Self.footprintBytes()
        let base = baseline
        if let kind = winKind, let bytes, winWindowRel(ns) >= 0 {
            winEvents.append(Event(label: "\(id) \(note)", ns: ns, bytes: bytes, relativeToWindow: true))
            _ = kind
        }
        lock.unlock()

        print(Self.markerLine(id: id, note: note, ns: ns, bytes: bytes, base: base))
    }

    func noteGlassCard() {
        guard enabled else { return }

        lock.lock()
        glassCount += 1
        let first = glassCount == 1
        let now = DispatchTime.now().uptimeNanoseconds
        let ns = relativeLocked(now)
        let bytes = Self.footprintBytes()
        let base = baseline
        if let kind = winKind, let bytes {
            winEvents.append(Event(label: "M3 首张玻璃卡 onAppear", ns: ns, bytes: bytes, relativeToWindow: true))
            _ = kind
            _ = first
        }
        let count = glassCount
        lock.unlock()

        if first {
            print(Self.markerLine(id: "M3", note: "第 1 张玻璃卡 onAppear（近似：进树 ≠ 已上屏）",
                                  ns: ns, bytes: bytes, base: base))
        } else if count == 6 {
            print("[perf][M] M3' 第 6 张玻璃卡 onAppear\tt=\(Self.ms(ns))\tmem=\(bytes.map(Self.mb) ?? "n/a")")
        }
    }

    // MARK: 关键窗口

    func open(_ kind: PerfWindow) {
        guard enabled else { return }

        lock.lock()
        var closing: WindowResult?
        if winKind != nil { closing = closeWindowLocked() }

        let now = DispatchTime.now().uptimeNanoseconds
        let bytes = Self.footprintBytes() ?? 0
        winKind = kind
        winBase = bytes
        winStartAbs = now
        winEndAbs = now + kind.durationNS
        winNextAbs = now + K.tick
        winSamples = []
        winEvents = [Event(label: "窗口打开（基准当场采样）", ns: relativeLocked(now), bytes: bytes, relativeToWindow: true)]
        winPeak = bytes
        winPeakNS = 0
        winMinGap = .max
        winMaxGap = 0
        winLastAbs = now
        let deadline = winNextAbs
        _ = scheduleLocked(at: deadline)
        lock.unlock()

        if let closing { printClose(closing) }

        print("[perf][\(kind.rawValue)] 窗口打开 50ms×\(Self.ms(kind.durationNS))"
              + "\t基准=\(Self.mb(bytes))\t基准ΔT0=\(baseline.map { Self.deltaMB(bytes, $0) } ?? "n/a")"
              + "\t\(PerfExperiment.label)")
    }

    func windowEvent(_ label: String) {
        guard enabled else { return }

        lock.lock()
        guard let kind = winKind else { lock.unlock(); return }
        let now = DispatchTime.now().uptimeNanoseconds
        let bytes = Self.footprintBytes() ?? 0
        let ns = relativeLocked(now)
        winEvents.append(Event(label: label, ns: ns, bytes: bytes, relativeToWindow: true))
        let offset = now >= winStartAbs ? now - winStartAbs : 0
        let base = winBase
        lock.unlock()

        print("[perf][\(kind.rawValue)] ● \(label)\t+\(Self.ms(offset))"
              + "\tmem=\(Self.mb(bytes))\tΔ窗口=\(Self.deltaMB(bytes, base))")
    }

    // MARK: 单定时器

    @discardableResult
    private func scheduleLocked(at absolute: UInt64) -> UInt64 {
        let now = DispatchTime.now().uptimeNanoseconds
        let when = max(absolute, now + 200_000)
        timer?.schedule(deadline: .now() + .nanoseconds(Int(when - now)))
        return when
    }

    private func tick() {
        guard enabled else { return }

        lock.lock()
        let now = DispatchTime.now().uptimeNanoseconds

        // ① 关键窗口进行中：50ms 采样，不打印（结束统一出报告）
        if let kind = winKind {
            if now < winEndAbs {
                if let bytes = Self.footprintBytes() {
                    let ns = relativeLocked(now)
                    let gap = now > winLastAbs ? now - winLastAbs : 0
                    if !winSamples.isEmpty {
                        winMinGap = min(winMinGap, gap)
                        winMaxGap = max(winMaxGap, gap)
                    }
                    winLastAbs = now
                    winSamples.append(Sample(bytes: bytes, ns: ns, label: kind.rawValue))
                    if bytes > winPeak {
                        winPeak = bytes
                        winPeakNS = now >= winStartAbs ? now - winStartAbs : 0
                    }
                    _ = updatePeakLocked(bytes: bytes, ns: ns, label: "\(kind.rawValue) +\(Self.ms(now >= winStartAbs ? now - winStartAbs : 0))")
                }
                winNextAbs += K.tick
                let deadline = winNextAbs
                _ = scheduleLocked(at: deadline)
                lock.unlock()
                return
            }

            let result = closeWindowLocked()
            next1HzAbs = now + K.oneSecond
            let deadline = next1HzAbs
            _ = scheduleLocked(at: deadline)
            lock.unlock()
            printClose(result)
            return
        }

        // ② 1Hz 常规采样
        ticks += 1
        var out: [String] = []

        if let bytes = Self.footprintBytes() {
            let ns = relativeLocked(now)
            let base = baseline
            let isPeak = updatePeakLocked(bytes: bytes, ns: ns, label: "1Hz t=\(Self.ms(ns))")
            out.append("[perf] · 1Hz  t=\(Self.ms(ns))\tmem=\(Self.mb(bytes))\tΔ=\(base.map { Self.deltaMB(bytes, $0) } ?? "n/a")"
                       + (isPeak ? "\t← 新峰值" : ""))
            if steady == nil, ns >= K.steadyAt {
                steady = Sample(bytes: bytes, ns: ns, label: "steady")
                out.append("[perf] steady  t=\(Self.ms(ns))\tmem=\(Self.mb(bytes))\tΔ=\(base.map { Self.deltaMB(bytes, $0) } ?? "n/a")")
            }
        } else {
            out.append("[perf] · 1Hz  t=\(Self.ms(relativeLocked(now)))\tmem=n/a")
        }

        let closing = relativeLocked(now) >= K.summaryAt
        var summary: [String] = []
        if closing {
            windowClosed = true
            summary = buildSummaryLocked()
            timer?.cancel()
            timer = nil
        } else {
            next1HzAbs += K.oneSecond
            let deadline = next1HzAbs
            _ = scheduleLocked(at: deadline)
        }
        lock.unlock()

        for line in out { print(line) }
        for line in summary { print(line) }
    }

    // MARK: 收窗口

    private func closeWindowLocked() -> WindowResult {
        let kind = winKind ?? .home
        let endAbs = DispatchTime.now().uptimeNanoseconds
        let span = endAbs >= winStartAbs ? endAbs - winStartAbs : 0
        let result = WindowResult(
            name: kind.rawValue,
            base: winBase,
            peak: winPeak,
            peakNS: winPeakNS,
            samples: winSamples,
            events: winEvents,
            spanNS: span,
            minGapNS: winMinGap == .max ? 0 : winMinGap,
            maxGapNS: winMaxGap,
            targetNS: kind.durationNS,
            glassCount: glassCount
        )
        results.append(result)
        winKind = nil
        winSamples = []
        winEvents = []
        winPeak = 0
        winPeakNS = 0
        winMinGap = .max
        winMaxGap = 0
        return result
    }

    private func printClose(_ r: WindowResult) {
        let base0 = baseline
        print("[perf][\(r.name)] ───── 窗口结束 ─────")
        print("[perf][\(r.name)] 采样 \(r.samples.count) 次 / 实际跨度 \(Self.ms(r.spanNS))（目标 \(Self.ms(r.targetNS))）\t\(PerfExperiment.label)")
        print("[perf][\(r.name)] 实际间隔 平均 \(Self.ms(r.samples.count > 1 ? r.spanNS / UInt64(r.samples.count - 1) : 0))"
              + " / 最短 \(Self.ms(r.minGapNS)) / 最长 \(Self.ms(r.maxGapNS))（50ms 名义；print I/O 与主线程忙时会推迟定时器，表内一律用时间戳）")
        print("[perf][\(r.name)] 窗口基准 \(Self.mb(r.base))\tΔT0=\(base0.map { Self.deltaMB(r.base, $0) } ?? "n/a")")
        print("[perf][\(r.name)] 峰值 \(Self.mb(r.peak)) @+\(Self.ms(r.peakNS))"
              + "\tΔT0=\(base0.map { Self.deltaMB(r.peak, $0) } ?? "n/a")\tΔ窗口=\(Self.deltaMB(r.peak, r.base))")
        printNeighbours(r)
        let zero = r.samples.first?.ns ?? 0
        for e in r.events {
            let offset = e.ns >= zero ? e.ns - zero : 0
            let base0 = baseline
            print("[perf][\(r.name)] ● \(e.label)\t+\(Self.ms(offset))"
                  + "\tmem=\(Self.mb(e.bytes))\tΔT0=\(base0.map { Self.deltaMB(e.bytes, $0) } ?? "n/a")")
        }
        print("[perf][\(r.name)] 定时器已停（窗口 \(Self.ms(r.targetNS))，不常驻）；1Hz 恢复")
    }

    private func printNeighbours(_ r: WindowResult) {
        guard let idx = r.samples.firstIndex(where: { $0.ns == peakAbsolute(r) }) else { return }
        let base0 = baseline
        let before = Array(r.samples[max(0, idx - 3)..<idx])
        let after = Array(r.samples[(idx + 1)...].prefix(3))
        if !before.isEmpty {
            print("[perf][\(r.name)] 峰值前（不含峰值）：")
            for s in before {
                print("[perf][\(r.name)]   +\(Self.ms(s.ns - (r.samples.first?.ns ?? s.ns)))\tmem=\(Self.mb(s.bytes))\tΔT0=\(base0.map { Self.deltaMB(s.bytes, $0) } ?? "n/a")")
            }
        }
        if !after.isEmpty {
            print("[perf][\(r.name)] 峰值后：")
            for s in after {
                print("[perf][\(r.name)]   +\(Self.ms(s.ns - (r.samples.first?.ns ?? s.ns)))\tmem=\(Self.mb(s.bytes))\tΔT0=\(base0.map { Self.deltaMB(s.bytes, $0) } ?? "n/a")")
            }
        }
    }

    private func peakAbsolute(_ r: WindowResult) -> UInt64 {
        r.samples.first(where: { $0.bytes == r.peak })?.ns ?? 0
    }

    // MARK: 总结

    private func buildSummaryLocked() -> [String] {
        var lines: [String] = []
        let base = baseline
        lines.append("[perf] ───── 启动基线（task_vm_info.phys_footprint）─────")
        lines.append("[perf] baseline(T0)  \(base.map(Self.mb) ?? "n/a")")
        if let peak {
            lines.append("[perf] peak(全局)    \(Self.mb(peak.bytes)) @\(peak.label)\tΔ=\(base.map { Self.deltaMB(peak.bytes, $0) } ?? "n/a")")
        } else {
            lines.append("[perf] peak(全局)    n/a")
        }
        if let steady {
            lines.append("[perf] steady        \(Self.mb(steady.bytes)) t=\(Self.ms(steady.ns))\tΔ=\(base.map { Self.deltaMB(steady.bytes, $0) } ?? "n/a")")
        } else {
            lines.append("[perf] steady        n/a")
        }

        func at(_ s: PerfStage) -> String { stageAt[s].map(Self.ms) ?? "—" }
        lines.append("[perf] 启动耗时 T0→T2 \(at(.splash)) T0→T3 \(at(.storeReady)) T0→T4 \(at(.todayMounted)) T0→T5 \(at(.todayTasks))")

        for r in results {
            lines.append("[perf][\(r.name)] 结论：基准 \(Self.mb(r.base))｜峰值 \(Self.mb(r.peak))@+\(Self.ms(r.peakNS))"
                         + "｜Δ窗口 \(Self.deltaMB(r.peak, r.base))｜ΔT0 \(base.map { Self.deltaMB(r.peak, $0) } ?? "n/a")"
                         + "｜玻璃卡 \(r.glassCount) 张｜\(PerfExperiment.label)")
            let gaps = r.samples.count > 1 ? r.spanNS / UInt64(r.samples.count - 1) : 0
            lines.append("[perf][\(r.name)] 采样 \(r.samples.count) 次/跨度 \(Self.ms(r.spanNS))｜间隔 平均 \(Self.ms(gaps)) 最短 \(Self.ms(r.minGapNS)) 最长 \(Self.ms(r.maxGapNS))")
            lines.append("[perf][\(r.name)] 原始 50ms（每行 2 点；t=相对窗口第一点）：")
            var buffer = ""
            for (i, s) in r.samples.enumerated() {
                let t = s.ns - (r.samples.first?.ns ?? s.ns)
                buffer += (i % 2 == 0 ? "  +\(Self.ms(t)) \(Self.mb(s.bytes))" : " | +\(Self.ms(t)) \(Self.mb(s.bytes))")
                if i % 2 == 1 || i == r.samples.count - 1 {
                    lines.append("[perf][\(r.name)]\(buffer)")
                    buffer = ""
                }
            }
            for e in r.events {
                lines.append("[perf][\(r.name)] ● \(e.label)\t\(Self.mb(e.bytes))")
            }
        }
        lines.append("[perf] ───── 结束 ─────")
        return lines
    }

    // MARK: 工具

    static func footprintBytes() -> UInt64? {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size
        )
        let result: kern_return_t = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPointer in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), intPointer, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return UInt64(info.phys_footprint)
    }

    private func relativeLocked(_ now: UInt64) -> UInt64 {
        now >= bootNS ? now - bootNS : 0
    }

    private func winWindowRel(_ ns: UInt64) -> Int64 {
        guard winKind != nil else { return -1 }
        let startRel = relativeLocked(winStartAbs)
        return Int64(ns) - Int64(startRel)
    }

    private func updatePeakLocked(bytes: UInt64, ns: UInt64, label: String) -> Bool {
        if let peak, peak.bytes >= bytes { return false }
        peak = Sample(bytes: bytes, ns: ns, label: label)
        return true
    }

    private static func line(stage: String, ns: UInt64, bytes: UInt64?, base: UInt64?, isPeak: Bool) -> String {
        let mem = bytes.map(mb) ?? "n/a"
        let delta = (bytes.flatMap { b in base.map { deltaMB(b, $0) } }) ?? "n/a"
        return "[perf] \(stage)\tt=\(ms(ns))\tmem=\(mem)\tΔ=\(delta)\(isPeak ? "\t← 新峰值" : "")"
    }

    private static func markerLine(id: String, note: String, ns: UInt64, bytes: UInt64?, base: UInt64?) -> String {
        let mem = bytes.map(mb) ?? "n/a"
        let delta = (bytes.flatMap { b in base.map { deltaMB(b, $0) } }) ?? "n/a"
        return "[perf][M] \(id) \(note)\tt=\(ms(ns))\tmem=\(mem)\tΔ=\(delta)"
    }

    static func mb(_ bytes: UInt64) -> String {
        String(format: "%.2fMB", Double(bytes) / 1_048_576.0)
    }

    static func deltaMB(_ bytes: UInt64, _ base: UInt64) -> String {
        String(format: "%+.2fMB", (Double(bytes) - Double(base)) / 1_048_576.0)
    }

    static func ms(_ ns: UInt64) -> String {
        String(format: "%.0fms", Double(ns) / 1_000_000.0)
    }
}
