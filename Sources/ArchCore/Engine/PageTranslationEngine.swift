import Foundation
import NaturalLanguage
@preconcurrency import Translation

public struct TranslationLanguageOption: Identifiable, Hashable, Sendable {
    public let code: String
    public let displayName: String

    public var id: String { code }

    public var localeLanguage: Locale.Language {
        Locale.Language(identifier: code)
    }

    public static let supportedTargets: [TranslationLanguageOption] = [
        TranslationLanguageOption(code: "ja", displayName: "Japanese (日本語)"),
        TranslationLanguageOption(code: "en", displayName: "English"),
        TranslationLanguageOption(code: "zh-Hans", displayName: "Chinese (Simplified)"),
        TranslationLanguageOption(code: "zh-Hant", displayName: "Chinese (Traditional)"),
        TranslationLanguageOption(code: "ko", displayName: "Korean (한국어)"),
        TranslationLanguageOption(code: "fr", displayName: "French"),
        TranslationLanguageOption(code: "de", displayName: "German"),
        TranslationLanguageOption(code: "es", displayName: "Spanish"),
        TranslationLanguageOption(code: "it", displayName: "Italian"),
        TranslationLanguageOption(code: "pt", displayName: "Portuguese")
    ]
}

public struct ExtractedTextSegment: Codable, Hashable, Sendable {
    public let id: String
    public let text: String

    public init(id: String, text: String) {
        self.id = id
        self.text = text
    }
}

public enum PageTranslationStatus: Equatable, Sendable {
    case idle
    case extracting
    case translating(completed: Int, total: Int, sourceCode: String, targetCode: String)
    case translated(sourceCode: String, targetCode: String, count: Int)
    case failed(String)
}

public enum PageTranslationEngine {
    /// Lightweight JS snippet to sample visible text on page load for fast on-device language detection.
    public static let sampleTextForDetectionJS: String = """
    (function() {
        const root = document.body;
        if (!root) return '';
        const text = (document.title ? document.title + '\\n' : '') + (root.innerText || '');
        return text.trim().slice(0, 1200);
    })();
    """

    /// On-device language detection from a raw text sample.
    public static func detectLanguageCode(fromText sample: String) -> String? {
        let trimmed = sample.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 24 else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(trimmed)
        guard let dominant = recognizer.dominantLanguage else { return nil }
        let hypotheses = recognizer.languageHypotheses(withMaximum: 2)
        if let confidence = hypotheses[dominant], confidence < 0.45 {
            return nil
        }
        return normalizeLanguageCode(dominant.rawValue)
    }

    /// Extracts visible leaf text nodes from the page DOM while skipping code, scripts, styles, and inputs.
    /// Stores original text references in `window.__archTranslationNodes` so `restoreOriginalJS` can revert instantly.
    public static let extractSegmentsJS: String = """
    (function() {
        const SKIP_TAGS = new Set([
            'SCRIPT', 'STYLE', 'NOSCRIPT', 'CODE', 'PRE', 'KBD', 'SAMP', 'VAR',
            'TEXTAREA', 'INPUT', 'SELECT', 'OPTION', 'SVG', 'MATH', 'CANVAS', 'IFRAME'
        ]);

        // If already extracted before, restore originals first so re-translation always starts from source text
        if (window.__archTranslationNodes && Array.isArray(window.__archTranslationNodes)) {
            for (const entry of window.__archTranslationNodes) {
                if (entry.node && entry.node.isConnected) {
                    entry.node.nodeValue = entry.original;
                }
            }
        }

        const root = document.body || document.documentElement;
        if (!root) return '[]';

        const entries = [];
        const segments = [];
        const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, {
            acceptNode(node) {
                const parent = node.parentElement;
                if (!parent) return NodeFilter.FILTER_REJECT;
                if (parent.closest('#arch-overlay-scrollbar-host')) return NodeFilter.FILTER_REJECT;
                if (parent.isContentEditable) return NodeFilter.FILTER_REJECT;
                let el = parent;
                while (el && el !== document.body) {
                    if (SKIP_TAGS.has(el.tagName)) return NodeFilter.FILTER_REJECT;
                    if (el.getAttribute && el.getAttribute('translate') === 'no') return NodeFilter.FILTER_REJECT;
                    el = el.parentElement;
                }
                const raw = node.nodeValue || '';
                const trimmed = raw.trim();
                if (trimmed.length < 2) return NodeFilter.FILTER_REJECT;
                // Skip pure numbers, punctuation, or URLs
                if (/^[\\d\\s.,:%$€¥£+\\-\\/()\\[\\]!?@#&*=|~^_'"<>]+$/.test(trimmed)) {
                    return NodeFilter.FILTER_REJECT;
                }
                if (/^https?:\\/\\//i.test(trimmed)) {
                    return NodeFilter.FILTER_REJECT;
                }
                const style = window.getComputedStyle(parent);
                if (style && (style.display === 'none' || style.visibility === 'hidden')) {
                    return NodeFilter.FILTER_REJECT;
                }
                return NodeFilter.FILTER_ACCEPT;
            }
        });

        const MAX_NODES = 1200;
        let node;
        let idx = 0;
        while ((node = walker.nextNode()) && idx < MAX_NODES) {
            const original = node.nodeValue || '';
            const trimmed = original.trim();
            const leadingMatch = original.match(/^\\s*/);
            const trailingMatch = original.match(/\\s*$/);
            const id = String(idx);
            entries.push({
                id,
                node,
                original,
                leading: leadingMatch ? leadingMatch[0] : '',
                trailing: trailingMatch ? trailingMatch[0] : ''
            });
            segments.push({ id, text: trimmed });
            idx++;
        }

        window.__archTranslationNodes = entries;
        return JSON.stringify(segments);
    })();
    """

