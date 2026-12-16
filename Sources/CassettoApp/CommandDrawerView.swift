import AppKit
import CassettoCore
import SwiftUI

struct CommandDrawerView: View {
    let registry: ToolRegistry
    @Binding var presented: Bool
    let open: (AnyCassettoTool) -> Void
    @Environment(\.officina) private var theme
    @Environment(\.appLanguage) private var language
    @State private var query = ""
    @State private var index = 0
    private var results: [AnyCassettoTool] {
        registry.allTools().filter { $0.matches(query: query, in: language) }
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.33).ignoresSafeArea().onTapGesture { presented = false }
            VStack(spacing: 0) {
                HStack {
                    Image(systemName: "magnifyingglass")
                    SearchField(
                        query: $query,
                        placeholder: language.pick("Search for a tool…", "Buscar una herramienta…"),
                        accessibilityLabel: language.pick("Search tools", "Buscar herramientas"),
                        move: move,
                        submit: {
                            if results.indices.contains(index) { choose(results[index]) }
                        }, cancel: { presented = false }
                    )
                    .onChange(of: query) { index = 0 }
                    Button("Esc") { presented = false }.buttonStyle(OfficinaButton())
                        .keyboardShortcut(.cancelAction)
                }.padding(.horizontal, 16).frame(height: 52)
                theme.line.frame(height: 1)
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            if results.isEmpty {
                                Text(language.pick("No results", "Sin resultados")).padding()
                            }
                            ForEach(Array(results.enumerated()), id: \.element.id) { offset, tool in
                                Button {
                                    choose(tool)
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: tool.symbol).frame(width: 24).foregroundStyle(
                                            theme.key)
                                        Text(tool.displayTitle(in: language))
                                        Spacer()
                                        Text(tool.descriptor.category.localizedTitle(in: language))
                                            .font(OfficinaTheme.caption)
                                            .foregroundStyle(theme.muted)
                                    }.padding(.horizontal, 12).frame(height: 43).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .background(
                                    index == offset ? theme.line : .clear,
                                    in: RoundedRectangle(cornerRadius: 7)
                                )
                                .id(offset)
                            }
                        }
                    }
                    .frame(height: CGFloat(min(8, max(1, results.count))) * 43)
                    .onChange(of: index) { proxy.scrollTo(index) }
                }.padding(8)
                Text(language.pick("↑ ↓  Select      ↵  Open", "↑ ↓  Elegir      ↵  Abrir"))
                    .font(OfficinaTheme.caption).foregroundStyle(theme.muted)
                    .padding(.bottom, 14)
            }
            .frame(width: 490)
            .background(theme.canvas, in: RoundedRectangle(cornerRadius: 14))
            .shadow(color: .black.opacity(0.16), radius: 22, y: 10)
            .padding(.top, 76)
        }
        .onExitCommand { presented = false }
    }

    private func move(_ step: Int) {
        let count = results.count
        if count > 0 { index = (index + step + count) % count }
    }

    private func choose(_ tool: AnyCassettoTool) {
        open(tool)
        presented = false
    }
}

// Handle navigation before the field editor consumes arrow keys as cursor movement.
private struct SearchField: NSViewRepresentable {
    @Binding var query: String
    let placeholder: String
    let accessibilityLabel: String
    let move: (Int) -> Void
    let submit: () -> Void
    let cancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.placeholderString = placeholder
        field.setAccessibilityLabel(accessibilityLabel)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.delegate = context.coordinator
        DispatchQueue.main.async { field.window?.makeFirstResponder(field) }
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        field.placeholderString = placeholder
        field.setAccessibilityLabel(accessibilityLabel)
        if field.stringValue != query { field.stringValue = query }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: SearchField
        init(_ parent: SearchField) { self.parent = parent }

        func controlTextDidChange(_ notification: Notification) {
            if let field = notification.object as? NSTextField { parent.query = field.stringValue }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.moveUp(_:)): parent.move(-1)
            case #selector(NSResponder.moveDown(_:)): parent.move(1)
            case #selector(NSResponder.insertNewline(_:)): parent.submit()
            case #selector(NSResponder.cancelOperation(_:)): parent.cancel()
            default: return false
            }
            return true
        }
    }
}
