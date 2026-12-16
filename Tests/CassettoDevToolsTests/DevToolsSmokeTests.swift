import CassettoCore
import CassettoDevTools
import Testing

@Suite("CassettoDevTools Module")
struct DevToolsSmokeTests {
    @Test("Exposes all six Phase 1 developer tools")
    func exposesAllPhaseOneTools() {
        let ids = Set(DevToolsModule.allTools().map(\.descriptor.id))
        #expect(
            ids == [
                "dev.json",
                "dev.base64",
                "dev.hash",
                "dev.uuid",
                "dev.jwt",
                "dev.timestamp",
            ]
        )
    }
}
