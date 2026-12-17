import CassettoCore
import CassettoDevTools
import CassettoPDFTools
import SwiftUI

@main
struct CassettoApp: App {
    private let registry = ToolRegistry(tools: DevToolsModule.allTools() + PDFToolsModule.allTools())
    @AppStorage("appearance") private var finish = Finish.system
    @AppStorage("appLanguage") private var language = AppLanguage.english

    var body: some Scene {
        WindowGroup(CassettoInfo.name) {
            RootView(registry: registry, finish: $finish, language: $language)
                .preferredColorScheme(finish.scheme)
                .environment(\.appLanguage, language)
                .frame(minWidth: 920, minHeight: 600)
        }
        .defaultSize(width: 1080, height: 700)
        .windowStyle(.hiddenTitleBar)
    }
}

private struct RootView: View {
    let registry: ToolRegistry
    @Binding var finish: Finish
    @Binding var language: AppLanguage
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @AppStorage("pinnedTools") private var favorites = ""
    @State private var category: ToolCategory? = .developer
    @State private var selected = "dev.json"
    @State private var expanded = true
    @State private var searching = false
    @State private var configuration = false

    private var theme: OfficinaTheme { OfficinaTheme(dark: scheme == .dark) }
    private var pins: Set<String> { Set(favorites.split(separator: ",").map(String.init)) }
    private var tools: [AnyCassettoTool] {
        if let category { return registry.tools(in: category) }
        return registry.allTools().filter { pins.contains($0.id) }
    }

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                topBar.zIndex(20)
                theme.line.frame(height: 1)
                HStack(spacing: 0) {
                    rail
                    theme.line.frame(width: 1)
                    HStack(spacing: 0) {
                        toolList
                        theme.line.frame(width: 1)
                    }
                    .frame(width: 211, alignment: .trailing)
                    .opacity(expanded ? 1 : 0)
                    .frame(width: expanded ? 211 : 0, alignment: .trailing)
                    .clipped()
                    .allowsHitTesting(expanded)
                    .accessibilityHidden(!expanded)
                    workspace.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .disabled(searching)
            .accessibilityHidden(searching)
            if searching {
                CommandDrawerView(registry: registry, presented: $searching) { tool in
                    category = tool.descriptor.category
                    selected = tool.id
                    withAnimation(reduced ? nil : .spring(duration: 0.24, bounce: 0)) { expanded = true }
                }
            }
        }
        .background(theme.canvas.ignoresSafeArea())
        .sheet(isPresented: $configuration) {
            SettingsView(finish: $finish, language: $language)
                .preferredColorScheme(finish.scheme)
                .environment(\.officina, theme)
        }
        .foregroundStyle(theme.ink)
        .tint(theme.key)
        .environment(\.officina, theme)
        .transaction { if reduced { $0.disablesAnimations = true } }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "tray.full").font(.system(size: 21))
            Text(CassettoInfo.name).font(.system(size: 18, weight: .bold)).tracking(-0.55)
            Button {
                withAnimation(reduced ? nil : .spring(duration: 0.24, bounce: 0)) { expanded.toggle() }
            } label: {
                Image(systemName: "sidebar.left")
            }
            .keyboardShortcut("b")
            .accessibilityLabel(language.pick("Show or hide tools list", "Mostrar u ocultar herramientas"))
            .help(language.pick("Show or hide tools list (⌘B)", "Mostrar u ocultar herramientas (⌘B)"))
            Spacer()
            Button {
                searching = true
            } label: {
                HStack {
                    Label(language.pick("Tools", "Herramientas"), systemImage: "magnifyingglass")
                    Spacer()
                    Text("⌘K").font(OfficinaTheme.caption)
                }.frame(width: 165, height: 32)
            }
            .background(theme.surface, in: RoundedRectangle(cornerRadius: 7))
            .keyboardShortcut("k")
            Spacer()
        }
        .buttonStyle(OfficinaButton())
        .padding(.horizontal, 20).frame(height: 64)
    }

    private var rail: some View {
        VStack(spacing: 8) {
            railButton(nil)
            theme.line.frame(width: 26, height: 1)
            ForEach(ToolCategory.allCases) { railButton($0) }
            Spacer()
            theme.line.frame(width: 26, height: 1)
            Button {
                configuration = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(configuration ? theme.accent : theme.muted)
                    .frame(width: 20, height: 36)
            }
            .buttonStyle(OfficinaButton())
            .background(
                configuration ? theme.accent.opacity(0.09) : .clear, in: RoundedRectangle(cornerRadius: 8)
            )
            .frame(width: 52)
            .keyboardShortcut(",")
            .accessibilityLabel(language.pick("Settings", "Configuración"))
            .help(language.pick("Settings (⌘,)", "Configuración (⌘,)"))
        }.padding(.top, 14).padding(.bottom, 12).frame(width: 52)
    }

    private func railButton(_ item: ToolCategory?) -> some View {
        let active = category == item
        let empty = item.map { registry.tools(in: $0).isEmpty } ?? false
        let name = item?.localizedTitle(in: language) ?? language.pick("Favorites", "Favoritos")
        return Button {
            category = item
            withAnimation(reduced ? nil : .spring(duration: 0.24, bounce: 0)) { expanded = true }
            if !tools.contains(where: { $0.id == selected }), let first = tools.first { selected = first.id }
        } label: {
            Image(systemName: item?.symbolName ?? "star")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(active ? theme.accent : theme.muted)
                .frame(width: 20, height: 36)
        }
        .buttonStyle(OfficinaButton()).disabled(empty)
        .background(active ? theme.accent.opacity(0.09) : .clear, in: RoundedRectangle(cornerRadius: 8))
        .frame(width: 52)
        .overlay(alignment: .leading) {
            if active { Capsule().fill(theme.accent).frame(width: 3, height: 20) }
        }
        .accessibilityLabel(name).accessibilityAddTraits(active ? .isSelected : [])
        .help(empty ? "\(name) · \(language.pick("Coming soon", "Próximamente"))" : name)
    }

    private var toolList: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    Text(category?.localizedTitle(in: language) ?? language.pick("Favorites", "Favoritos"))
                        .font(OfficinaTheme.caption.weight(.semibold)).foregroundStyle(theme.muted)
                        .padding(.horizontal, 10).frame(height: 38)
                    if tools.isEmpty {
                        Text(
                            language.pick(
                                "Star a tool to pin it here.",
                                "Marca una herramienta con ★ para verla aquí."
                            )
                        )
                        .foregroundStyle(theme.muted).padding(10)
                    }
                    ForEach(Array(tools.enumerated()), id: \.element.id) { index, tool in
                        row(tool, index: index).id(tool.id)
                    }
                }.padding(9)
            }
            .onChange(of: selected, initial: true) { reader.scrollTo(selected) }
        }.frame(width: 210)
    }

    private func row(_ tool: AnyCassettoTool, index: Int) -> some View {
        let active = selected == tool.id
        let pinned = pins.contains(tool.id)
        return HStack(spacing: 0) {
            Button {
                selected = tool.id
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: tool.symbol).frame(width: 17)
                    Text(tool.displayTitle(in: language)).lineLimit(1).fontWeight(.medium)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(active ? theme.accent : theme.ink)
                .frame(height: 36).contentShape(Rectangle())
            }
            .keyboardShortcut(index < 9 ? KeyboardShortcut(KeyEquivalent(Character(String(index + 1)))) : nil)
            .help(
                index < 9
                    ? "\(tool.friendlySummary(in: language))  ⌘\(index+1)"
                    : tool.friendlySummary(in: language)
            )
            .accessibilityAddTraits(active ? .isSelected : [])
            Button {
                var ids = pins
                if pinned { ids.remove(tool.id) } else { ids.insert(tool.id) }
                favorites = ids.sorted().joined(separator: ",")
            } label: {
                Image(systemName: pinned ? "star.fill" : "star").font(.caption)
                    .foregroundStyle(pinned ? theme.accent : theme.etch)
            }
            .accessibilityLabel(language.pick("Favorite", "Favorito"))
            .accessibilityAddTraits(pinned ? .isSelected : [])
            .help(
                pinned
                    ? language.pick("Remove from favorites", "Quitar de favoritos")
                    : language.pick("Add to favorites", "Añadir a favoritos")
            )
        }
        .buttonStyle(OfficinaButton())
        .background(active ? theme.accent.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder private var workspace: some View {
        if let tool = registry.tool(id: selected) {
            switch selected {
            case "dev.json": JSONWorkbenchView()
            case "dev.jwt": JWTInspectorView()
            case "pdf.merge": PDFMergeView()
            case "pdf.ocr": PDFOCRView()
            default: GenericToolView(tool: tool).id(selected)
            }
        }
    }
}
