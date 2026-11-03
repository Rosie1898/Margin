import AppKit
import SwiftUI

struct QuestionTextEditor: NSViewRepresentable {
    @Binding var text: String
    var fontSize: CGFloat
    var textColor: NSColor
    var placeholder: String
    var placeholderColor: NSColor

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder

        let input = QuestionNativeTextView(frame: .zero)
        input.isRichText = false
        input.importsGraphics = false
        input.allowsUndo = true
        input.drawsBackground = false
        input.isVerticallyResizable = true
        input.isHorizontallyResizable = false
        input.autoresizingMask = [.width]
        input.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        input.textContainer?.widthTracksTextView = true
        input.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        input.textContainerInset = NSSize(width: 0, height: 8)
        input.delegate = context.coordinator
        input.onCompositionEnd = { [weak coordinator = context.coordinator, weak input] in
            if let input { coordinator?.publish(input) }
        }
        scroll.documentView = input
        updateNSView(scroll, context: context)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let input = scroll.documentView as? QuestionNativeTextView else { return }
        // AppKit owns the candidate text until the input method commits it.
        guard !input.hasMarkedText() else { return }
        if input.string != text {
            input.string = text
            input.undoManager?.removeAllActions()
        }
        let font = NSFont.systemFont(ofSize: fontSize)
        if input.font != font { input.font = font }
        if input.textColor != textColor { input.textColor = textColor }
        input.insertionPointColor = textColor
        input.placeholder = placeholder
        input.placeholderColor = placeholderColor
        input.setAccessibilityLabel(placeholder)
        input.needsDisplay = true
    }

    static func dismantleNSView(_ scroll: NSScrollView, coordinator: Coordinator) {
        let input = scroll.documentView as? QuestionNativeTextView
        input?.delegate = nil
        input?.onCompositionEnd = nil
    }

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: QuestionTextEditor
        init(_ parent: QuestionTextEditor) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            if let input = notification.object as? NSTextView { publish(input) }
        }

        func publish(_ input: NSTextView) {
            guard !input.hasMarkedText(), parent.text != input.string else { return }
            parent.text = input.string
        }
    }
}

final class QuestionNativeTextView: NSTextView {
    var placeholder = ""
    var placeholderColor = NSColor.placeholderTextColor
    var onCompositionEnd: (() -> Void)?

    override func unmarkText() {
        super.unmarkText()
        // Some input methods finish composition without another text-change event.
        onCompositionEnd?()
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty, !placeholder.isEmpty else { return }
        let origin = textContainerOrigin
        let padding = textContainer?.lineFragmentPadding ?? 0
        let rect = NSRect(x: origin.x + padding, y: origin.y,
                          width: max(0, bounds.width - 2 * (origin.x + padding)), height: bounds.height - origin.y)
        (placeholder as NSString).draw(in: rect, withAttributes: [
            .font: font ?? NSFont.systemFont(ofSize: 12), .foregroundColor: placeholderColor
        ])
    }
}
