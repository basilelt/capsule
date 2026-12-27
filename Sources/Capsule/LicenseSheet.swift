import SwiftUI

struct LicenseSheet: View {
    @Environment(EmulatorStore.self) private var store
    let plan: InstallPlan
    @State private var selected = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Download from Google")
                .font(.title3.weight(.semibold))

            VStack(alignment: .leading, spacing: 4) {
                ForEach(plan.items) { item in
                    HStack {
                        Text("\(item.name) \(item.version)")
                        Spacer()
                        Text(item.size.formatted(.byteCount(style: .file)))
                            .foregroundStyle(.secondary)
                    }
                }
                Divider()
                HStack {
                    Text("Total download").fontWeight(.medium)
                    Spacer()
                    Text(plan.totalSize.formatted(.byteCount(style: .file)))
                }
            }
            .font(.callout)

            Text("These packages are provided by Google under the licenses below. Read them before accepting.")
                .font(.callout)
                .foregroundStyle(.secondary)

            Picker("License", selection: $selected) {
                ForEach(Array(plan.licenses.enumerated()), id: \.offset) { index, license in
                    Text(license.id).tag(index)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            ScrollView {
                Text(plan.licenses[selected].text)
                    .font(.system(.footnote, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
            .frame(height: 260)
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { store.dismissPlan() }
                    .keyboardShortcut(.cancelAction)
                Button("Accept and Install") { store.install() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(22)
        .frame(width: 560)
    }
}
