import CassettoPDFTools
import Testing

@Suite("CassettoPDFTools Module")
struct PDFToolsSmokeTests {
    @Test("Exposes PDF tools array")
    func moduleCompiles() {
        _ = PDFToolsModule.allTools()
    }
}
