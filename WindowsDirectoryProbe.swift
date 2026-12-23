import Foundation

let fm = FileManager.default
let root = fm.temporaryDirectory.appendingPathComponent("loom-dir-\(UUID().uuidString)").resolvingSymlinksInPath()
try fm.createDirectory(at: root, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: root) }

func stamp(_ folder: URL) throws -> Date {
    try folder.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate ?? .distantPast
}

do {
    try fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1000)], ofItemAtPath: root.path)
    print("directory set date", try stamp(root))
} catch {
    let error = error as NSError
    print("directory set date error", error.domain, error.code)
}

for mode in ["immediate", "after", "before"] {
    var repeated = [0, 0, 0], missing = [0, 0, 0]
    for i in 0..<100 {
        let folder = root.appendingPathComponent("row-\(mode)-\(i)")
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("row.loom")
        let extra = folder.appendingPathComponent("row.loom.sig")
        var previous = try stamp(folder)
        for step in 0..<3 {
            if mode == "before" { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01)) }
            if step == 2 {
                try fm.removeItem(at: file)
                try fm.removeItem(at: extra)
            } else {
                try Data("row \(step)".utf8).write(to: file, options: .atomic)
                try Data("sidecar \(step)".utf8).write(to: extra, options: .atomic)
            }
            if mode == "after" { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01)) }
            let next = try stamp(folder)
            if next == .distantPast { missing[step] += 1 }
            else if previous == next { repeated[step] += 1 }
            previous = next
        }
    }
    print("RESULT", mode, "repeats", repeated, "missing", missing)
}
