import Darwin
import Foundation

/// Reads a JSONL file incrementally. The first read starts `window` bytes from the end, so a 70 MB
/// Copilot log costs the same as a small one; later reads take only what was appended.
public final class JSONLTail {
    public let path: String
    public private(set) var window: UInt64
    public private(set) var offset: UInt64 = 0
    public private(set) var startedMidway = false
    private var inode: UInt64 = 0
    private var carry = Data()
    private var started = false
    private var align = false

    /// Bookkeeping lines that can be megabytes long and say nothing a chat needs.
    private static let skip: [Data] = [
        "{\"type\":\"api-request", "{\"type\":\"data-flow", "{\"type\":\"file-history", "{\"type\":\"session.binary_asset",
        "{\"type\":\"model.", "{\"type\":\"session.usage_record", "{\"type\":\"session.compaction", "{\"type\":\"skill.",
        "{\"type\":\"world_state", "{\"type\":\"token_usage_record",
    ].map { Data($0.utf8) }

    public init(path: String, window: UInt64 = 1_500_000) {
        self.path = path
        self.window = window
    }

    public struct Read {
        public var objects: [[String: Any]]
        /// The file was replaced or truncated; anything built from earlier reads is stale.
        public var reset: Bool
    }

    public func read(maxBytes: UInt64 = 24 << 20) -> Read {
        var st = stat()
        guard stat(path, &st) == 0 else { return Read(objects: [], reset: false) }
        let size = UInt64(st.st_size)
        var reset = false
        if started, UInt64(st.st_ino) != inode || size < offset {
            reset = true
            started = false
            carry = Data()
        }
        if !started {
            inode = UInt64(st.st_ino)
            offset = size > window ? size - window : 0
            startedMidway = offset > 0
            align = startedMidway
            started = true
        }
        guard size > offset, let fh = FileHandle(forReadingAtPath: path) else { return Read(objects: [], reset: reset) }
        defer { try? fh.close() }
        let begin = offset
        try? fh.seek(toOffset: begin)
        let want = min(size - begin, maxBytes)
        guard var data = try? fh.read(upToCount: Int(want)), !data.isEmpty else { return Read(objects: [], reset: reset) }
        offset = begin + UInt64(data.count)
        if align {
            // Started mid-file: drop the partial first line.
            align = false
            if let nl = data.firstIndex(of: 0x0A) { data = data.subdata(in: data.index(after: nl)..<data.endIndex) } else { data = Data() }
        }
        var buf = carry + data
        carry = Data()
        var objects: [[String: Any]] = []
        var start = buf.startIndex
        while let nl = buf[start...].firstIndex(of: 0x0A) {
            let line = buf[start..<nl]
            start = buf.index(after: nl)
            guard !line.isEmpty, !Self.skip.contains(where: { line.starts(with: $0) }) else { continue }
            if let o = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] { objects.append(o) }
        }
        if start < buf.endIndex {
            // A line still being written; keep it for next time.
            carry = buf.subdata(in: start..<buf.endIndex)
        }
        buf = Data()
        return Read(objects: objects, reset: reset)
    }

    /// The first line of a file, for metadata that lives only at the top.
    public static func firstObject(_ path: String, limit: Int = 256 << 10) -> [String: Any]? {
        guard let fh = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? fh.close() }
        guard let data = try? fh.read(upToCount: limit), let nl = data.firstIndex(of: 0x0A) ?? (data.isEmpty ? nil : data.endIndex) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data[data.startIndex..<nl])) as? [String: Any]
    }
}

/// One look at the process table through libproc (after deskmates, MIT, same author).
public struct Processes: Sendable {
    public struct Proc: Sendable {
        public var pid: pid_t
        public var ppid: pid_t
        public var name: String
        public var start: Date
    }

    public private(set) var all: [pid_t: Proc] = [:]

    public init(_ procs: [Proc]) {
        for p in procs { all[p.pid] = p }
    }

    public static func snapshot() -> Processes {
        var pids = [pid_t](repeating: 0, count: 8192)
        let n = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        var out: [Proc] = []
        out.reserveCapacity(max(n, 0))
        for pid in pids.prefix(max(n, 0)) where pid > 0 {
            var info = proc_bsdinfo()
            let size = Int32(MemoryLayout<proc_bsdinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { continue }
            let name = withUnsafeBytes(of: info.pbi_name) { raw in
                String(cString: raw.bindMemory(to: CChar.self).baseAddress!)
            }
            let start = Date(timeIntervalSince1970: Double(info.pbi_start_tvsec) + Double(info.pbi_start_tvusec) / 1e6)
            out.append(Proc(pid: pid, ppid: pid_t(info.pbi_ppid), name: name, start: start))
        }
        return Processes(out)
    }

    public static func cwd(_ pid: pid_t) -> String? {
        var vp = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &vp, size) == size else { return nil }
        let path = withUnsafeBytes(of: vp.pvi_cdir.vip_path) { raw in
            String(cString: raw.bindMemory(to: CChar.self).baseAddress!)
        }
        return path.isEmpty ? nil : path
    }

    /// The argument vector, via KERN_PROCARGS2.
    public static func args(_ pid: pid_t) -> [String] {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 0 else { return [] }
        var buf = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buf, &size, nil, 0) == 0, size > 4 else { return [] }
        let argc = Int(buf.withUnsafeBytes { $0.load(as: Int32.self) })
        var i = 4
        while i < size, buf[i] != 0 { i += 1 } // executable path
        while i < size, buf[i] == 0 { i += 1 }
        var out: [String] = []
        while out.count < argc, i < size {
            let s = i
            while i < size, buf[i] != 0 { i += 1 }
            out.append(String(decoding: buf[s..<i], as: UTF8.self))
            i += 1
        }
        return out
    }

    public static func alive(_ pid: pid_t) -> Bool {
        pid > 0 && (kill(pid, 0) == 0 || errno == EPERM)
    }

    public func named(_ name: String) -> [Proc] {
        all.values.filter { $0.name == name }
    }

    /// Walks up from `pid` and returns the ancestors, nearest first.
    public func ancestors(of pid: pid_t) -> [Proc] {
        var out: [Proc] = []
        var cur = all[pid]?.ppid ?? 0
        var guardCount = 0
        while cur > 1, let p = all[cur], guardCount < 64 {
            out.append(p)
            cur = p.ppid
            guardCount += 1
        }
        return out
    }
}
