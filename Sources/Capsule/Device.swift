import Foundation

enum Device {
    static let consolePort = 5584
    static let serial = "emulator-\(consolePort)"

    static var env: [String: String] {
        [
            "ANDROID_SDK_ROOT": Paths.sdk.path,
            "ANDROID_HOME": Paths.sdk.path,
            "ANDROID_AVD_HOME": Paths.avdHome.path,
        ]
    }

    static var isInstalled: Bool {
        let fm = FileManager.default
        return fm.isExecutableFile(atPath: Paths.emulator.path)
            && fm.isExecutableFile(atPath: Paths.adb.path)
            && fm.fileExists(atPath: Paths.stockRamdisk.path)
            && fm.fileExists(atPath: Paths.avdDir.appendingPathComponent("config.ini").path)
    }

    static var isRooted: Bool {
        FileManager.default.fileExists(atPath: Paths.patchedRamdisk.path)
    }

    static func writeAVD() throws {
        let fm = FileManager.default
        try fm.createDirectory(at: Paths.avdDir, withIntermediateDirectories: true)

        let pointer = """
        avd.ini.encoding=UTF-8
        path=\(Paths.avdDir.path)
        target=android-\(Paths.apiLevel)

        """
        try pointer.write(to: Paths.avdPointer, atomically: true, encoding: .utf8)

        let cores = max(2, min(4, ProcessInfo.processInfo.activeProcessorCount / 2))
        let config = """
        AvdId=\(Paths.avdName)
        PlayStore.enabled=true
        abi.type=arm64-v8a
        avd.ini.displayname=\(Paths.avdName)
        avd.ini.encoding=UTF-8
        disk.dataPartition.size=6G
        fastboot.forceColdBoot=yes
        hw.accelerometer=yes
        hw.audioInput=yes
        hw.battery=yes
        hw.camera.back=none
        hw.camera.front=none
        hw.cpu.arch=arm64
        hw.cpu.ncore=\(cores)
        hw.dPad=no
        hw.gps=yes
        hw.gpu.enabled=yes
        hw.gpu.mode=auto
        hw.keyboard=yes
        hw.lcd.density=420
        hw.lcd.height=1920
        hw.lcd.width=1080
        hw.mainKeys=no
        hw.ramSize=3072
        hw.sdCard=no
        hw.sensors.orientation=yes
        hw.sensors.proximity=yes
        hw.trackBall=no
        image.sysdir.1=\(Paths.imageDirRel)/
        runtime.network.latency=none
        runtime.network.speed=full
        showDeviceFrame=no
        tag.display=Google Play
        tag.id=\(Paths.imageTag)
        vm.heapSize=256

        """
        try config.write(to: Paths.avdDir.appendingPathComponent("config.ini"), atomically: true, encoding: .utf8)
    }

    @discardableResult
    static func adb(_ arguments: String...) async throws -> ShellResult {
        try await Shell.run(Paths.adb, ["-s", serial] + arguments, env: env)
    }

    @discardableResult
    static func adbCheck(_ arguments: String...) async throws -> ShellResult {
        try await Shell.check(Paths.adb, ["-s", serial] + arguments, env: env)
    }

    static func isRunning() async -> Bool {
        guard FileManager.default.isExecutableFile(atPath: Paths.adb.path) else { return false }
        return (try? await adb("get-state"))?.ok ?? false
    }

    static func isBooted() async -> Bool {
        (try? await adb("shell", "getprop", "sys.boot_completed"))?.trimmed == "1"
    }

    static func start() async throws {
        guard !(await isRunning()) else { return }
        var arguments = [
            "-avd", Paths.avdName,
            "-ports", "\(consolePort),\(consolePort + 1)",
            "-no-snapshot",
            "-no-boot-anim",
            // The emulator advertises an IPv6 route that can go nowhere; Google sign-in then times out on Android 9.
            "-network-user-mode-options", "ipv6=off",
            "-wifi-user-mode-options", "ipv6=off",
        ]
        if isRooted {
            arguments += ["-ramdisk", Paths.patchedRamdisk.path, "-feature", "-SystemAsRoot"]
        }

        FileManager.default.createFile(atPath: Paths.log.path, contents: nil)
        let log = try FileHandle(forWritingTo: Paths.log)
        let process = Process()
        process.executableURL = Paths.emulator
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(env) { $1 }
        process.standardOutput = log
        process.standardError = log
        process.standardInput = FileHandle.nullDevice
        try process.run()

        try await waitForBoot(process: process)
    }

    static func waitForBoot(process: Process? = nil, timeout: TimeInterval = 300) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let process, !process.isRunning {
                let tail = (try? String(contentsOf: Paths.log, encoding: .utf8))?.suffix(600) ?? ""
                throw CapsuleError("The emulator exited during startup.\n\(tail)")
            }
            if await isBooted() { return }
            try await Task.sleep(for: .seconds(2))
        }
        throw CapsuleError("Android did not finish booting within \(Int(timeout)) seconds")
    }

    static func stop() async throws {
        guard await isRunning() else { return }
        // The emulator is killed without a clean shutdown, so unflushed writes would be lost.
        try await adb("shell", "sync")
        try await adb("emu", "kill")
        for _ in 0..<30 {
            if !(await isRunning()) { return }
            try await Task.sleep(for: .seconds(1))
        }
        throw CapsuleError("The emulator did not stop")
    }

    static func checkRunningVersion() async throws {
        guard await isRunning() else { return }
        let running = try await adb("shell", "getprop", "ro.build.version.sdk").trimmed
        guard running == String(Paths.apiLevel) else {
            throw CapsuleError("The running device is API \(running), not \(Paths.version.name). Stop it first.")
        }
    }

    static func removeVersion() async throws {
        try await checkRunningVersion()
        try await stop()
        let fm = FileManager.default
        for url in [Paths.avdDir, Paths.avdPointer, Paths.sdk.appendingPathComponent(Paths.imageRootRel)]
        where fm.fileExists(atPath: url.path) {
            try fm.removeItem(at: url)
        }
    }

    static func installAPK(_ url: URL) async throws {
        try await adbCheck("install", "-r", url.path)
    }
}
