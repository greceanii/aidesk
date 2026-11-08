import AIDeskCore
import AppKit
import SwiftUI

/// The find bar under the file's path (phase 21, F33; the user's choice A):
/// the field, Aa / W / .*, "2 of 3", the previous and next buttons and
/// Done. ↩ and ⌘G go to the next match, ⇧↩ and ⇧⌘G to the previous one,
/// Escape closes the bar and gives the focus back to the text.
struct EditorFindBar: View {
    let document: TextDocument

    var body: some View {
        @Bindable var find = document.find
        HStack(spacing: DesignTokens.space6) {
            FindField(
                text: $find.text, placeholder: "Find in \(document.fileName)", identifier: "find-field",
                focusRequest: find.focusRequest,
                onSubmit: { shift in step(forward: !shift) },
                onFindNext: { step(forward: $0) },
                onCancel: { find.hide() }
            )
            .frame(minWidth: 160, idealWidth: 260, maxWidth: 320)
            FindOptionToggles(matchCase: $find.matchCase, wholeWords: $find.wholeWords, regex: $find.regex)
            Text(find.counter)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(find.problem == nil ? DesignTokens.textMuted : DesignTokens.textError)
                .monospacedDigit()
                .lineLimit(1)
                .help(find.problem ?? "")
                .accessibilityIdentifier("find-count")
            Spacer(minLength: DesignTokens.space4)
            Button {
                step(forward: false)
            } label: {
                Image(systemName: "chevron.up")
                    .frame(width: DesignTokens.iconButtonSize, height: DesignTokens.iconButtonSize)
            }
            .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius))
            .disabled(find.matches.isEmpty)
            .help("Previous Match (⇧⌘G)")
            .accessibilityLabel("Previous Match")
            .accessibilityIdentifier("find-previous")
            Button {
                step(forward: true)
            } label: {
                Image(systemName: "chevron.down")
                    .frame(width: DesignTokens.iconButtonSize, height: DesignTokens.iconButtonSize)
            }
            .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius))
            .disabled(find.matches.isEmpty)
            .help("Next Match (⌘G)")
            .accessibilityLabel("Next Match")
            .accessibilityIdentifier("find-next")
            Button("Done") { find.hide() }
                .help("Close the find bar (Esc)")
                .accessibilityIdentifier("find-done")
        }
        .controlSize(.small)
        .padding(.horizontal, DesignTokens.space10)
        .padding(.vertical, DesignTokens.space4)
        .frame(minHeight: DesignTokens.barHeight)
        .separatorBelow()
        // Found again a moment after the query or the text changes.
        .task(id: FindKey(query: find.query, generation: document.textGeneration)) {
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
            if let first = await find.refresh(in: document.storage.string) { document.reveal(first) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("find-bar")
    }

    private func step(forward: Bool) {
        if let range = document.find.step(forward: forward) { document.reveal(range) }
    }

    private struct FindKey: Hashable {
        let query: TextQuery
        let generation: Int
    }
}

/// Aa (match case), W (whole words), .* (a regular expression): the find
/// bar's and Find in Files' options.
struct FindOptionToggles: View {
    @Binding var matchCase: Bool
    @Binding var wholeWords: Bool
    @Binding var regex: Bool

    var body: some View {
        HStack(spacing: DesignTokens.space2) {
            toggle("Aa", help: "Match Case", isOn: $matchCase, identifier: "find-match-case")
            toggle("W", help: "Whole Words", isOn: $wholeWords, identifier: "find-whole-words")
            toggle(".*", help: "Regular Expression", isOn: $regex, identifier: "find-regex")
        }
    }

    private func toggle(_ label: String, help: String, isOn: Binding<Bool>, identifier: String) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            Text(verbatim: label)
                .font(DesignTokens.secondaryStrongFont)
                .foregroundStyle(isOn.wrappedValue ? DesignTokens.textPrimary : DesignTokens.textMuted)
                .frame(minWidth: DesignTokens.iconButtonSize, minHeight: DesignTokens.iconButtonSize)
        }
        .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius, isOn: isOn.wrappedValue))
        .help(help)
        .accessibilityLabel(help)
        .accessibilityValue(isOn.wrappedValue ? "on" : "off")
        .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

/// A search field whose keys reach the find bar or the popup while the
/// text keeps the focus: ↑ / ↓, ↩ and ⇧↩, ⌘↩, ⌘G and ⇧⌘G, Escape. The
/// field editor reports the first ones as commands; ⌘G and ⌘↩ are taken
/// before the menus, only while this field has the focus.
struct FindField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let identifier: String
    let focusRequest: Int
    var onMove: ((Int) -> Void)?
    let onSubmit: (_ shift: Bool) -> Void
    var onCommandReturn: (() -> Void)?
    var onFindNext: ((_ forward: Bool) -> Void)?
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> KeyedSearchField {
        let field = KeyedSearchField()
        field.placeholderString = placeholder
        field.delegate = context.coordinator
        field.sendsSearchStringImmediately = true
        field.stringValue = text
        field.coordinator = context.coordinator
        field.setAccessibilityIdentifier(identifier)
        context.coordinator.focusRequest = focusRequest
        field.focusSoon()
        return field
    }

    func updateNSView(_ field: KeyedSearchField, context: Context) {
        context.coordinator.parent = self
        field.placeholderString = placeholder
        if field.stringValue != text { field.stringValue = text }
        if context.coordinator.focusRequest != focusRequest {
            context.coordinator.focusRequest = focusRequest
            field.focusSoon()
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var parent: FindField
        var focusRequest = 0

        init(_ parent: FindField) { self.parent = parent }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSSearchField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.moveDown(_:)) where parent.onMove != nil: parent.onMove?(1)
            case #selector(NSResponder.moveUp(_:)) where parent.onMove != nil: parent.onMove?(-1)
            case #selector(NSResponder.insertNewline(_:)):
                parent.onSubmit(NSApp.currentEvent?.modifierFlags.contains(.shift) == true)
            case #selector(NSResponder.cancelOperation(_:)): parent.onCancel()
            default: return false
            }
            return true
        }

        /// ⌘↩, ⌘G, ⇧⌘G and ⌘F while the field has the focus.
        func keyEquivalent(_ event: NSEvent, editor: NSText) -> Bool {
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard flags.contains(.command), !flags.contains(.option), !flags.contains(.control) else { return false }
            let key = event.charactersIgnoringModifiers?.lowercased()
            if key == "g", let onFindNext = parent.onFindNext {
                onFindNext(!flags.contains(.shift))
                return true
            }
            if key == "\r", !flags.contains(.shift), let onCommandReturn = parent.onCommandReturn {
                onCommandReturn()
                return true
            }
            if key == "f", !flags.contains(.shift) {
                editor.selectAll(nil)
                return true
            }
            return false
        }
    }
}

final class KeyedSearchField: NSSearchField {
    weak var coordinator: FindField.Coordinator?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let editor = currentEditor(), window?.firstResponder === editor,
            coordinator?.keyEquivalent(event, editor: editor) == true
        {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    /// Takes the focus once the field is in a window, its text selected.
    func focusSoon() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let window else { return }
            window.makeFirstResponder(self)
            currentEditor()?.selectAll(nil)
        }
    }
}
