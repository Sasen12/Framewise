import AVFoundation
import AppKit
import FramewiseCore
import Observation
import SwiftUI

/// Keeps the media pool and timeline from opening a 4K decoder for every visible
/// thumbnail at once. This is shared across all thumbnail consumers and avoids
/// a burst of decoders competing with the live program monitor on 16 GB Macs.
private actor ThumbnailDecodeLimiter {
    static let shared = ThumbnailDecodeLimiter()

    private let maximumConcurrentDecodes = 2
    private var activeDecodes = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func acquire() async {
        guard activeDecodes >= maximumConcurrentDecodes else {
            activeDecodes += 1
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    func release() {
        if waiters.isEmpty {
            activeDecodes = max(0, activeDecodes - 1)
        } else {
            waiters.removeFirst().resume()
        }
    }
}

@MainActor
@Observable
final class TimelineThumbnailRepository {
    static let shared = TimelineThumbnailRepository()

    private(set) var revision = 0

    @ObservationIgnored private let imageCache = NSCache<NSString, NSImage>()
    @ObservationIgnored private var pendingKeys = Set<String>()
    @ObservationIgnored private var failedThumbnailKeys = Set<String>()
    @ObservationIgnored private var generationsByPath: [String: UInt64] = [:]
    @ObservationIgnored private var trackedKeysByPath: [String: Set<String>] = [:]

    private init() {
        imageCache.totalCostLimit = 64 * 1_024 * 1_024
        imageCache.countLimit = 900
    }

    func image(for path: String, at seconds: Double) -> NSImage? {
        imageCache.object(forKey: cacheKey(path: path, seconds: seconds) as NSString)
    }

    func thumbnailFailed(for path: String, at seconds: Double) -> Bool {
        failedThumbnailKeys.contains(cacheKey(path: path, seconds: seconds))
    }

    func isLoading(path: String, at seconds: Double) -> Bool {
        pendingKeys.contains(cacheKey(path: path, seconds: seconds))
    }

    func retry(path: String, at seconds: Double) async {
        let key = cacheKey(path: path, seconds: seconds)
        failedThumbnailKeys.remove(key)
        trackedKeysByPath[path]?.remove(key)
        if trackedKeysByPath[path]?.isEmpty == true {
            trackedKeysByPath.removeValue(forKey: path)
        }
        revision &+= 1
        await load(path: path, at: [seconds])
    }

    func invalidate(path: String) {
        generationsByPath[path, default: 0] &+= 1
        for key in trackedKeysByPath.removeValue(forKey: path) ?? [] {
            imageCache.removeObject(forKey: key as NSString)
            pendingKeys.remove(key)
            failedThumbnailKeys.remove(key)
        }
        revision &+= 1
    }

    func load(path: String, at times: [Double]) async {
        guard FileManager.default.fileExists(atPath: path), !times.isEmpty else { return }
        let generation = generationsByPath[path, default: 0]
        let requests = times.compactMap { seconds -> TimelineThumbnailRequest? in
            let key = cacheKey(path: path, seconds: seconds)
            guard imageCache.object(forKey: key as NSString) == nil,
                  !failedThumbnailKeys.contains(key),
                  pendingKeys.insert(key).inserted else { return nil }
            trackedKeysByPath[path, default: []].insert(key)
            return TimelineThumbnailRequest(key: key, seconds: seconds)
        }
        guard !requests.isEmpty else { return }
        revision &+= 1
        defer {
            if generationsByPath[path, default: 0] == generation {
                requests.forEach { pendingKeys.remove($0.key) }
                revision &+= 1
            }
        }

        let worker = Task.detached(priority: .utility) {
            await ThumbnailDecodeLimiter.shared.acquire()
            let asset = AVURLAsset(url: URL(fileURLWithPath: path))
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 160, height: 90)

            var frames: [TimelineThumbnailFrame] = []
            var failedKeys: [String] = []
            for request in requests {
                let time = CMTime(value: Int64((request.seconds * 600).rounded()), timescale: 600)
                do {
                    let result = try await generator.image(at: time)
                    frames.append(TimelineThumbnailFrame(key: request.key, image: result.image))
                } catch {
                    failedKeys.append(request.key)
                }
            }
            await ThumbnailDecodeLimiter.shared.release()
            return TimelineThumbnailLoadResult(frames: frames, failedKeys: failedKeys)
        }
        // This repository is shared by the media pool and timeline. A SwiftUI
        // cell can disappear while another visible cell still needs the same
        // frame, so view-task cancellation must not cancel the shared decode or
        // leave every consumer with a cached failure.
        let result = await worker.value

        // A relink can make an unchanged path readable. Ignore decodes that began
        // before invalidation so stale failures cannot poison the newly loaded source.
        guard generationsByPath[path, default: 0] == generation else { return }

        for frame in result.frames {
            let image = NSImage(cgImage: frame.image, size: NSSize(width: frame.image.width, height: frame.image.height))
            let cost = frame.image.width * frame.image.height * 4
            imageCache.setObject(image, forKey: frame.key as NSString, cost: cost)
            // Successful frames are generation-keyed in NSCache. Only failed
            // keys need explicit tracking so relink can clear retry suppression.
            trackedKeysByPath[path]?.remove(frame.key)
        }
        result.failedKeys.forEach { failedThumbnailKeys.insert($0) }
        if trackedKeysByPath[path]?.isEmpty == true {
            trackedKeysByPath.removeValue(forKey: path)
        }
    }

    private func cacheKey(path: String, seconds: Double) -> String {
        "\(path)|\(generationsByPath[path, default: 0])|\(Int64((seconds * 600).rounded()))"
    }
}

private struct TimelineThumbnailRequest: Sendable {
    let key: String
    let seconds: Double
}

private struct TimelineThumbnailFrame: @unchecked Sendable {
    let key: String
    let image: CGImage
}

private struct TimelineThumbnailLoadResult: @unchecked Sendable {
    let frames: [TimelineThumbnailFrame]
    let failedKeys: [String]
}

@MainActor
struct TimelineFilmstrip: View {
    let asset: MediaAsset
    let sourceIn: Double
    let duration: Double
    let width: Double
    /// Source media is never opened by a background timeline view unless the
    /// project coordinator has restored or the user has just granted access.
    var canReadMedia = false
    var tileWidth: Double = 48

    @State private var thumbnails = TimelineThumbnailRepository.shared

    // A denser filmstrip makes long timeline clips readable at a glance. The
    // shared thumbnail cache and decoder limiter bound the additional work.
    private var tileCount: Int { max(1, min(32, Int(width / max(1, tileWidth)))) }

    private var sampleTimes: [Double] {
        guard asset.duration.seconds > 0 else { return [] }
        return (0..<tileCount).map { index in
            let fraction = (Double(index) + 0.5) / Double(tileCount)
            let sample = sourceIn + duration * fraction
            return min(max(0, asset.duration.seconds - 1.0 / 600.0), sample)
        }
    }

    private var requestID: String {
        "\(asset.path)|\(sourceIn)|\(duration)|\(tileCount)|\(canReadMedia)"
    }

    var body: some View {
        let _ = thumbnails.revision
        HStack(spacing: 1) {
            ForEach(Array(sampleTimes.enumerated()), id: \.offset) { _, seconds in
                if let image = thumbnails.image(for: asset.path, at: seconds) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                } else {
                    Rectangle().fill(.white.opacity(0.09))
                }
            }
        }
        .clipped()
        .accessibilityHidden(true)
        .task(id: requestID) {
            guard canReadMedia else { return }
            let firstSamples = Array(sampleTimes.prefix(2))
            await thumbnails.load(path: asset.path, at: firstSamples)
            guard !Task.isCancelled else { return }
            let remainingSamples = Array(sampleTimes.dropFirst(firstSamples.count))
            if !remainingSamples.isEmpty {
                await thumbnails.load(path: asset.path, at: remainingSamples)
            }
        }
    }
}
