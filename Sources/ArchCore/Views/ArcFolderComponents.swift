import AppKit
import SwiftUI

/// Custom vector folder icon matching Arc's vibrant cobalt-blue fill with crisp white outline,
/// supporting both closed and open tilted-flap states.
public struct ArcFolderIconView: View {
    public let isOpen: Bool
    public let size: CGFloat

    public init(isOpen: Bool, size: CGFloat = 16) {
        self.isOpen = isOpen
        self.size = size
    }

    private var fillGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(.sRGB, red: 0.19, green: 0.31, blue: 1.0, opacity: 1.0),
                Color(.sRGB, red: 0.12, green: 0.22, blue: 0.96, opacity: 1.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private var backTabColor: Color {
        Color(.sRGB, red: 0.62, green: 0.69, blue: 0.98, opacity: 0.92)
    }

    public var body: some View {
        Canvas { context, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let lineWidth = max(1.15, size * 0.085)
            let inset = lineWidth * 0.65

            if isOpen {
                // Back folder body (upright, slightly lighter)
                var back = Path()
                let r = w * 0.12
                let tabW = w * 0.36
                let tabH = h * 0.16
                let topY = inset + h * 0.08
                let bottomY = h - inset - h * 0.06
                let leftX = inset + w * 0.02
                let rightX = w - inset - w * 0.12

                back.move(to: CGPoint(x: leftX, y: topY + r))
                back.addQuadCurve(to: CGPoint(x: leftX + r, y: topY), control: CGPoint(x: leftX, y: topY))
                back.addLine(to: CGPoint(x: leftX + tabW - r * 0.5, y: topY))
                back.addLine(to: CGPoint(x: leftX + tabW + tabH * 0.65, y: topY + tabH))
                back.addLine(to: CGPoint(x: rightX - r, y: topY + tabH))
                back.addQuadCurve(to: CGPoint(x: rightX, y: topY + tabH + r), control: CGPoint(x: rightX, y: topY + tabH))
                back.addLine(to: CGPoint(x: rightX, y: bottomY - r))
                back.addQuadCurve(to: CGPoint(x: rightX - r, y: bottomY), control: CGPoint(x: rightX, y: bottomY))
                back.addLine(to: CGPoint(x: leftX + r, y: bottomY))
                back.addQuadCurve(to: CGPoint(x: leftX, y: bottomY - r), control: CGPoint(x: leftX, y: bottomY))
                back.closeSubpath()

                context.fill(back, with: .color(backTabColor))
                context.stroke(back, with: .color(.white.opacity(0.9)), lineWidth: lineWidth)

                // Front tilted open flap (vibrant blue)
                var front = Path()
                let flTopLeft = CGPoint(x: leftX + w * 0.14, y: topY + h * 0.24)
                let flTopRight = CGPoint(x: w - inset, y: topY + h * 0.24)
                let flBotRight = CGPoint(x: w - inset - w * 0.13, y: bottomY)
                let flBotLeft = CGPoint(x: leftX + w * 0.04, y: bottomY)

                front.move(to: CGPoint(x: flTopLeft.x + r * 0.6, y: flTopLeft.y))
                front.addLine(to: CGPoint(x: flTopRight.x - r * 0.6, y: flTopRight.y))
                front.addQuadCurve(to: CGPoint(x: flTopRight.x - w * 0.02, y: flTopRight.y + r), control: flTopRight)
                front.addLine(to: CGPoint(x: flBotRight.x + w * 0.02, y: flBotRight.y - r * 0.6))
                front.addQuadCurve(to: CGPoint(x: flBotRight.x - r * 0.7, y: flBotRight.y), control: flBotRight)
                front.addLine(to: CGPoint(x: flBotLeft.x + r * 0.7, y: flBotLeft.y))
                front.addQuadCurve(to: CGPoint(x: flBotLeft.x + w * 0.01, y: flBotLeft.y - r * 0.7), control: flBotLeft)
                front.addLine(to: CGPoint(x: flTopLeft.x - w * 0.01, y: flTopLeft.y + r * 0.8))
                front.addQuadCurve(to: CGPoint(x: flTopLeft.x + r * 0.6, y: flTopLeft.y), control: flTopLeft)
                front.closeSubpath()

                context.fill(front, with: .linearGradient(
                    Gradient(colors: [
                        Color(.sRGB, red: 0.20, green: 0.32, blue: 1.0, opacity: 1.0),
                        Color(.sRGB, red: 0.12, green: 0.22, blue: 0.96, opacity: 1.0)
                    ]),
                    startPoint: CGPoint(x: w * 0.5, y: flTopLeft.y),
                    endPoint: CGPoint(x: w * 0.5, y: bottomY)
                ))
                context.stroke(front, with: .color(.white.opacity(0.95)), lineWidth: lineWidth)
            } else {
                // Closed folder: back tab + vibrant blue front body with crisp white outline
                let r = w * 0.14
                let topY = inset + h * 0.09
                let bodyTopY = topY + h * 0.15
                let bottomY = h - inset - h * 0.07
                let leftX = inset + w * 0.03
                let rightX = w - inset - w * 0.03
                let tabEndX = leftX + w * 0.42

                var tabPath = Path()
                tabPath.move(to: CGPoint(x: leftX, y: bodyTopY + r))
                tabPath.addLine(to: CGPoint(x: leftX, y: topY + r * 0.8))
                tabPath.addQuadCurve(to: CGPoint(x: leftX + r * 0.8, y: topY), control: CGPoint(x: leftX, y: topY))
                tabPath.addLine(to: CGPoint(x: tabEndX - r * 0.5, y: topY))
                tabPath.addLine(to: CGPoint(x: tabEndX + h * 0.12, y: bodyTopY))
                tabPath.addLine(to: CGPoint(x: rightX - r, y: bodyTopY))
                tabPath.addQuadCurve(to: CGPoint(x: rightX, y: bodyTopY + r), control: CGPoint(x: rightX, y: bodyTopY))
                tabPath.addLine(to: CGPoint(x: rightX, y: bottomY - r))
                tabPath.addQuadCurve(to: CGPoint(x: rightX - r, y: bottomY), control: CGPoint(x: rightX, y: bottomY))
                tabPath.addLine(to: CGPoint(x: leftX + r, y: bottomY))
                tabPath.addQuadCurve(to: CGPoint(x: leftX, y: bottomY - r), control: CGPoint(x: leftX, y: bottomY))
                tabPath.closeSubpath()

                context.fill(tabPath, with: .color(backTabColor))

                let frontRect = CGRect(x: leftX, y: bodyTopY, width: rightX - leftX, height: bottomY - bodyTopY)
                let frontPath = Path(roundedRect: frontRect, cornerRadius: r)
                context.fill(frontPath, with: .linearGradient(
                    Gradient(colors: [
                        Color(.sRGB, red: 0.21, green: 0.34, blue: 1.0, opacity: 1.0),
                        Color(.sRGB, red: 0.11, green: 0.22, blue: 0.96, opacity: 1.0)
                    ]),
                    startPoint: CGPoint(x: frontRect.midX, y: frontRect.minY),
                    endPoint: CGPoint(x: frontRect.midX, y: frontRect.maxY)
                ))

                context.stroke(tabPath, with: .color(.white.opacity(0.95)), lineWidth: lineWidth)
                var divider = Path()
                divider.move(to: CGPoint(x: leftX + lineWidth * 0.3, y: bodyTopY))
                divider.addLine(to: CGPoint(x: rightX - lineWidth * 0.3, y: bodyTopY))
                context.stroke(divider, with: .color(.white.opacity(0.88)), lineWidth: lineWidth * 0.85)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Native AppKit inline text field that focuses immediately and selects all text
/// (matching Arc's immediate "Untitled" blue-highlighted inline folder rename).
public struct InlineRenameTextField: NSViewRepresentable {
    public let initialText: String
    public let fontSize: CGFloat
    public let isDarkTheme: Bool
    public let onCommit: (String) -> Void
    public let onCancel: () -> Void

    public init(
        initialText: String,
        fontSize: CGFloat,
        isDarkTheme: Bool,
        onCommit: @escaping (String) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.initialText = initialText
        self.fontSize = fontSize
        self.isDarkTheme = isDarkTheme
        self.onCommit = onCommit
        self.onCancel = onCancel
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(onCommit: onCommit, onCancel: onCancel)
    }

    public func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: initialText)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = NSFont.systemFont(ofSize: fontSize, weight: .medium)
        field.textColor = isDarkTheme ? NSColor.white.withAlphaComponent(0.95) : NSColor.black.withAlphaComponent(0.9)
        field.lineBreakMode = .byTruncatingTail
        field.delegate = context.coordinator

        DispatchQueue.main.async { [weak field] in
            guard let field, let window = field.window else { return }
            window.makeFirstResponder(field)
            field.currentEditor()?.selectAll(nil)
        }
        return field
    }

    public func updateNSView(_ nsView: NSTextField, context: Context) {
        nsView.font = NSFont.systemFont(ofSize: fontSize, weight: .medium)
        nsView.textColor = isDarkTheme ? NSColor.white.withAlphaComponent(0.95) : NSColor.black.withAlphaComponent(0.9)
    }

    public final class Coordinator: NSObject, NSTextFieldDelegate {
        let onCommit: (String) -> Void
        let onCancel: () -> Void
        private var finished = false

        init(onCommit: @escaping (String) -> Void, onCancel: @escaping () -> Void) {
            self.onCommit = onCommit
            self.onCancel = onCancel
        }

        public func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                finish(with: control.stringValue, cancelled: false)
                return true
            }
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                finish(with: control.stringValue, cancelled: true)
                return true
            }
            return false
        }

        public func controlTextDidEndEditing(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            finish(with: field.stringValue, cancelled: false)
        }

        private func finish(with text: String, cancelled: Bool) {
            guard !finished else { return }
            finished = true
            if cancelled {
                onCancel()
            } else {
                onCommit(text)
            }
        }
    }
}
