import AppKit
import CoreServices
import CryptoKit
import SwiftUI

struct MarkdownUpdateFeed {
    static let latest = URL(string: "https://api.github.com/repos/jinhuyk/markdowner/releases/latest")!

    struct Release: Decodable {
        struct Asset: Decodable {
            let name: String
            let browserDownloadUrl: URL
            let digest: String?
            let size: Int
        }

        let tagName: String
        let draft: Bool
        let prerelease: Bool
        let assets: [Asset]

        func newerAsset(than installedVersion: String) throws -> Asset? {
            guard !draft, !prerelease else { return nil }
            guard let installed = Self.numbers(installedVersion),
                  tagName.hasPrefix("v"), let offered = Self.numbers(String(tagName.dropFirst())) else {
                throw UpdateError.invalidRelease
            }
            guard installed.lexicographicallyPrecedes(offered) else { return nil }

            let name = "markdowner-\(tagName.dropFirst())-universal.dmg"
            let expectedURL = "https://github.com/jinhuyk/markdowner/releases/download/\(tagName)/\(name)"
            guard let asset = assets.first(where: { $0.name == name }),
                  asset.browserDownloadUrl.absoluteString == expectedURL, asset.size > 0,
                  let digest = asset.digest, digest.hasPrefix("sha256:"),
                  digest.utf8.count == 71,
                  digest.dropFirst(7).utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else {
                throw UpdateError.invalidRelease
            }
            return asset
        }

        private static func numbers(_ version: String) -> [Int]? {
            let parts = version.split(separator: ".", omittingEmptySubsequences: false)
            guard (1...3).contains(parts.count),
                  parts.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { (48...57).contains($0) } }) else { return nil }
            let numbers = parts.compactMap { Int($0) }
            guard numbers.count == parts.count else { return nil }
            return numbers + Array(repeating: 0, count: 3 - numbers.count)
        }
    }

    static func fetch() async throws -> Release {
        var request = URLRequest(url: latest, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        try requireSuccess(response)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(Release.self, from: data)
    }

    static func download(_ asset: Release.Asset) async throws -> URL {
        let (temporary, response) = try await URLSession.shared.download(from: asset.browserDownloadUrl)
        let files = FileManager.default
        defer { try? files.removeItem(at: temporary) }
        try requireSuccess(response)
        try verify(temporary, asset: asset)

        let folder = files.temporaryDirectory.appendingPathComponent("markdowner-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: folder, withIntermediateDirectories: false)
        var destination = folder.appendingPathComponent(asset.name)
        do {
            try files.moveItem(at: temporary, to: destination)
            var properties = URLResourceValues()
            properties.quarantineProperties = [
                kLSQuarantineAgentNameKey as String: "markdowner",
                kLSQuarantineTypeKey as String: kLSQuarantineTypeOtherDownload as String,
                kLSQuarantineDataURLKey as String: asset.browserDownloadUrl
            ]
            try destination.setResourceValues(properties)
        } catch {
            try? files.removeItem(at: folder)
            throw error
        }
        return destination
    }

    static func verify(_ file: URL, asset: Release.Asset) throws {
        guard try file.resourceValues(forKeys: [.fileSizeKey]).fileSize == asset.size else {
            throw UpdateError.checksumMismatch
        }
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hash = SHA256()
        while let bytes = try handle.read(upToCount: 1_048_576), !bytes.isEmpty {
            hash.update(data: bytes)
        }
        let digest = hash.finalize().map { String(format: "%02x", Int($0)) }.joined()
        guard asset.digest == "sha256:" + digest else { throw UpdateError.checksumMismatch }
    }

    private static func requireSuccess(_ response: URLResponse) throws {
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.serverUnavailable }
    }
}

private enum UpdateError: LocalizedError {
    case invalidRelease, serverUnavailable, checksumMismatch, couldNotOpen

    var errorDescription: String? {
        switch self {
        case .invalidRelease: "GitHub did not provide a verifiable markdowner installer."
        case .serverUnavailable: "GitHub could not complete the request. Try again later."
        case .checksumMismatch: "The downloaded installer failed verification."
        case .couldNotOpen: "macOS could not open the installer."
        }
    }
}

@MainActor
final class MarkdownUpdateController: ObservableObject {
    @Published private(set) var activity: String?

    func check() {
        guard activity == nil,
              let installed = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String else {
            return
        }
        activity = "Checking for Updates…"
        Task {
            defer { activity = nil }
            do {
                let release = try await MarkdownUpdateFeed.fetch()
                guard let asset = try release.newerAsset(than: installed) else {
                    show("You’re up to date", "markdowner \(installed) is the latest version.")
                    return
                }

                let prompt = NSAlert()
                prompt.messageText = "markdowner \(release.tagName.dropFirst()) is available"
                prompt.informativeText = "You’re using \(installed). Save your work before replacing markdowner in Applications."
                prompt.addButton(withTitle: "Download and Open")
                prompt.addButton(withTitle: "Later")
                guard prompt.runModal() == .alertFirstButtonReturn else { return }
                activity = "Downloading Update…"
                let installer = try await MarkdownUpdateFeed.download(asset)
                guard NSWorkspace.shared.open(installer) else { throw UpdateError.couldNotOpen }
            } catch {
                show("Update could not be completed", error.localizedDescription)
            }
        }
    }

    private func show(_ title: String, _ message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }
}
