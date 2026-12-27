import Foundation
import Observation

enum Phase: Equatable {
    case notInstalled
    case stopped
    case running
}

@MainActor
@Observable
final class EmulatorStore {
    private(set) var phase: Phase = .notInstalled
    private(set) var version = Paths.version
    private(set) var isRooted = false
    private(set) var activity: String?
    private(set) var progress: Double?
    private(set) var diskUsage: Int64 = 0
    private(set) var plan: InstallPlan?
    var errorMessage: String?
    var notice: String?

    var isBusy: Bool { activity != nil }

    init() {
        Task {
            await refresh()
            while true {
                try? await Task.sleep(for: .seconds(3))
                if !isBusy { await refreshPhase() }
            }
        }
    }

    func refresh() async {
        await refreshPhase()
        diskUsage = await Self.size(of: Paths.root)
    }

    private func refreshPhase() async {
        let running = Device.isInstalled ? await Device.isRunning() : false
        phase = !Device.isInstalled ? .notInstalled : running ? .running : .stopped
        isRooted = Device.isRooted
    }

    func select(_ version: AndroidVersion) {
        guard !isBusy, phase != .running else { return }
        Paths.select(version)
        self.version = version
        Task { await refreshPhase() }
    }

    func loadPlan() {
        perform("Reading Google's catalog") {
            let plan = try await Catalog.load()
            if plan.items.isEmpty {
                try await Installer.install(plan) { _, _ in }
            } else {
                self.plan = plan
            }
        }
    }

    func dismissPlan() {
        plan = nil
    }

    func install() {
        guard let plan else { return }
        self.plan = nil
        perform("Preparing") {
            try await Installer.install(plan) { label, fraction in
                Task { @MainActor in
                    self.activity = label
                    self.progress = fraction
                }
            }
        }
    }

    func start() {
        perform("Starting Android") { try await Device.start() }
    }

    func stop() {
        perform("Stopping Android") { try await Device.stop() }
    }

    func root() {
        perform("Rooting") {
            try await Rooter.root { label in
                Task { @MainActor in self.activity = label }
            }
            self.notice = Rooter.nextSteps
        }
    }

    func installSuCompat() {
        perform("Exposing su at /system/bin") { try await Rooter.installSuCompat() }
    }

    func unroot() {
        perform("Removing root") { try await Rooter.unroot() }
    }

    func installAPK(_ url: URL) {
        perform("Installing \(url.lastPathComponent)") { try await Device.installAPK(url) }
    }

    func removeVersion() {
        perform("Removing \(version.name)") { try await Device.removeVersion() }
    }

    func removeEverything() {
        perform("Removing all data") {
            try await Device.stop()
            _ = try? await Shell.run(Paths.adb, ["kill-server"])
            if FileManager.default.fileExists(atPath: Paths.root.path) {
                try FileManager.default.removeItem(at: Paths.root)
            }
        }
    }

    private func perform(_ label: String, _ work: @escaping () async throws -> Void) {
        guard !isBusy else { return }
        activity = label
        progress = nil
        Task {
            do {
                try await work()
            } catch {
                errorMessage = error.localizedDescription
            }
            activity = nil
            progress = nil
            await refresh()
        }
    }

    private static func size(of url: URL) async -> Int64 {
        await Task.detached {
            guard let files = FileManager.default.enumerator(
                at: url, includingPropertiesForKeys: [.totalFileAllocatedSizeKey]
            ) else { return 0 }
            var total: Int64 = 0
            while let file = files.nextObject() as? URL {
                total += Int64((try? file.resourceValues(forKeys: [.totalFileAllocatedSizeKey]))?.totalFileAllocatedSize ?? 0)
            }
            return total
        }.value
    }
}
