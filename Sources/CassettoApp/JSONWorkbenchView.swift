import AppKit
import CassettoCore
import CassettoDevTools
import SwiftUI

struct JSONWorkbenchView: View {
    nonisolated private static let sample = """
        {
         "name": "Cassetto",
         "version": "1.0",
         "local": true,
         "server": {
           "transport": "stdio",
           "retries": 3,
           "timeout": 1500
         },
         "tools": ["json", "jwt"]
        }
        """
    private struct Request: Equatable {
        var source = JSONWorkbenchView.sample
        var action = JSONTool.Action.format
        var sortKeys = false
        var indent = 2
    }

    @Environment(\.officina) private var theme
    @Environment(\.appLanguage) private var language
    @State private var request = Request()
    @State private var lastProcessedSource = ""
    @State private var result: JSONToolOutput?
    @State private var failure: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                Segments(options: JSONTool.Action.allCases, selection: $request.action) { action in
                    switch action {
                    case .format: language.pick("Format", "Formatear")
                    case .minify: language.pick("Minify", "Minificar")
                    case .validate: language.pick("Validate", "Validar")
                    }
                }
                Spacer(minLength: 0)
                OfficinaToggle(language.pick("Sort keys", "Ordenar claves"), isOn: $request.sortKeys)
                    .disabled(request.action == .validate)
                OfficinaSelect(
                    label: language.pick("Indent", "Sangría"),
                    options: Array(JSONTool.indentRange),
                    selection: $request.indent
                ) { language.pick("\($0) sp.", "\($0) esp.") }
                .disabled(request.action != .format)
            }.foregroundStyle(theme.muted).frame(height: 66).zIndex(20)

            HSplitView {
                VStack(spacing: 0) {
                    HStack {
                        Label(language.pick("Input", "Entrada"), systemImage: "pencil").fontWeight(.medium)
                        Spacer()
                        OfficinaMenu(
                            title: language.pick("Sample", "Ejemplo"),
                            actions: [
                                OfficinaMenuAction(
                                    language.pick("Valid JSON", "JSON válido"),
                                    symbol: "checkmark.circle"
                                ) {
                                    request.source = Self.sample
                                },
                                OfficinaMenuAction(
                                    language.pick("Invalid JSON", "JSON con error"),
                                    symbol: "exclamationmark.triangle"
                                ) {
                                    request.source = Self.sample.replacingOccurrences(
                                        of: "true,", with: "true")
                                },
                            ]
                        )
                    }.padding(.horizontal, 16).frame(height: 52).zIndex(10)
                    JSONEditor(text: $request.source, editable: true, errorLine: result?.line)
                }.frame(minWidth: 225, maxWidth: .infinity)
                VStack(spacing: 0) {
                    HStack {
                        Label(
                            request.action == .validate
                                ? language.pick("Validation", "Validación")
                                : language.pick("Output", "Salida"),
                            systemImage: "text.alignleft"
                        )
                        .fontWeight(.medium)
                        Spacer()
                        CopyButton(text: result?.output ?? "")
                    }.padding(.horizontal, 16).frame(height: 52).zIndex(10)
                    Group {
                        if let output = result?.output {
                            JSONEditor(text: .constant(output), editable: false)
                        } else if let result, let line = result.line, let column = result.column {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(
                                    language.pick(
                                        "Line \(line), column \(column)",
                                        "Línea \(line), columna \(column)"
                                    )
                                )
                                .font(.headline)
                                Text(AppCopy.translated(result.errorMessage ?? "", in: language))
                            }.foregroundStyle(theme.error).textSelection(.enabled).padding(18)
                        } else if let failure {
                            Text(failure).foregroundStyle(theme.error).padding(18)
                        } else if request.source.isEmpty {
                            Text(language.pick("Paste JSON on the left.", "Pega JSON en la entrada."))
                                .foregroundStyle(theme.muted).padding(18)
                        } else if result?.valid == true {
                            Label(
                                language.pick("Valid JSON", "JSON válido"),
                                systemImage: "checkmark.circle"
                            )
                            .foregroundStyle(theme.success).padding(18)
                        } else {
                            Color.clear
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }.frame(minWidth: 235, maxWidth: .infinity)
            }.recessed(theme)

            HStack(spacing: 18) {
                HStack(spacing: 7) {
                    Circle().frame(width: 6, height: 6)
                    Text(status)
                }.foregroundStyle(statusColor)
                Text("\(request.source.utf8.count) bytes")
                let lines = request.source.count(where: \.isNewline) + 1
                Text(
                    lines == 1
                        ? language.pick("1 line", "1 línea")
                        : language.pick("\(lines) lines", "\(lines) líneas")
                )
                Spacer()
                Text(language.pick("Processed on this Mac", "Procesado en este Mac"))
            }.font(OfficinaTheme.caption).monospacedDigit().foregroundStyle(theme.muted).frame(height: 42)
        }
        .padding(.horizontal, OfficinaTheme.inset)
        .task(id: request) { [request] in
            failure = nil
            guard !request.source.isEmpty else {
                result = nil
                lastProcessedSource = ""
                return
            }
            let sourceChanged = request.source != lastProcessedSource
            do {
                if sourceChanged {
                    try await Task.sleep(for: .milliseconds(120))
                }
                let input = JSONToolInput(
                    input: request.source, action: request.action.rawValue,
                    indent: request.indent, sortKeys: request.sortKeys)
                let output: JSONToolOutput
                do {
                    output = try await JSONTool().run(input, context: ToolContext())
                } catch ToolError.invalidInput where request.action != .validate {
                    // Only validation returns structured line and column diagnostics.
                    output = try await JSONTool().run(
                        .init(input: request.source, action: JSONTool.Action.validate.rawValue),
                        context: ToolContext())
                }
                if !Task.isCancelled {
                    lastProcessedSource = request.source
                    result = output
                }
            } catch {
                if !Task.isCancelled { failure = AppCopy.errorMessage(error, in: language) }
            }
        }
    }

    private var status: String {
        if request.source.isEmpty { return language.pick("Empty", "Sin entrada") }
        if failure != nil { return "Error" }
        guard let result else { return language.pick("Checking…", "Analizando…") }
        return result.valid
            ? language.pick("Valid JSON", "JSON válido")
            : language.pick("Invalid JSON", "JSON inválido")
    }

    private var statusColor: Color {
        if failure != nil || result?.valid == false { return theme.error }
        return result == nil ? theme.muted : theme.success
    }
}

