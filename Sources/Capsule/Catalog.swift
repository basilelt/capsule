import Foundation

struct InstallItem: Identifiable {
    let id: String
    let name: String
    let version: String
    let license: String
    let url: URL
    let size: Int64
    let sha1: String
    let unzipInto: URL
}

struct InstallPlan {
    let items: [InstallItem]
    let licenses: [(id: String, text: String)]

    var totalSize: Int64 { items.reduce(0) { $0 + $1.size } }
}

enum Catalog {
    private static let base = URL(string: "https://dl.google.com/android/repository/")!
    private static let imageBase = base.appendingPathComponent("sys-img/\(Paths.imageTag)/")

    static func load() async throws -> InstallPlan {
        async let tools = fetch(base.appendingPathComponent("repository2-3.xml"))
        async let images = fetch(imageBase.appendingPathComponent("sys-img2-3.xml"))
        let (toolsManifest, imagesManifest) = try await (tools, images)

        let fm = FileManager.default
        var items: [InstallItem] = []
        if !fm.isExecutableFile(atPath: Paths.emulator.path) {
            items.append(item(try pick(toolsManifest, path: "emulator", arch: "aarch64"), base: base, into: Paths.sdk))
        }
        if !fm.isExecutableFile(atPath: Paths.adb.path) {
            items.append(item(try pick(toolsManifest, path: "platform-tools", arch: nil), base: base, into: Paths.sdk))
        }
        if !fm.fileExists(atPath: Paths.stockRamdisk.path) {
            items.append(item(try pick(imagesManifest, path: Paths.imagePackage, arch: nil), base: imageBase,
                              into: Paths.sdk.appendingPathComponent(Paths.imageParentRel, isDirectory: true)))
        }

        let allLicenses = toolsManifest.licenses.merging(imagesManifest.licenses) { $1 }
        var seen = Set<String>()
        let licenses = try items.compactMap { item -> (id: String, text: String)? in
            guard seen.insert(item.license).inserted else { return nil }
            guard let text = allLicenses[item.license] else {
                throw CapsuleError("License \(item.license) is missing from Google's catalog")
            }
            return (item.license, text)
        }
        return InstallPlan(items: items, licenses: licenses)
    }

    private static func fetch(_ url: URL) async throws -> ManifestParser {
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw CapsuleError("Could not fetch \(url.lastPathComponent)")
        }
        let delegate = ManifestParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse() else {
            throw CapsuleError("Could not parse \(url.lastPathComponent)")
        }
        return delegate
    }

    private static func pick(_ manifest: ManifestParser, path: String, arch: String?) throws -> (RemotePackage, RemoteArchive) {
        let candidates = manifest.packages
            .filter { $0.path == path && $0.channel == "channel-0" }
            .sorted { $0.version.lexicographicallyPrecedes($1.version) }
        for package in candidates.reversed() {
            let archive = package.archives.first { ($0.hostOS == "macosx") && (arch == nil || $0.hostArch == arch) }
                ?? package.archives.first { $0.hostOS == nil }
            if let archive { return (package, archive) }
        }
        throw CapsuleError("\(path) is not available for this Mac in Google's catalog")
    }

    private static func item(_ pair: (RemotePackage, RemoteArchive), base: URL, into: URL) -> InstallItem {
        let (package, archive) = pair
        return InstallItem(
            id: package.path,
            name: package.displayName,
            version: package.version.map(String.init).joined(separator: "."),
            license: package.license,
            url: base.appendingPathComponent(archive.url),
            size: archive.size,
            sha1: archive.sha1,
            unzipInto: into
        )
    }
}

struct RemoteArchive {
    var size: Int64 = 0
    var sha1 = ""
    var url = ""
    var hostOS: String?
    var hostArch: String?
}

struct RemotePackage {
    let path: String
    var displayName = ""
    var license = ""
    var channel = ""
    var version: [Int] = []
    var archives: [RemoteArchive] = []
}

final class ManifestParser: NSObject, XMLParserDelegate {
    private(set) var licenses: [String: String] = [:]
    private(set) var packages: [RemotePackage] = []

    private var stack: [String] = []
    private var text = ""
    private var package: RemotePackage?
    private var archive: RemoteArchive?
    private var licenseID: String?

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String] = [:]) {
        stack.append(name)
        text = ""
        switch name {
        case "license": licenseID = attributes["id"]
        case "remotePackage": package = RemotePackage(path: attributes["path"] ?? "")
        case "uses-license": package?.license = attributes["ref"] ?? ""
        case "channelRef": package?.channel = attributes["ref"] ?? ""
        case "archive": archive = RemoteArchive()
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let parent = stack.count >= 2 ? stack[stack.count - 2] : ""
        let grandparent = stack.count >= 3 ? stack[stack.count - 3] : ""
        switch name {
        case "license":
            if let licenseID { licenses[licenseID] = value }
            licenseID = nil
        case "display-name": package?.displayName = value
        case "major", "minor", "micro":
            if parent == "revision", grandparent == "remotePackage" { package?.version.append(Int(value) ?? 0) }
        case "size": if parent == "complete" { archive?.size = Int64(value) ?? 0 }
        case "checksum": if parent == "complete" { archive?.sha1 = value.lowercased() }
        case "url": if parent == "complete" { archive?.url = value }
        case "host-os": archive?.hostOS = value
        case "host-arch": archive?.hostArch = value
        case "archive":
            if let archive { package?.archives.append(archive) }
            archive = nil
        case "remotePackage":
            if let package { packages.append(package) }
            package = nil
        default: break
        }
        stack.removeLast()
        text = ""
    }
}
