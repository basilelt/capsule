import Foundation

enum Installer {
    static let requiredFreeSpace: Int64 = 8 << 30

    static func install(_ plan: InstallPlan, report: @escaping @Sendable (String, Double) -> Void) async throws {
        let fm = FileManager.default
        try fm.createDirectory(at: Paths.root, withIntermediateDirectories: true)

        let free = try Paths.root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage ?? 0
        guard free >= requiredFreeSpace else {
            throw CapsuleError("Not enough disk space: \(free.formatted(.byteCount(style: .file))) free, 8 GB needed")
        }

        let total = Double(plan.totalSize)
        var done: Int64 = 0
        for item in plan.items {
            let zip = Paths.downloads.appendingPathComponent(item.url.lastPathComponent)
            let before = done
            report("Downloading \(item.name)", Double(before) / total)
            try await Downloader.download(item.url, to: zip) { written in
                report("Downloading \(item.name)", Double(before + written) / total)
            }
            done += item.size

            report("Verifying \(item.name)", Double(done) / total)
            guard try await Checksum.sha1(of: zip) == item.sha1 else {
                try? fm.removeItem(at: zip)
                throw CapsuleError("Checksum mismatch for \(item.name)")
            }

            report("Unpacking \(item.name)", Double(done) / total)
            try fm.createDirectory(at: item.unzipInto, withIntermediateDirectories: true)
            try await Shell.check(URL(fileURLWithPath: "/usr/bin/ditto"), ["-x", "-k", zip.path, item.unzipInto.path])
            try fm.removeItem(at: zip)
        }

        try? fm.removeItem(at: Paths.downloads)
        try fm.createDirectory(at: Paths.sdk.appendingPathComponent("platforms"), withIntermediateDirectories: true)
        try Device.writeAVD()
    }
}
