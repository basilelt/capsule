import Foundation

enum Rooter {
    static let version = "v31.1"
    private static let apkURL = URL(string: "https://github.com/topjohnwu/Magisk/releases/download/\(version)/Magisk-\(version).apk")!
    private static let apkSHA256 = "89cefac0a318afa39fb3880c45c87b036c05bc1ebf02a7a715b7f8d7c26ac6e7"
    private static let scriptURL = URL(string: "https://raw.githubusercontent.com/topjohnwu/Magisk/\(version)/scripts/avd_patch.sh")!
    private static let scriptSHA256 = "ded1e6c39c2061ba112f1cd24b6c50811a987063d809a7502171e4fc1c8e877e"

    private static let apk = Paths.magisk.appendingPathComponent("Magisk-\(version).apk")
    private static let script = Paths.magisk.appendingPathComponent("avd_patch.sh")
    private static let remoteDir = "/data/local/tmp"

    static var nextSteps: String {
        Paths.apiLevel == 28 ? steps + "\n" + pieNote : steps
    }

    private static let pieNote = """
    On Android 9, Magisk then warns on every launch that the device "needs reflash". Choose Cancel: this image has no partition Magisk can use for early-boot files, and root works without it.
    """

    private static let steps = """
    Magisk is open in Android. Two steps remain there:
    1. Accept "Requires additional setup". Android reboots once.
    2. Grant root per app in Magisk > Superuser > +. Magisk \(version) no longer shows a prompt, so apps are denied until added. Add "Shell" for adb.
    """

    static func root(report: @escaping @Sendable (String) -> Void) async throws {
        let fm = FileManager.default
        guard await Device.isBooted() else { throw CapsuleError("Start Android before rooting it") }
        try await Device.checkRunningVersion()

        report("Downloading Magisk \(version)")
        try await fetch(apkURL, to: apk, sha256: apkSHA256)
        try await fetch(scriptURL, to: script, sha256: scriptSHA256)

        let staging = Paths.magisk.appendingPathComponent("staging", isDirectory: true)
        try? fm.removeItem(at: staging)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }

        try await Shell.check(URL(fileURLWithPath: "/usr/bin/unzip"),
                              ["-j", "-o", "-q", apk.path, "lib/arm64-v8a/*", "assets/*.sh", "-d", staging.path])
        for file in try fm.contentsOfDirectory(at: staging, includingPropertiesForKeys: nil) {
            let name = file.lastPathComponent
            guard name.hasPrefix("lib"), name.hasSuffix(".so") else { continue }
            try fm.moveItem(at: file, to: staging.appendingPathComponent(String(name.dropFirst(3).dropLast(3))))
        }
        try fm.copyItem(at: script, to: staging.appendingPathComponent("avd_patch.sh"))
        try fm.copyItem(at: Paths.stockRamdisk, to: staging.appendingPathComponent("ramdisk.img"))

        report("Patching the boot ramdisk")
        try await Device.adbCheck("shell", "rm -rf \(remoteDir)/*")
        let files = try fm.contentsOfDirectory(at: staging, includingPropertiesForKeys: nil).map(\.path)
        try await Shell.check(Paths.adb, ["-s", Device.serial, "push"] + files + [remoteDir], env: Device.env)
        try await Device.adbCheck("shell", "sh", "\(remoteDir)/avd_patch.sh", "\(remoteDir)/ramdisk.img")

        let pulled = staging.appendingPathComponent("ramdisk-magisk.img")
        try await Device.adbCheck("pull", "\(remoteDir)/ramdisk.img.magisk", pulled.path)
        try await Device.adbCheck("shell", "rm -rf \(remoteDir)/*")

        try? fm.removeItem(at: Paths.patchedRamdisk)
        try fm.moveItem(at: pulled, to: Paths.patchedRamdisk)

        report("Restarting Android")
        try await Device.stop()
        do {
            try await Device.start()
            guard try await magiskVersion() != nil else { throw CapsuleError("Magisk did not start") }
            report("Installing the Magisk app")
            try await Device.installAPK(apk)
            try await Device.adb("shell", "monkey", "-p", "com.topjohnwu.magisk", "-c", "android.intent.category.LAUNCHER", "1")
        } catch {
            try? await Device.stop()
            try? fm.removeItem(at: Paths.patchedRamdisk)
            throw CapsuleError("Rooting failed and was rolled back: \(error.localizedDescription)")
        }
    }

    static func magiskVersion() async throws -> String? {
        let result = try await Device.adb("shell", "PATH=$PATH:/debug_ramdisk magisk -v")
        return result.ok ? result.trimmed : nil
    }

    static func installSuCompat() async throws {
        try await Device.checkRunningVersion()
        guard try await Device.adb("shell", "su -c id").output.contains("uid=0") else {
            throw CapsuleError("Grant root to \"Shell\" in Magisk > Superuser > + first")
        }
        let module = "/data/adb/modules/su_compat"
        let prop = [
            "id=su_compat",
            "name=su compatibility path",
            "version=1",
            "versionCode=1",
            "author=Capsule",
            "description=Exposes su at /system/bin/su for apps that look for it at a fixed path",
        ].joined(separator: "\\n")
        let script = "mkdir -p \(module)/system/bin && printf '\(prop)\\n' > \(module)/module.prop"
            + " && ln -sf \"$(command -v magisk)\" \(module)/system/bin/su"
        try await Device.adbCheck("shell", "su", "-c", "'\(script.replacingOccurrences(of: "'", with: "'\\''"))'")
        try await Device.stop()
        try await Device.start()
        guard try await Device.adb("shell", "/system/bin/su -c id").output.contains("uid=0") else {
            throw CapsuleError("su is still missing from /system/bin after the restart")
        }
    }

    static func unroot() async throws {
        try await Device.checkRunningVersion()
        let wasRunning = await Device.isRunning()
        if wasRunning { try await Device.stop() }
        try? FileManager.default.removeItem(at: Paths.patchedRamdisk)
        if wasRunning { try await Device.start() }
    }

    private static func fetch(_ url: URL, to file: URL, sha256: String) async throws {
        if FileManager.default.fileExists(atPath: file.path), try await Checksum.sha256(of: file) == sha256 { return }
        try await Downloader.download(url, to: file)
        guard try await Checksum.sha256(of: file) == sha256 else {
            try? FileManager.default.removeItem(at: file)
            throw CapsuleError("Checksum mismatch for \(file.lastPathComponent)")
        }
    }
}
