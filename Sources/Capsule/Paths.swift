import Foundation

enum Paths {
    // Kept free of spaces: SDK and AVD paths with spaces are a known source of emulator failures.
    static let root = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Capsule", isDirectory: true)

    static let sdk = root.appendingPathComponent("sdk", isDirectory: true)
    static let avdHome = root.appendingPathComponent("avd", isDirectory: true)
    static let avdDir = avdHome.appendingPathComponent("\(avdName).avd", isDirectory: true)
    static let downloads = root.appendingPathComponent("downloads", isDirectory: true)
    static let magisk = root.appendingPathComponent("magisk", isDirectory: true)
    static let log = root.appendingPathComponent("emulator.log")

    static let emulator = sdk.appendingPathComponent("emulator/emulator")
    static let adb = sdk.appendingPathComponent("platform-tools/adb")

    static let avdName = "Capsule"
    static let apiLevel = 34
    static let imageTag = "google_apis_playstore"
    static let imagePackage = "system-images;android-\(apiLevel);\(imageTag);arm64-v8a"
    static let imageParentRel = "system-images/android-\(apiLevel)/\(imageTag)"
    static let imageDirRel = "\(imageParentRel)/arm64-v8a"
    static let imageDir = sdk.appendingPathComponent(imageDirRel, isDirectory: true)

    static let stockRamdisk = imageDir.appendingPathComponent("ramdisk.img")
    static let patchedRamdisk = avdDir.appendingPathComponent("ramdisk-magisk.img")
}

struct CapsuleError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
