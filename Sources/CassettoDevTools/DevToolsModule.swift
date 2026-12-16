import CassettoCore

public enum DevToolsModule {
    public static func allTools() -> [AnyCassettoTool] {
        [
            AnyCassettoTool(JSONTool()),
            AnyCassettoTool(Base64Tool()),
            AnyCassettoTool(HashTool()),
            AnyCassettoTool(UUIDTool()),
            AnyCassettoTool(JWTTool()),
            AnyCassettoTool(TimestampTool()),
        ]
    }
}