private struct JSONEditor: NSViewRepresentable {
    @Binding var text: String
    let editable: Bool
    var errorLine: Int?
    @Environment(\.officina) var theme

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        guard let editor = scroll.documentView as? NSTextView else { return scroll }
        editor.isRichText = false
        editor.isEditable = editable
        editor.isSelectable = true
        editor.drawsBackground = false
        editor.allowsUndo = editable
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.isContinuousSpellCheckingEnabled = false
        editor.isHorizontallyResizable = true
        editor.maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        editor.textContainer?.widthTracksTextView = false
        editor.textContainer?.containerSize = editor.maxSize
        editor.textContainerInset = NSSize(width: 4, height: 6)
        editor.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = 21
        paragraph.maximumLineHeight = 21
        editor.defaultParagraphStyle = paragraph
        editor.typingAttributes[.paragraphStyle] = paragraph
        editor.setAccessibilityLabel(editable ? "Entrada JSON" : "Salida JSON")
        editor.delegate = context.coordinator
        let gutter = LineNumbers(scrollView: scroll, orientation: .verticalRuler)
        gutter.clientView = editor
        scroll.verticalRulerView = gutter
        scroll.hasVerticalRuler = true
        scroll.rulersVisible = true
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let editor = scroll.documentView as? NSTextView,
            let gutter = scroll.verticalRulerView as? LineNumbers
        else { return }
        let coordinator = context.coordinator
        if editor.string != text {
            editor.string = text
            if let paragraph = editor.defaultParagraphStyle {
                editor.textStorage?.addAttribute(
                    .paragraphStyle, value: paragraph,
                    range: NSRange(location: 0, length: text.utf16.count))
            }
            editor.scrollRangeToVisible(NSRange(location: 0, length: 0))
        }
        guard coordinator.previous != text || coordinator.dark != theme.dark || gutter.errorLine != errorLine
        else { return }
        coordinator.previous = text
        coordinator.dark = theme.dark
        editor.insertionPointColor = NSColor(theme.ink)
        editor.textColor = NSColor(theme.ink)
        gutter.theme = theme
        gutter.errorLine = errorLine
        gutter.lines = text.count(where: \.isNewline) + 1
        gutter.ruleThickness = max(34, CGFloat(String(gutter.lines).count * 7 + 14))
        gutter.needsDisplay = true
        guard let layout = editor.layoutManager else { return }
        let range = NSRange(location: 0, length: text.utf16.count)
        layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: range)
        let colors = [theme.key, theme.string, theme.number, theme.boolean, theme.punctuation]
        Self.tokens.enumerateMatches(in: text, range: range) { match, _, _ in
            guard let match else { return }
            for i in colors.indices where match.range(at: i + 1).location != NSNotFound {
                layout.addTemporaryAttribute(
                    .foregroundColor, value: NSColor(colors[i]), forCharacterRange: match.range)
            }
        }
    }

    private static let tokens = try! NSRegularExpression(
        pattern:
            #"("(?:[^"\\]|\\.)*"(?=\s*:))|("(?:[^"\\]|\\.)*")|(-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)|(true|false|null)|([{}\[\],:])"#
    )

    final class Coordinator: NSObject, NSTextViewDelegate {
        @Binding var text: String
        var previous: String?
        var dark: Bool?
        init(text: Binding<String>) { _text = text }
        func textDidChange(_ notification: Notification) {
            if let editor = notification.object as? NSTextView { text = editor.string }
        }
    }
}

private final class LineNumbers: NSRulerView {
    var lines = 1
    var errorLine: Int?
    var theme = OfficinaTheme(dark: true)
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let editor = clientView as? NSTextView else { return }
        let origin = convert(editor.textContainerOrigin, from: editor).y
        let first = max(0, Int((dirtyRect.minY - origin) / 21))
        let end = min(lines, Int((dirtyRect.maxY - origin) / 21) + 1)
        guard first < end else { return }
        for index in first..<end {
            let number = String(index + 1) as NSString
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular),
                .foregroundColor: NSColor(errorLine == index + 1 ? theme.error : theme.etch),
            ]
            let x = ruleThickness - number.size(withAttributes: attributes).width - 7
            number.draw(at: NSPoint(x: x, y: origin + CGFloat(index * 21) + 4), withAttributes: attributes)
        }
    }
}
