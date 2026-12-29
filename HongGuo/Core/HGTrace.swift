import Foundation
import QuartzCore
import UIKit

/// 操作 / 播放日志：写到 Documents/hg-trace.log（devicectl 拉回来看；问题反馈时可附带上传）
/// 每行带日期，超过 2MB 时只留后 1MB。
enum HGTrace {
    private static let q = DispatchQueue(label: "hg.trace")
    static let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("hg-trace.log")
    private static let fmt: DateFormatter = { let f = DateFormatter(); f.dateFormat = "MM-dd HH:mm:ss.SSS"; return f }()
    private static let maxBytes: UInt64 = 2 * 1024 * 1024
    nonisolated(unsafe) private static var seen = Set<String>()
    /// 同一行只记一次（视图 body 里调用，避免刷屏）
    static func once(_ s: String) {
        q.async {
            guard !seen.contains(s) else { return }
            seen.insert(s)
            DispatchQueue.main.async { log(s) }
        }
    }
    static func log(_ s: String) {
        let line = "\(fmt.string(from: Date())) \(s)\n"
        q.async {
            if let h = try? FileHandle(forWritingTo: url) {
                let end = h.seekToEndOfFile()
                h.write(Data(line.utf8)); try? h.close()
                if end > maxBytes { trim() }
            } else { try? Data(line.utf8).write(to: url) }
        }
    }
    /// 清空日志（复现问题前清一次，导出的就是干净的一段）
    static func clear() {
        q.sync {
            seen.removeAll()
            try? FileManager.default.removeItem(at: url)
        }
        log("log 已清空")
    }
    /// 导出快照：临时目录里一份带时间戳的副本，头部带版本/机型/iOS，分享出去不怕原文件还在写
    static func exportSnapshot() -> URL? {
        q.sync {}   // 等排队中的写入落盘
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyyMMdd-HHmmss"
        let dst = FileManager.default.temporaryDirectory
            .appendingPathComponent("guoduo-log-\(stamp.string(from: Date())).log")
        var machine = utsname()
        uname(&machine)
        let model = withUnsafePointer(to: &machine.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        let info = Bundle.main.infoDictionary
        let header = """
        果多日志导出 \(fmt.string(from: Date()))
        版本 \(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?")) 机型 \(model) iOS \(UIDevice.current.systemVersion)
        ----
        
        """
        let body = (try? Data(contentsOf: url)) ?? Data()
        do {
            try Data(header.utf8).write(to: dst)
            let h = try FileHandle(forWritingTo: dst)
            h.seekToEndOfFile(); h.write(body); try? h.close()
            return dst
        } catch { return nil }
    }
    /// 日志文件大小（没有日志返回 nil）
    static var fileSize: Int? {
        let n = ((try? FileManager.default.attributesOfItem(atPath: url.path)[.size]) as? NSNumber)?.intValue ?? 0
        return n > 0 ? n : nil
    }
    private static func trim() {
        guard let d = try? Data(contentsOf: url) else { return }
        var tail = d.suffix(1024 * 1024)
        if let nl = tail.firstIndex(of: 0x0A) { tail = tail[(nl + 1)...] }
        try? Data(tail).write(to: url, options: .atomic)
    }
}
