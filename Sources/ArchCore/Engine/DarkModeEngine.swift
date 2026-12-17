import Foundation

public enum DarkModeEngine {
    public static let styleElementID = "arch-dark-reader-style"

    public static func buildCSS(for config: DarkModeSiteConfig) -> String {
        guard config.activation != .off else { return "" }

        let brightness = String(format: "%.2f", max(0.5, min(1.5, config.brightness / 100.0)))
        let contrast = String(format: "%.2f", max(0.5, min(1.5, config.contrast / 100.0)))
        let sepia = String(format: "%.2f", max(0.0, min(1.0, config.sepia / 100.0)))
        let grayscale = String(format: "%.2f", max(0.0, min(1.0, config.grayscale / 100.0)))

        let rootFilter: String
        let rootBackground: String
        let mediaRule: String

        switch config.strategy {
        case .dynamic:
            // Soft dark-reader inspired inversion: avoids harsh pitch-black while keeping hue natural
            let adjustedBrightness = String(format: "%.2f", max(0.45, min(1.45, (config.brightness / 100.0) * 0.94)))
            rootFilter = "invert(0.92) hue-rotate(180deg) brightness(\(adjustedBrightness)) contrast(\(contrast)) sepia(\(sepia)) grayscale(\(grayscale))"
            rootBackground = "#f2f2f4"
            mediaRule = """
            img,
            picture,
            video,
            canvas,
            embed,
            object,
            iframe,
            svg image,
            [style*="background-image"] {
                filter: invert(1) hue-rotate(180deg) brightness(0.95) !important;
            }
            img img,
            [style*="background-image"] img,
            [style*="background-image"] [style*="background-image"] {
                filter: none !important;
            }
            """
        case .filter:
            rootFilter = "invert(1) hue-rotate(180deg) brightness(\(brightness)) contrast(\(contrast)) sepia(\(sepia)) grayscale(\(grayscale))"
            rootBackground = "#ffffff"
            mediaRule = """
            img,
            picture,
            video,
            canvas,
            iframe {
                filter: invert(1) hue-rotate(180deg) !important;
            }
            """
        }

        let extraCSS = config.customCSS.trimmingCharacters(in: .whitespacesAndNewlines)

        let rawRules = """
        html {
            background-color: \(rootBackground) !important;
            filter: \(rootFilter) !important;
            color-scheme: dark !important;
            min-height: 100% !important;
        }
        body {
            background-color: transparent !important;
        }
        \(mediaRule)
        \(extraCSS)
        """

        switch config.activation {
        case .off:
            return ""
        case .on:
            return rawRules
        case .auto:
            // Native WebKit CSS media query: zero JS overhead, zero flicker,
            // and reacts instantaneously whenever macOS switches Light <-> Dark Mode.
            return """
            @media (prefers-color-scheme: dark) {
            \(rawRules)
            }
            """
        }
    }

    /// Generates JS that applies or removes Dark Mode immediately on the current document.
    public static func liveUpdateScript(for config: DarkModeSiteConfig) -> String {
        let css = buildCSS(for: config)
        let encodedCSS = encodeJSString(css)

        return """
        (function() {
            const id = '\(styleElementID)';
            let el = document.getElementById(id);
            const css = \(encodedCSS);
            if (!css) {
                if (el) el.remove();
                return;
            }
            if (!el) {
                el = document.createElement('style');
                el.id = id;
                el.type = 'text/css';
                const target = document.head || document.documentElement;
                if (target) target.appendChild(el);
            }
            if (el && el.textContent !== css) {
                el.textContent = css;
            }
        })();
        """
    }

    /// Generates a document-start user script that inspects window.location.hostname
    /// and injects the effective global or per-site dark mode configuration immediately to prevent white flashes.
    public static func documentStartScript(settings: DarkModeSettings) -> String {
        let globalCSS = buildCSS(for: settings.global)
        var overrideCSSMap: [String: String] = [:]
        for (domain, config) in settings.siteOverrides {
            overrideCSSMap[domain.lowercased()] = buildCSS(for: config)
        }

        let encodedGlobal = encodeJSString(globalCSS)
        let encodedOverrides = encodeJSONDictionary(overrideCSSMap)

        return """
        (function() {
            const id = '\(styleElementID)';
            const globalCSS = \(encodedGlobal);
            const overrides = \(encodedOverrides);
            const host = (window.location.hostname || '').toLowerCase().replace(/^www\\./, '');
            const css = Object.prototype.hasOwnProperty.call(overrides, host) ? overrides[host] : globalCSS;

            function apply() {
                let el = document.getElementById(id);
                if (!css) {
                    if (el) el.remove();
                    return;
                }
                if (!el) {
                    el = document.createElement('style');
                    el.id = id;
                    el.type = 'text/css';
                    const target = document.head || document.documentElement;
                    if (target) target.appendChild(el);
                }
                if (el && el.textContent !== css) {
                    el.textContent = css;
                }
            }

            apply();
            if (!document.head) {
                document.addEventListener('DOMContentLoaded', apply, { once: true });
            }
        })();
        """
    }

    private static func encodeJSString(_ value: String) -> String {
        guard let data = try? JSONEncoder().encode(value),
              let str = String(data: data, encoding: .utf8) else {
            return "\"\""
        }
        return str
    }

    private static func encodeJSONDictionary(_ value: [String: String]) -> String {
        guard let data = try? JSONEncoder().encode(value),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }
}
