import Foundation
import SwiftUI

@main
enum Entry {
    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments.first == "--cli" {
            Task {
                exit(await CLI.run(Array(arguments.dropFirst())))
            }
            dispatchMain()
        }
        CapsuleApp.main()
    }
}

struct CapsuleApp: App {
    @State private var store = EmulatorStore()

    var body: some Scene {
        Window("Capsule", id: "main") {
            ContentView()
                .environment(store)
                .frame(minWidth: 460, minHeight: 360)
        }
        .windowResizability(.contentSize)
    }
}

enum CLI {
    static func run(_ arguments: [String]) async -> Int32 {
        do {
            switch arguments.first {
            case "catalog":
                let plan = try await Catalog.load()
                for item in plan.items {
                    print("\(item.id) \(item.version) \(item.size) \(item.license) \(item.url.absoluteString)")
                }
                for license in plan.licenses { print("license \(license.id) \(license.text.count) chars") }
            case "status":
                print("installed=\(Device.isInstalled) rooted=\(Device.isRooted)")
                print("running=\(await Device.isRunning()) booted=\(await Device.isBooted())")
                print("magisk=\((try? await Rooter.magiskVersion()) ?? "none")")
            case "avd": try Device.writeAVD()
            case "start": try await Device.start()
            case "stop": try await Device.stop()
            case "root": try await Rooter.root { print($0) }
            case "unroot": try await Rooter.unroot()
            case "su-compat": try await Rooter.installSuCompat()
            case "apk": try await Device.installAPK(URL(fileURLWithPath: arguments.dropFirst().first ?? ""))
            default:
                print("usage: Capsule --cli catalog|status|avd|start|stop|root|su-compat|unroot|apk <file>")
                return 2
            }
            return 0
        } catch {
            FileHandle.standardError.write(Data("error: \(error.localizedDescription)\n".utf8))
            return 1
        }
    }
}
