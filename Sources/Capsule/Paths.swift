import Foundation

enum Paths {
    // Kept free of spaces: SDK and AVD paths with spaces are a known source of emulator failures.
    static let root = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Capsule", isDirectory: true)

    static let sdk = root.appendingPathComponent("sdk", isDirectory: true)
    static let avdHome = root.appendingPathComponent("avd", isDirectory: true)
    static var avdDir: URL { avdHome.appendingPathComponent("\(avdName).avd", isDirectory: true) }
    static var avdPointer: URL { avdHome.appendingPathComponent("\(avdName).ini") }
    static let downloads = root.appendingPathComponent("downloads", isDirectory: true)
    static let magisk = root.appendingPathComponent("magisk", isDirectory: true)
    static let log = root.appendingPathComponent("emulator.log")

    static let emulator = sdk.appendingPathComponent("emulator/emulator")
    static let adb = sdk.appendingPathComponent("platform-tools/adb")

    private static let versionFile = root.appendingPathComponent("version")

    static var version: AndroidVersion = {
        let saved = (try? String(contentsOf: versionFile, encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return AndroidVersion.all.first { String($0.api) == saved } ?? .standard
    }()

    static func select(_ version: AndroidVersion) {
        self.version = version
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try? String(version.api).write(to: versionFile, atomically: true, encoding: .utf8)
    }

    static var apiLevel: Int { version.api }
    // The first release only had Android 14 and named its device "Capsule"; that name is kept so its data survives.
    static var avdName: String { version == .standard ? "Capsule" : "Capsule-\(apiLevel)" }
    static let imageTag = "google_apis_playstore"
    static var imagePackage: String { "system-images;android-\(apiLevel);\(imageTag);arm64-v8a" }
    static var imageRootRel: String { "system-images/android-\(apiLevel)" }
    static var imageParentRel: String { "\(imageRootRel)/\(imageTag)" }
    static var imageDirRel: String { "\(imageParentRel)/arm64-v8a" }
    static var imageDir: URL { sdk.appendingPathComponent(imageDirRel, isDirectory: true) }

    static var stockRamdisk: URL { imageDir.appendingPathComponent("ramdisk.img") }
    static var patchedRamdisk: URL { avdDir.appendingPathComponent("ramdisk-magisk.img") }
}

struct AndroidVersion: Hashable, Identifiable {
    let api: Int
    let name: String
    var id: Int { api }

    static let standard = AndroidVersion(api: 34, name: "Android 14")
    static let all = [
        AndroidVersion(api: 28, name: "Android 9"),
        AndroidVersion(api: 29, name: "Android 10"),
        AndroidVersion(api: 30, name: "Android 11"),
        AndroidVersion(api: 31, name: "Android 12"),
        AndroidVersion(api: 32, name: "Android 12L"),
        AndroidVersion(api: 33, name: "Android 13"),
        standard,
        AndroidVersion(api: 35, name: "Android 15"),
        AndroidVersion(api: 36, name: "Android 16"),
    ]
}

struct CapsuleError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
