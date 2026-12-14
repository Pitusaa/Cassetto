import CassettoCore
import CassettoMCP
import SwiftUI

@main
struct CassettoApp: App {
    private let registry = ToolRegistry.makeDefault()

    var body: some Scene {
        WindowGroup(CassettoInfo.name) {
            RootView(registry: registry)
                .frame(minWidth: 920, minHeight: 600)
        }
        .defaultSize(width: 1080, height: 700)
    }
}

private struct RootView: View {
    let registry: ToolRegistry

    @State private var selectedCategory: ToolCategory? = .developer
    @State private var selectedToolID: String?
    @State private var searchQuery = ""
    @State private var showingMCPConfig = false

    private var filteredTools: [AnyCassettoTool] {
        let base: [AnyCassettoTool]
        if searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let selectedCategory {
                base = registry.tools(in: selectedCategory)
            } else {
                base = registry.allTools()
            }
        } else {
            base = registry.search(searchQuery)
        }
        return base
    }

    private var selectedTool: AnyCassettoTool? {
        guard let selectedToolID else { return nil }
        return registry.tool(id: selectedToolID)
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selectedCategory) {
                Section("Categories") {
                    ForEach(ToolCategory.allCases) { category in
                        Label(category.displayName, systemImage: category.symbolName)
                            .tag(Optional(category))
                            .badge(registry.tools(in: category).count)
                    }
                }
            }
            .listStyle(.sidebar)
            .navigationTitle(CassettoInfo.name)
        } content: {
            Group {
                if filteredTools.isEmpty {
                    ContentUnavailableView {
                        Label("No Tools Yet", systemImage: selectedCategory?.symbolName ?? "tray")
                    } description: {
                        Text(
                            "Tools registered in \(selectedCategory?.displayName ?? "Cassetto") will appear here automatically."
                        )
                    }
                } else {
                    List(filteredTools, selection: $selectedToolID) { tool in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(tool.descriptor.name)
                                .font(.headline)
                            Text(tool.descriptor.summary)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        .padding(.vertical, 4)
                        .tag(tool.descriptor.id)
                    }
                }
            }
            .navigationTitle(selectedCategory?.displayName ?? "All Tools")
            .searchable(text: $searchQuery, prompt: "Search tools")
        } detail: {
            if let selectedTool {
                GenericToolView(tool: selectedTool)
                    .id(selectedTool.descriptor.id)
            } else {
                ContentUnavailableView {
                    Label("Select a Tool", systemImage: "wrench.and.screwdriver")
                } description: {
                    Text(
                        "Everything runs locally on your Mac. Use the sidebar, CLI (`cassetto`), or local MCP server."
                    )
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingMCPConfig = true
                } label: {
                    Label("MCP Setup", systemImage: "terminal")
                }
                .help("Show local MCP configuration")
            }
        }
        .sheet(isPresented: $showingMCPConfig) {
            MCPConfigSheet()
        }
    }
}
