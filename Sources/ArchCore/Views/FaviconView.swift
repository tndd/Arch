import AppKit
import CoreGraphics
import Foundation
import SwiftUI

/// Processes favicons to match Arc's crisp appearance on dark & light Space themes:
/// 1. Strips unwanted solid white square backgrounds (such as Google Favicon API's opaque mattes).
/// 2. Converts monochrome dark-on-white icons (e.g. GitHub) into clean antialiased white glyphs on dark backgrounds.
/// 3. Lifts dark transparent monochrome glyphs (e.g. X, Vercel, OpenAI) to white on dark backgrounds so they never disappear.
/// 4. Preserves colorful brand icons (e.g. YouTube, Google, Gmail) while cleanly removing outer white square borders via edge flood-fill.
public enum FaviconImageProcessor {
    public static func adapt(_ image: NSImage, isDarkBackground: Bool) -> NSImage {
        let targetDim = 64
        guard let rgba = renderToRGBA(image: image, width: targetDim, height: targetDim) else {
            return image
        }

        var pixels = rgba
        let total = targetDim * targetDim

        // Check corner pixels to detect an opaque white square background matte
        let cornerCoords = [
            (0, 0), (1, 1),
            (targetDim - 1, 0), (targetDim - 2, 1),
            (0, targetDim - 1), (1, targetDim - 2),
            (targetDim - 1, targetDim - 1), (targetDim - 2, targetDim - 2)
        ]

        var whiteOpaqueCorners = 0
        var transparentCorners = 0
        for (x, y) in cornerCoords {
            let idx = (y * targetDim + x) * 4
            let r = Int(pixels[idx])
            let g = Int(pixels[idx + 1])
            let b = Int(pixels[idx + 2])
            let a = Int(pixels[idx + 3])
            if a < 30 {
                transparentCorners += 1
            } else if a > 235 && r > 235 && g > 235 && b > 235 {
                whiteOpaqueCorners += 1
            }
        }

        let hasWhiteMatte = whiteOpaqueCorners >= 6

        // Compute saturation and luminance statistics over non-background pixels
        var satSum: Double = 0
        var lumSum: Double = 0
        var sampleCount: Double = 0

        for i in 0..<total {
            let idx = i * 4
            let r = Double(pixels[idx])
            let g = Double(pixels[idx + 1])
            let b = Double(pixels[idx + 2])
            let a = Double(pixels[idx + 3])
            if a < 40 { continue }

            let maxC = max(r, max(g, b))
            let minC = min(r, min(g, b))
            if hasWhiteMatte && minC > 235 { continue }

            let sat = maxC > 0 ? (maxC - minC) / maxC : 0
            let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
            satSum += sat
            lumSum += lum
            sampleCount += 1
        }

        let avgSat = sampleCount > 0 ? satSum / sampleCount : 0
        let avgLum = sampleCount > 0 ? lumSum / sampleCount : 128
        let isMonochrome = avgSat < 0.14

        if hasWhiteMatte && isMonochrome {
            // Case 1: Monochrome icon on opaque white square (e.g. GitHub PNG from S2 API)
            // Turn white background into pure transparency and render glyph cleanly for current theme
            let glyphR: UInt8 = isDarkBackground ? 248 : 28
            let glyphG: UInt8 = isDarkBackground ? 248 : 28
            let glyphB: UInt8 = isDarkBackground ? 252 : 32

            for i in 0..<total {
                let idx = i * 4
                let r = Double(pixels[idx])
                let g = Double(pixels[idx + 1])
                let b = Double(pixels[idx + 2])
                let a = Double(pixels[idx + 3]) / 255.0
                let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
                let darkness = max(0.0, min(1.0, (246.0 - lum) / 210.0))
                let outAlpha = UInt8(max(0, min(255, Int((darkness * a * 255.0).rounded()))))
                pixels[idx] = glyphR
                pixels[idx + 1] = glyphG
                pixels[idx + 2] = glyphB
                pixels[idx + 3] = outAlpha
            }
            return makeNSImage(fromRGBA: pixels, width: targetDim, height: targetDim) ?? image
        }

        if hasWhiteMatte && !isMonochrome {
            // Case 2: Colorful icon with opaque white square border (e.g. YouTube/Google with white matte)
            // Flood-fill ONLY the outer connected white pixels so interior white details stay intact!
            stripOuterWhiteBackground(pixels: &pixels, width: targetDim, height: targetDim)
            return makeNSImage(fromRGBA: pixels, width: targetDim, height: targetDim) ?? image
        }

        if transparentCorners >= 4 && isMonochrome && isDarkBackground && avgLum < 95 {
            // Case 3: Already transparent monochrome dark glyph (e.g. X, GitHub SVG, Vercel, OpenAI)
            // Lift dark glyph to crisp white on dark Space backgrounds
            for i in 0..<total {
                let idx = i * 4
                let a = pixels[idx + 3]
                if a > 0 {
                    pixels[idx] = 246
                    pixels[idx + 1] = 246
                    pixels[idx + 2] = 250
                }
            }
            return makeNSImage(fromRGBA: pixels, width: targetDim, height: targetDim) ?? image
        }

        return image
    }

