import AppKit
import SwiftUI

enum Finish: String, CaseIterable {
    case system, nocturno, porcelana

    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .nocturno: .dark
        case .porcelana: .light
        }
    }
}

struct OfficinaTheme: Sendable {
    let dark: Bool
    static let inset: CGFloat = 18
    static let code = Font.system(size: 13, design: .monospaced)
    static let caption = Font.system(size: 12)

    private func tone(_ night: Int, _ day: Int) -> Color {
        let rgb = dark ? night : day
        return Color(
            .sRGB, red: Double(rgb >> 16) / 255, green: Double(rgb >> 8 & 255) / 255,
            blue: Double(rgb & 255) / 255)
    }

    var canvas: Color { tone(0x1c2638, 0xf5f3ef) }
    var well: Color { tone(0x141e2e, 0xfffefa) }
    var ink: Color { tone(0xeff4ff, 0x222e42) }
    var muted: Color { tone(0xaebdd2, 0x566277) }
    var etch: Color { tone(0x8394ae, 0x737986) }
    var accent: Color { tone(0xffc47d, 0xa74c12) }
    var action: Color { tone(0xffc17a, 0xffbe72) }
    var actionInk: Color { tone(0x32200e, 0x32200e) }
    var key: Color { tone(0x83d3ff, 0x1554bd) }
    var string: Color { tone(0x8fe2bf, 0x006a50) }
    var number: Color { tone(0xffc783, 0x9b4500) }
    var boolean: Color { tone(0xd0adff, 0x6e39bc) }
    var punctuation: Color { tone(0xf5aac9, 0xac3362) }
    var error: Color { tone(0xff95a4, 0xb12441) }
    var success: Color { string }
    var line: Color { ink.opacity(0.09) }
    var surface: Color { ink.opacity(0.06) }
    var slider: Color { dark ? ink.opacity(0.12) : .white }
}

extension EnvironmentValues {
    @Entry var officina = OfficinaTheme(dark: true)
}

extension View {
    func recessed(_ theme: OfficinaTheme) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        return background(theme.well).clipShape(shape).overlay(shape.strokeBorder(theme.line))
    }
}

struct OfficinaButton: ButtonStyle {
    @Environment(\.officina) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false
    var primary = false
    var confirmed = false

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && !reduced
        configuration.label
            .fontWeight(primary ? .semibold : .regular)
            .foregroundStyle(primary && enabled ? (confirmed ? theme.well : theme.actionInk) : theme.muted)
            .padding(.horizontal, primary ? 12 : 8)
            .frame(minHeight: 29)
            .background {
                if primary && enabled {
                    (confirmed ? theme.success : theme.action).overlay(.white.opacity(hovering ? 0.13 : 0))
                } else if hovering || primary {
                    theme.surface
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
            .opacity(enabled ? 1 : 0.55)
            .onHover { hovering = $0 }
            .scaleEffect(pressed ? 0.97 : 1)
            .offset(y: pressed ? 1 : 0)
            .animation(
                reduced ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.14), value: configuration.isPressed
            )
    }
}

struct Segments<Value: Hashable>: View {
    @Environment(\.officina) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Namespace private var slider
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> String

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                let selected = selection == option
                Button {
                    withAnimation(reduced ? nil : .spring(duration: 0.23, bounce: 0.1)) { selection = option }
                } label: {
                    Text(title(option)).fontWeight(.medium)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(selected ? theme.ink : theme.muted)
                        .padding(.horizontal, 8)
                        .frame(minWidth: 58)
                }
                .buttonStyle(OfficinaButton())
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: 6).fill(theme.slider)
                            .matchedGeometryEffect(id: "selection", in: slider)
                    }
                }
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 9))
    }
}

struct CopyButton: View {
    @Environment(\.appLanguage) private var language
    let text: String
    @State private var confirmation: UUID?

    var body: some View {
        Button {
            NSPasteboard.general.clearContents()
            if NSPasteboard.general.setString(text, forType: .string) { confirmation = UUID() }
        } label: {
            Label(
                confirmation == nil
                    ? language.pick("Copy", "Copiar")
                    : language.pick("Copied", "Copiado"),
                systemImage: confirmation == nil ? "doc.on.doc" : "checkmark")
        }
        .buttonStyle(OfficinaButton(primary: true, confirmed: confirmation != nil))
        .disabled(text.isEmpty)
        .onChange(of: text) { confirmation = nil }
        .task(id: confirmation) {
            guard confirmation != nil else { return }
            try? await Task.sleep(for: .milliseconds(1600))
            if !Task.isCancelled { confirmation = nil }
        }
    }
}

struct OfficinaToggle: View {
    @Environment(\.officina) private var theme
    @Environment(\.appLanguage) private var language
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false

    let title: String
    @Binding var isOn: Bool

    init(_ title: String, isOn: Binding<Bool>) {
        self.title = title
        _isOn = isOn
    }

    var body: some View {
        Button {
            withAnimation(reduced ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.16)) {
                isOn.toggle()
            }
        } label: {
            HStack(spacing: 9) {
                ZStack(alignment: isOn ? .trailing : .leading) {
                    Capsule()
                        .fill(isOn ? theme.accent.opacity(theme.dark ? 0.28 : 0.2) : theme.surface)
                        .overlay(
                            Capsule().strokeBorder(
                                isOn
                                    ? theme.accent.opacity(0.55)
                                    : (hovering ? theme.muted.opacity(0.4) : theme.line),
                                lineWidth: 1
                            )
                        )
                        .frame(width: 34, height: 20)

                    Circle()
                        .fill(isOn ? theme.accent : theme.muted)
                        .frame(width: 14, height: 14)
                        .padding(3)
                }

                Text(title)
                    .foregroundStyle(isOn ? theme.ink : theme.muted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.45)
        .onHover { hovering = $0 }
        .accessibilityLabel(title)
        .accessibilityValue(
            isOn ? language.pick("On", "Activado") : language.pick("Off", "Desactivado")
        )
        .accessibilityAddTraits(.isButton)
    }
}

struct OfficinaSelect<Value: Hashable>: View {
    @Environment(\.officina) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.isEnabled) private var enabled
    @State private var presented = false
    @State private var hovering = false

