import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @Environment(EmulatorStore.self) private var store
    @State private var confirmRemoval = false
    @State private var confirmVersionRemoval = false
    @State private var confirmRoot = false
    @State private var dropTargeted = false

    var body: some View {
        @Bindable var store = store

        VStack(spacing: 18) {
            Image(systemName: "iphone.gen3")
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(.tint)

            Picker("Android version", selection: Binding(get: { store.version }, set: { store.select($0) })) {
                ForEach(AndroidVersion.all) { Text($0.name).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            .disabled(store.isBusy || store.phase == .running)
            .help("Each version is a separate device with its own apps and data. Stop Android to switch.")

            Text(title)
                .font(.title2.weight(.semibold))
            Text(subtitle)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if let activity = store.activity {
                VStack(spacing: 8) {
                    if let progress = store.progress {
                        ProgressView(value: progress)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                    Text(activity)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: 320)
            } else {
                actions
            }

            Spacer(minLength: 0)

            HStack {
                Text("Disk used: \(store.diskUsage.formatted(.byteCount(style: .file)))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
                if store.phase != .notInstalled {
                    Button("Remove \(store.version.name)…", role: .destructive) { confirmVersionRemoval = true }
                        .controlSize(.small)
                        .disabled(store.isBusy)
                }
                Button("Remove all data…", role: .destructive) { confirmRemoval = true }
                    .controlSize(.small)
                    .disabled(store.diskUsage == 0 || store.isBusy)
            }
        }
        .padding(28)
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(.tint, style: StrokeStyle(lineWidth: 3, dash: [8]))
                    .padding(8)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard store.phase == .running, !store.isBusy,
                  let apk = urls.first(where: { $0.pathExtension.lowercased() == "apk" }) else { return false }
            store.installAPK(apk)
            return true
        } isTargeted: { dropTargeted = $0 && store.phase == .running }
        .sheet(isPresented: .constant(store.plan != nil)) {
            if let plan = store.plan {
                LicenseSheet(plan: plan)
            }
        }
        .confirmationDialog("Delete the emulator, the Android image and all its data?", isPresented: $confirmRemoval) {
            Button("Delete", role: .destructive) { store.removeEverything() }
        } message: {
            Text("This cannot be undone.")
        }
        .confirmationDialog("Delete \(store.version.name), its apps and its data?", isPresented: $confirmVersionRemoval) {
            Button("Delete", role: .destructive) { store.removeVersion() }
        } message: {
            Text("Other Android versions are kept. This cannot be undone.")
        }
        .confirmationDialog("Root this Android device with Magisk?", isPresented: $confirmRoot) {
            Button("Root") { store.root() }
        } message: {
            Text("Capsule downloads Magisk \(Rooter.version) from GitHub, patches the boot ramdisk and restarts Android. Apps that check device integrity may stop working.")
        }
        .alert("Android is rooted", isPresented: .constant(store.notice != nil)) {
            Button("OK") { store.notice = nil }
        } message: {
            Text(store.notice ?? "")
        }
        .alert("Something went wrong", isPresented: .constant(store.errorMessage != nil)) {
            Button("OK") { store.errorMessage = nil }
        } message: {
            Text(store.errorMessage ?? "")
        }
    }

    @ViewBuilder
    private var actions: some View {
        switch store.phase {
        case .notInstalled:
            Button("Install \(store.version.name)") { store.loadPlan() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        case .stopped:
            Button("Start") { store.start() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            if store.isRooted {
                Button("Remove root") { store.unroot() }
            }
        case .running:
            Button("Stop") { store.stop() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            if store.isRooted {
                Button("Expose su for older root apps") { store.installSuCompat() }
                    .help("Adds /system/bin/su through a Magisk module. Needs root granted to Shell.")
                Button("Remove root") { store.unroot() }
            } else {
                Button("Root with Magisk…") { confirmRoot = true }
            }
        }
    }

    private var title: String {
        switch store.phase {
        case .notInstalled: "\(store.version.name) is not installed yet"
        case .stopped: store.isRooted ? "\(store.version.name) is ready, rooted" : "\(store.version.name) is ready"
        case .running: store.isRooted ? "\(store.version.name) is running, rooted" : "\(store.version.name) is running"
        }
    }

    private var subtitle: String {
        switch store.phase {
        case .notInstalled: "Capsule downloads the emulator and a Play Store image from Google."
        case .stopped: "Start the device to open the Play Store."
        case .running: "Drop an APK here to install it."
        }
    }
}