    private static func stripOuterWhiteBackground(pixels: inout [UInt8], width: Int, height: Int) {
        let total = width * height
        var visited = [Bool](repeating: false, count: total)
        var queue = [Int]()
        queue.reserveCapacity(total / 2)

        func isNearWhite(_ pIdx: Int) -> Bool {
            let idx = pIdx * 4
            let r = Int(pixels[idx])
            let g = Int(pixels[idx + 1])
            let b = Int(pixels[idx + 2])
            let a = Int(pixels[idx + 3])
            if a < 20 { return true }
            return r > 236 && g > 236 && b > 236 && abs(r - g) < 12 && abs(g - b) < 12
        }

        // Seed queue with border pixels that are near-white
        for x in 0..<width {
            let top = x
            let bottom = (height - 1) * width + x
            if !visited[top] && isNearWhite(top) {
                visited[top] = true
                queue.append(top)
            }
            if !visited[bottom] && isNearWhite(bottom) {
                visited[bottom] = true
                queue.append(bottom)
            }
        }
        for y in 0..<height {
            let left = y * width
            let right = y * width + (width - 1)
            if !visited[left] && isNearWhite(left) {
                visited[left] = true
                queue.append(left)
            }
            if !visited[right] && isNearWhite(right) {
                visited[right] = true
                queue.append(right)
            }
        }

        var head = 0
        while head < queue.count {
            let current = queue[head]
            head += 1

            let idx = current * 4
            pixels[idx + 3] = 0

            let x = current % width
            let y = current / width

            if x > 0 {
                let n = current - 1
                if !visited[n] && isNearWhite(n) {
                    visited[n] = true
                    queue.append(n)
                }
            }
            if x + 1 < width {
                let n = current + 1
                if !visited[n] && isNearWhite(n) {
                    visited[n] = true
                    queue.append(n)
                }
            }
            if y > 0 {
                let n = current - width
                if !visited[n] && isNearWhite(n) {
                    visited[n] = true
                    queue.append(n)
                }
            }
            if y + 1 < height {
                let n = current + width
                if !visited[n] && isNearWhite(n) {
                    visited[n] = true
                    queue.append(n)
                }
            }
        }

        // Soften 1px bright fringe touching newly cleared pixels
        for y in 1..<(height - 1) {
            for x in 1..<(width - 1) {
                let p = y * width + x
                if visited[p] { continue }
                let touchesCleared = visited[p - 1] || visited[p + 1] || visited[p - width] || visited[p + width]
                if touchesCleared {
                    let idx = p * 4
                    let r = Double(pixels[idx])
                    let g = Double(pixels[idx + 1])
                    let b = Double(pixels[idx + 2])
                    let minC = min(r, min(g, b))
                    let maxC = max(r, max(g, b))
                    // If the edge pixel is very pale gray/white fringe, fade its alpha smoothly
                    if minC > 205 && (maxC - minC) < 22 {
                        let factor = max(0.0, (245.0 - minC) / 40.0)
                        pixels[idx + 3] = UInt8(max(0, min(255, Int(Double(pixels[idx + 3]) * factor))))
                    }
                }
            }
        }
    }

    private static func renderToRGBA(image: NSImage, width: Int, height: Int) -> [UInt8]? {
        var rect = CGRect(x: 0, y: 0, width: width, height: height)
        guard let cgImage = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
            return nil
        }

        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &buffer,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        ctx.interpolationQuality = .high
        ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        // Unpremultiply so color channels are accurate for luminance/saturation checks
        for i in 0..<(width * height) {
            let idx = i * 4
            let a = Int(buffer[idx + 3])
            if a > 0 && a < 255 {
                buffer[idx] = UInt8(min(255, (Int(buffer[idx]) * 255) / a))
                buffer[idx + 1] = UInt8(min(255, (Int(buffer[idx + 1]) * 255) / a))
                buffer[idx + 2] = UInt8(min(255, (Int(buffer[idx + 2]) * 255) / a))
            }
        }
        return buffer
    }

    private static func makeNSImage(fromRGBA rgba: [UInt8], width: Int, height: Int) -> NSImage? {
        // Premultiply alpha for CGImage
        var premul = rgba
        for i in 0..<(width * height) {
            let idx = i * 4
            let a = Int(premul[idx + 3])
            if a < 255 {
                premul[idx] = UInt8((Int(premul[idx]) * a) / 255)
                premul[idx + 1] = UInt8((Int(premul[idx + 1]) * a) / 255)
                premul[idx + 2] = UInt8((Int(premul[idx + 2]) * a) / 255)
            }
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let provider = CGDataProvider(data: Data(premul) as CFData),
              let cgImage = CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
              ) else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: NSSize(width: width, height: height))
    }
}