    let label: String?
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> String

    init(
        label: String? = nil,
        options: [Value],
        selection: Binding<Value>,
        title: @escaping (Value) -> String
    ) {
        self.label = label
        self.options = options
        _selection = selection
        self.title = title
    }

    var body: some View {
        HStack(spacing: 8) {
            if let label {
                Text(label).foregroundStyle(theme.muted)
            }
            Button {
                withAnimation(reduced ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.11)) {
                    presented.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Text(title(selection))
                        .foregroundStyle(theme.ink)
                        .monospacedDigit()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(theme.muted)
                }
                .padding(.horizontal, 10)
                .frame(minHeight: 29)
                .background(
                    RoundedRectangle(cornerRadius: 7)
                        .fill(hovering || presented ? theme.slider : theme.surface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 7)
                                .strokeBorder(
                                    presented ? theme.accent.opacity(0.6) : theme.line, lineWidth: 1)
                        )
                )
            }
            .buttonStyle(.plain)
            .opacity(enabled ? 1 : 0.45)
            .onHover { hovering = $0 }
            .overlay(alignment: .topTrailing) {
                if presented {
                    OfficinaDropdownPanel(presented: $presented, hoveringTrigger: hovering) {
                        ForEach(options, id: \.self) { option in
                            let selected = option == selection
                            OfficinaDropdownRow(title: title(option), selected: selected) {
                                selection = option
                                withAnimation(
                                    reduced ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.09)
                                ) {
                                    presented = false
                                }
                            }
                        }
                    }
                    .offset(y: 34)
                    .transition(
                        reduced
                            ? .identity
                            : .opacity.combined(with: .scale(scale: 0.96, anchor: .topTrailing))
                    )
                }
            }
        }
        .zIndex(presented ? 50 : 0)
    }
}

struct OfficinaMenuAction: Identifiable {
    let id = UUID()
    let title: String
    let symbol: String?
    let action: () -> Void

    init(_ title: String, symbol: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.action = action
    }
}

struct OfficinaMenu: View {
    @Environment(\.officina) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var presented = false
    @State private var hovering = false

    let title: String
    let actions: [OfficinaMenuAction]

    var body: some View {
        Button {
            withAnimation(reduced ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.11)) {
                presented.toggle()
            }
        } label: {
            HStack(spacing: 6) {
                Text(title).foregroundStyle(theme.muted)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(theme.etch)
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 27)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(hovering || presented ? theme.surface : .clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7)
                            .strokeBorder(presented ? theme.accent.opacity(0.55) : theme.line, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .overlay(alignment: .topTrailing) {
            if presented {
                OfficinaDropdownPanel(presented: $presented, hoveringTrigger: hovering) {
                    ForEach(actions) { item in
                        OfficinaDropdownRow(title: item.title, symbol: item.symbol, selected: false) {
                            withAnimation(
                                reduced ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.09)
                            ) {
                                presented = false
                            }
                            item.action()
                        }
                    }
                }
                .offset(y: 32)
                .transition(
                    reduced
                        ? .identity
                        : .opacity.combined(with: .scale(scale: 0.96, anchor: .topTrailing))
                )
            }
        }
        .zIndex(presented ? 50 : 0)
    }
}

private struct OfficinaDropdownPanel<Content: View>: View {
    @Environment(\.officina) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Binding var presented: Bool
    let hoveringTrigger: Bool
    @ViewBuilder let content: () -> Content
    @State private var hoveringPanel = false
    @State private var monitor: Any?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            content()
        }
        .padding(5)
        .frame(minWidth: 128)
        .background(
            RoundedRectangle(cornerRadius: 9)
                .fill(theme.canvas)
                .shadow(color: .black.opacity(theme.dark ? 0.42 : 0.14), radius: 14, y: 6)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .strokeBorder(theme.line, lineWidth: 1)
        )
        .onHover { hoveringPanel = $0 }
        .onAppear {
            monitor = NSEvent.addLocalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown, .keyDown]
            ) { event in
                if event.type == .keyDown {
                    if event.keyCode == 53 {
                        dismiss()
                        return nil
                    }
                    return event
                }
                if !hoveringPanel && !hoveringTrigger {
                    dismiss()
                }
                return event
            }
        }
        .onDisappear {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }
    }

    private func dismiss() {
        withAnimation(reduced ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.09)) {
            presented = false
        }
    }
}

private struct OfficinaDropdownRow: View {
    @Environment(\.officina) private var theme
    @State private var hovering = false

    let title: String
    var symbol: String?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 11))
                        .foregroundStyle(theme.muted)
                        .frame(width: 14)
                }
                Text(title)
                    .foregroundStyle(selected ? theme.accent : theme.ink)
                    .fontWeight(selected ? .semibold : .regular)
                    .monospacedDigit()
                Spacer(minLength: 14)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(theme.accent)
                }
            }
            .padding(.horizontal, 9)
            .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(hovering ? theme.slider : (selected ? theme.accent.opacity(0.1) : .clear))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
