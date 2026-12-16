import CassettoCore

public enum PDFToolsModule {
    public static func allTools() -> [AnyCassettoTool] {
        [
            AnyCassettoTool(PDFInfoTool()),
            AnyCassettoTool(PDFMergeTool()),
            AnyCassettoTool(PDFSplitTool()),
            AnyCassettoTool(PDFOCRTool()),
            AnyCassettoTool(PDFExportImagesTool()),
        ]
    }
}
