import AppKit
import SwiftUI

@MainActor private final class InputState: ObservableObject {
    @Published var drafts = [0: "", 1: "Other question"]
    @Published var selected = 0
    @Published var refresh = 0
}

private struct InputHarness: View {
    @ObservedObject var state: InputState

    var body: some View {
        let id = state.selected
        ReaderSplitView {
            Text("Library")
        } center: {
            Text("Page \(state.refresh)")
        } right: {
            VStack {
                Text("Reply \(state.refresh)")
                QuestionTextEditor(text: Binding(get: { state.drafts[id] ?? "" }, set: { state.drafts[id] = $0 }),
                                   fontSize: 12, textColor: .labelColor,
                                   placeholder: "Enter a question", placeholderColor: .placeholderTextColor)
                    .id(id).frame(height: 72)
            }
        }
    }
}

@main struct QuestionInputTests {
    @MainActor static func pump() {
        RunLoop.current.run(until: Date().addingTimeInterval(0.08))
    }

    @MainActor static func editor(in view: NSView) -> QuestionNativeTextView? {
        if let input = view as? QuestionNativeTextView { return input }
        return view.subviews.lazy.compactMap { editor(in: $0) }.first
    }

    @MainActor static func mark(_ input: NSTextView, _ text: String) {
        input.setMarkedText(text, selectedRange: NSRange(location: (text as NSString).length, length: 0),
                            replacementRange: NSRange(location: NSNotFound, length: 0))
    }

    @MainActor static func insert(_ input: NSTextView, _ text: String) {
        input.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
        pump()
    }

    @MainActor static func main() {
        _ = NSApplication.shared
        let state = InputState()
        let host = NSHostingView(rootView: InputHarness(state: state))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 700),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        defer { window.orderOut(nil) }
        pump()
        let input = editor(in: host)!
        precondition(window.makeFirstResponder(input))

        // Refresh the same hosting roots used by the app while candidates are active.
        for candidate in ["n", "ni", "ni'h", "你好"] {
            mark(input, candidate)
            let selection = input.selectedRange()
            state.refresh += 1
            pump()
            precondition(input === editor(in: host) && window.firstResponder === input, "Refresh must retain the editor and focus")
            precondition(input.hasMarkedText() && input.string == candidate, "Refresh must preserve uncommitted Chinese input")
            precondition(input.selectedRange() == selection, "Refresh must preserve the candidate selection")
            precondition(state.drafts[0] == "", "Candidates must not overwrite the committed draft")
        }
        insert(input, "你好")
        precondition(!input.hasMarkedText() && state.drafts[0] == "你好", "Candidate confirmation must update the draft")
        mark(input, "shi'jie")
        state.refresh += 1
        pump()
        insert(input, "世界")
        precondition(input.string == "你好世界" && state.drafts[0] == input.string, "Consecutive Chinese words must append normally")

        // Exercise UTF-16 selection offsets next to an emoji.
        state.drafts[0] = "A🙂B"
        pump()
        input.setSelectedRange(NSRange(location: 3, length: 0))
        mark(input, "han")
        state.refresh += 1
        pump()
        insert(input, "汉字")
        precondition(input.string == "A🙂汉字B" && state.drafts[0] == input.string)
        precondition(input.selectedRange() == NSRange(location: 5, length: 0))

        mark(input, "zhong")
        mark(input, "")
        input.unmarkText()
        pump()
        precondition(input.string == "A🙂汉字B" && state.drafts[0] == input.string, "Cancelling composition must retain committed text")
        mark(input, "中文")
        input.unmarkText()
        pump()
        precondition(state.drafts[0] == "A🙂汉字中文B", "Unmarking must synchronize the final text")

        state.drafts[0] = ""
        pump()
        precondition(input.string.isEmpty && input.selectedRange() == NSRange(location: 0, length: 0), "Sending must clear the editor")
        insert(input, "English 中文🙂")
        input.insertNewline(nil)
        insert(input, "第二行")
        precondition(state.drafts[0] == "English 中文🙂\n第二行", "Plain text and newlines must remain editable")
        input.breakUndoCoalescing()
        insert(input, " undo")
        input.undoManager?.undo()
        pump()
        precondition(state.drafts[0] == "English 中文🙂\n第二行", "Undo must update the draft")
        input.undoManager?.redo()
        pump()
        precondition(state.drafts[0] == "English 中文🙂\n第二行 undo", "Redo must update the draft")

        let firstDraft = state.drafts[0]
        mark(input, "pending")
        state.selected = 1
        pump()
        let other = editor(in: host)!
        precondition(other !== input && other.string == "Other question" && !other.hasMarkedText(), "Switching threads must reset composition")
        insert(input, "late")
        precondition(state.drafts[0] == firstDraft && state.drafts[1] == "Other question", "A detached editor must not write into either draft")
        state.selected = 0
        pump()
        precondition(editor(in: host)?.string == firstDraft, "Returning to a thread must restore its committed draft")
        precondition(input.frame.width > 0 && input.textContainer?.widthTracksTextView == true)
        print("QUESTION_INPUT_TESTS_PASSED: Chinese composition survives refresh; commit and cancellation; UTF-16 selection; multiline input; undo and redo; clearing and thread switching")
    }
}