    /// Patches translated text back into the corresponding DOM text nodes while preserving whitespace.
    public static func applyTranslationsJS(_ pairs: [(id: String, translated: String)]) -> String {
        var dict: [String: String] = [:]
        dict.reserveCapacity(pairs.count)
        for pair in pairs {
            dict[pair.id] = pair.translated
        }
        guard let data = try? JSONEncoder().encode(dict),
              let json = String(data: data, encoding: .utf8) else {
            return ""
        }
        return """
        (function() {
            const map = \(json);
            const entries = window.__archTranslationNodes;
            if (!Array.isArray(entries)) return 0;
            let applied = 0;
            for (const entry of entries) {
                if (Object.prototype.hasOwnProperty.call(map, entry.id) && entry.node && entry.node.isConnected) {
                    entry.node.nodeValue = entry.leading + map[entry.id] + entry.trailing;
                    applied++;
                }
            }
            return applied;
        })();
        """
    }

    /// Restores every translated DOM node back to its exact original text instantly (no reload required).
    public static let restoreOriginalJS: String = """
    (function() {
        const entries = window.__archTranslationNodes;
        if (!Array.isArray(entries)) return 0;
        let restored = 0;
        for (const entry of entries) {
            if (entry.node && entry.node.isConnected) {
                entry.node.nodeValue = entry.original;
                restored++;
            }
        }
        return restored;
    })();
    """

    /// On-device language detection using Apple's NaturalLanguage framework.
    public static func detectLanguageCode(from segments: [ExtractedTextSegment]) -> String {
        let sample = segments
            .prefix(40)
            .map(\.text)
            .joined(separator: "\n")
        guard !sample.isEmpty else { return "en" }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        guard let dominant = recognizer.dominantLanguage else {
            return "en"
        }
        return normalizeLanguageCode(dominant.rawValue)
    }

    public static func normalizeLanguageCode(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower.hasPrefix("zh-hans") || lower == "zh" { return "zh-Hans" }
        if lower.hasPrefix("zh-hant") { return "zh-Hant" }
        if let dash = lower.firstIndex(of: "-") {
            return String(lower[..<dash])
        }
        return lower
    }

    public static func languageDisplayName(for code: String) -> String {
        if let match = TranslationLanguageOption.supportedTargets.first(where: { $0.code.lowercased() == code.lowercased() }) {
            return match.displayName
        }
        return Locale.current.localizedString(forLanguageCode: code) ?? code.uppercased()
    }

    public struct TranslatedSegment: Sendable {
        public let id: String
        public let translated: String
    }

    public static func translateChunk(
        _ segments: [ExtractedTextSegment],
        using session: TranslationSession
    ) async throws -> [TranslatedSegment] {
        let requests = segments.map {
            TranslationSession.Request(sourceText: $0.text, clientIdentifier: $0.id)
        }
        let responses = try await session.translations(from: requests)
        return responses.compactMap { resp in
            guard let cid = resp.clientIdentifier else { return nil }
            return TranslatedSegment(id: cid, translated: resp.targetText)
        }
    }
}
