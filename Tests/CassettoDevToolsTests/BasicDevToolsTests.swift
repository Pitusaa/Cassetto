import CassettoCore
import CassettoDevTools
import Foundation
import Testing

@Suite("Basic developer tools")
struct BasicDevToolsTests {
    let context = ToolContext()

    @Test func base64() async throws {
        let tool = Base64Tool()
        let encoded = try await tool.run(.init(input: "hello"), context: context)
        #expect(encoded.result == "aGVsbG8=")
        let decoded = try await tool.run(.init(input: "aGVsbG8", action: "decode"), context: context)
        #expect(decoded.result == "hello")
        let url = try await tool.run(.init(input: "࿿", urlSafe: true, omitPadding: true), context: context)
        #expect(url.result == "4L-_")
        #expect(
            try await tool.run(.init(input: url.result, action: "decode", urlSafe: true), context: context)
                .result == "࿿")
        await #expect(throws: ToolError.self) {
            try await tool.run(.init(input: "a===", action: "decode"), context: context)
        }
        await #expect(throws: ToolError.self) {
            try await tool.run(.init(input: "/w==", action: "decode"), context: context)
        }
        await #expect(throws: ToolError.self) {
            try await tool.run(.init(input: "a", action: "bad"), context: context)
        }
    }

    @Test func hashes() async throws {
        let tool = HashTool()
        let text = try await tool.run(.init(text: "abc"), context: context)
        #expect(text.digest == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(text.byteCount == 3)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try Data("abc".utf8).write(to: file)
        let result = try await tool.run(
            .init(algorithm: "md5", filePath: file.path, uppercase: true), context: context)
        #expect(result.digest == "900150983CD24FB0D6963F7D28E17F72")
        #expect(result.byteCount == 3)
        let sha512 = try await tool.run(.init(algorithm: "sha512", text: "abc"), context: context)
        #expect(
            sha512.digest
                == "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f"
        )
        await #expect(throws: ToolError.self) { try await tool.run(.init(), context: context) }
        await #expect(throws: ToolError.self) {
            try await tool.run(.init(text: "", filePath: file.path), context: context)
        }
        await #expect(throws: ToolError.self) {
            try await tool.run(.init(filePath: file.path + "-missing"), context: context)
        }
    }

    @Test func uuids() async throws {
        for version in ["v4", "v7"] {
            let result = try await UUIDTool().run(.init(version: version, count: 10), context: context)
            #expect(result.count == 10)
            for value in result.uuids {
                #expect(UUID(uuidString: value) != nil)
                let chars = Array(value)
                #expect(chars[14] == (version == "v4" ? "4" : "7"))
                #expect("89ab".contains(chars[19]))
            }
        }
        await #expect(throws: ToolError.self) { try await UUIDTool().run(.init(count: 0), context: context) }
        await #expect(throws: ToolError.self) {
            try await UUIDTool().run(.init(count: 101), context: context)
        }
        await #expect(throws: ToolError.self) {
            try await UUIDTool().run(.init(version: "v1"), context: context)
        }
    }
}