@MainActor
public final class FaviconCache {
    public static let shared = FaviconCache()

    private struct CacheKey: Hashable {
        let host: String
        let isDark: Bool
    }

    private var rawImages: [String: NSImage] = [:]
    private var adaptedImages: [CacheKey: NSImage] = [:]
    private var inFlight: [String: Task<NSImage?, Never>] = [:]

    private init() {}

    public func cachedImage(forHost host: String, isDarkBackground: Bool) -> NSImage? {
        let key = CacheKey(host: host.lowercased(), isDark: isDarkBackground)
        if let adapted = adaptedImages[key] {
            return adapted
        }
        if let raw = rawImages[host.lowercased()] {
            let processed = FaviconImageProcessor.adapt(raw, isDarkBackground: isDarkBackground)
            adaptedImages[key] = processed
            return processed
        }
        return nil
    }

    public func loadImage(forHost rawHost: String, isDarkBackground: Bool) async -> NSImage? {
        let host = rawHost.lowercased()
        if let cached = cachedImage(forHost: host, isDarkBackground: isDarkBackground) {
            return cached
        }

        if host.isEmpty || host == "localhost" || host.hasPrefix("127.") || host.hasPrefix("0.") {
            return nil
        }

        let raw: NSImage?
        if let existingTask = inFlight[host] {
            raw = await existingTask.value
        } else {
            let task = Task<NSImage?, Never> {
                guard let encodedHost = host.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
                    return nil
                }
                // Try high-res Google S2 first (crisp 128px PNG); fallback to DuckDuckGo IP3 ICO
                let candidateURLs = [
                    "https://www.google.com/s2/favicons?sz=128&domain=\(encodedHost)",
                    "https://icons.duckduckgo.com/ip3/\(encodedHost).ico"
                ]
                for urlString in candidateURLs {
                    guard let url = URL(string: urlString) else { continue }
                    var request = URLRequest(url: url)
                    request.timeoutInterval = 8
                    if let (data, response) = try? await URLSession.shared.data(for: request),
                       let http = response as? HTTPURLResponse,
                       (200...299).contains(http.statusCode),
                       let image = NSImage(data: data),
                       image.size.width > 1 {
                        return image
                    }
                }
                return nil
            }
            inFlight[host] = task
            raw = await task.value
            inFlight[host] = nil
            if let raw {
                rawImages[host] = raw
            }
        }

        guard let raw else { return nil }
        let processed = FaviconImageProcessor.adapt(raw, isDarkBackground: isDarkBackground)
        adaptedImages[CacheKey(host: host, isDark: isDarkBackground)] = processed
        return processed
    }
}

public struct FaviconView: View {
    public let host: String?
    public let fallbackText: String
    public let size: CGFloat
    public let isDarkBackground: Bool

    @State private var image: NSImage?

    public init(host: String?, fallbackText: String, size: CGFloat = 15, isDarkBackground: Bool = true) {
        self.host = host
        self.fallbackText = fallbackText
        self.size = size
        self.isDarkBackground = isDarkBackground
    }

    private struct LoadKey: Hashable {
        let host: String?
        let isDark: Bool
    }

    public var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: size, height: size)
            } else {
                Text(String(fallbackText.prefix(1)).uppercased())
                    .font(.system(size: max(9, size * 0.62), weight: .semibold, design: .rounded))
                    .frame(width: size, height: size)
                    .background(.primary.opacity(0.14), in: RoundedRectangle(cornerRadius: size * 0.26))
            }
        }
        .task(id: LoadKey(host: host, isDark: isDarkBackground)) {
            guard let host, !host.isEmpty else {
                image = nil
                return
            }
            if let cached = FaviconCache.shared.cachedImage(forHost: host, isDarkBackground: isDarkBackground) {
                image = cached
            } else {
                image = await FaviconCache.shared.loadImage(forHost: host, isDarkBackground: isDarkBackground)
            }
        }
    }
}
