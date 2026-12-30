import AppKit
import SwiftUI

/// A plain-text code editor built on AppKit's NSTextView.
///
/// SwiftUI's TextEditor can't turn off smart quotes, which would silently turn Verilog's
/// `4'd0` into `4’d0`. NSTextView also gives us full VoiceOver text navigation for free.
struct CodeEditor: NSViewRepresentable {
    @Binding var text: String
    @Binding var jumpToLine: Int?
    var accessibilityName: String

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        let textView = scrollView.documentView as! NSTextView
        textView.delegate = context.coordinator
        textView.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.string = text
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? NSTextView else { return }
        if textView.string != text {
            textView.string = text
        }
        textView.setAccessibilityLabel(accessibilityName)

        if let line = jumpToLine {
            select(line: line, in: textView)
            DispatchQueue.main.async { jumpToLine = nil }
        }
    }

    private func select(line: Int, in textView: NSTextView) {
        let string = textView.string as NSString
        var location = 0
        for _ in 1..<max(line, 1) where location < string.length {
            location = NSMaxRange(string.lineRange(for: NSRange(location: location, length: 0)))
        }
        let range = string.lineRange(for: NSRange(location: min(location, string.length), length: 0))
        textView.window?.makeFirstResponder(textView)
        textView.setSelectedRange(range)
        textView.scrollRangeToVisible(range)
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: CodeEditor

        init(_ parent: CodeEditor) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.text = textView.string
        }
    }
}
