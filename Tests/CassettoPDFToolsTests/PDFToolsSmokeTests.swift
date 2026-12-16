import CassettoCore
import CassettoPDFTools
import Testing

@Suite("CassettoPDFTools Module")
struct PDFToolsSmokeTests {
    @Test("Exposes all five Phase 2 PDF tools")
    func exposesAllPhaseTwoTools() {
        let ids = Set(PDFToolsModule.allTools().map(\.descriptor.id))
        #expect(
            ids == [
                "pdf.info",
                "pdf.merge",
                "pdf.split",
                "pdf.ocr",
                "pdf.export_images",
            ]
        )
    }
}
