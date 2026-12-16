import CassettoCore
import CassettoDevTools
import SwiftUI

struct JWTInspectorView: View {
    @Environment(\.officina) private var theme
    @Environment(\.appLanguage) private var language
    @State private var token = sample()
    @State private var result: JWTToolOutput?
    @State private var failure: String?
    @State private var hovered: Part?

    private enum Part: CaseIterable {
        case header
        case payload
        case signature

        func title(in language: AppLanguage) -> String {
            switch self {
            case .header: language.pick("Header", "Cabecera")
            case .payload: language.pick("Payload", "Datos")
            case .signature: language.pick("Signature", "Firma")
            }
        }
    }

    private static func sample() -> String {
        func encode(_ json: String) -> String {
            Data(json.utf8).base64EncodedString()
                .replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: "=", with: "")
        }
        let now = Int(Date().timeIntervalSince1970)
        let header = encode(#"{"alg":"HS256","typ":"JWT"}"#)
        let payload = encode(
            """
            {"sub":"demo","iss":"cassetto","aud":"local","iat":\(now-1200),"nbf":\(now-1200),"exp":\(now+2400)}
            """)
        return [header, payload, encode("firma de ejemplo")].joined(separator: ".")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text("Token").foregroundStyle(theme.muted)
                TextField(
                    language.pick("Paste a JWT or Bearer token…", "Pega un JWT o Bearer…"), text: $token
                )
                .textFieldStyle(.plain).font(OfficinaTheme.code)
                .autocorrectionDisabled().padding(9)
                .background(theme.surface, in: RoundedRectangle(cornerRadius: 7))
                Button(language.pick("Sample", "Ejemplo")) { token = Self.sample() }.buttonStyle(
                    OfficinaButton())
            }.frame(height: 66)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let result {
                        segments
                        cards(result)
                        claims(result)
                    } else if let failure {
                        Text(failure).foregroundStyle(theme.error).textSelection(.enabled)
                            .padding(16).frame(maxWidth: .infinity, alignment: .leading).recessed(theme)
                    }
                }
            }
            Label(
                language.pick(
                    "Signature not verified. Verify it before trusting these claims.",
                    "Firma sin verificar. Comprueba la firma antes de confiar en los datos."
                ),
                systemImage: "exclamationmark.shield"
            )
            .foregroundStyle(theme.muted).font(OfficinaTheme.caption).padding(.vertical, 14)
        }
        .padding(.horizontal, OfficinaTheme.inset)
        .task(id: token) { [token] in
            result = nil
            failure = nil
            hovered = nil
            guard !token.isEmpty else { return }
            do {
                try await Task.sleep(for: .milliseconds(150))
                while !Task.isCancelled {
                    let decoded = try await JWTTool().run(.init(token: token), context: ToolContext())
                    try Task.checkCancellation()
                    result = decoded
                    let now = Date().timeIntervalSince1970
                    let boundary = [decoded.notBeforeUnix, decoded.expiresAtUnix].compactMap { $0 }
                        .map { Double($0) - now }.filter { $0 > 0 }.min()
                    try await Task.sleep(for: .seconds(min(30, boundary ?? 30)))
                }
            } catch {
                if !Task.isCancelled { failure = error.localizedDescription }
            }
        }
    }

    private func tone(_ part: Part) -> Color {
        switch part {
        case .header: theme.key
        case .payload: theme.string
        case .signature: theme.boolean
        }
    }

    private func highlighted(_ part: Part) -> Color {
        hovered == part ? tone(part).opacity(0.12) : .clear
    }

    private func hover(_ part: Part, _ inside: Bool) {
        if inside { hovered = part } else if hovered == part { hovered = nil }
    }

    private var segments: some View {
        let compact = token.split(whereSeparator: \.isWhitespace).last ?? ""
        let parts = compact.split(separator: ".", omittingEmptySubsequences: false)
        return HStack(spacing: 0) {
            ForEach(Array(Part.allCases.enumerated()), id: \.element) { index, part in
                ScrollView {
                    Text(parts.indices.contains(index) ? String(parts[index]) : "")
                        .font(OfficinaTheme.code).lineSpacing(4).textSelection(.enabled)
                        .foregroundStyle(tone(part))
                        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                }
                .accessibilityLabel(part.title(in: language))
                .background(highlighted(part))
                .onHover { hover(part, $0) }
                if part != .signature { Text(".").font(OfficinaTheme.code) }
            }
        }.frame(height: 102).recessed(theme)
    }

    private func cards(_ output: JWTToolOutput) -> some View {
        HStack(spacing: 0) {
            ForEach(Part.allCases, id: \.self) { part in
                if part != .header { theme.line.frame(width: 1) }
                let content = decoded(part, output)
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(part.title(in: language)).fontWeight(.semibold).foregroundStyle(tone(part))
                        Spacer(minLength: 2)
                        if part == .payload { CopyButton(text: content) }
                    }.frame(height: 52)
                    ScrollView {
                        Text(content).font(OfficinaTheme.caption.monospaced()).lineSpacing(4)
                            .foregroundStyle(part == .signature ? theme.boolean : theme.muted)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.bottom, 12)
                    }
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity)
                .background(highlighted(part))
                .onHover { hover(part, $0) }
            }
        }.frame(height: 214).recessed(theme)
    }

    private func decoded(_ part: Part, _ output: JWTToolOutput) -> String {
        switch part {
        case .header: (try? output.header.toJSONString(prettyPrinted: true)) ?? "—"
        case .payload: (try? output.payload.toJSONString(prettyPrinted: true)) ?? "—"
        case .signature:
            output.signature.isEmpty ? language.pick("Unsigned", "Sin firma") : output.signature
        }
    }

    private func claims(_ output: JWTToolOutput) -> some View {
        let parsedStatus = JWTTool.Status(rawValue: output.status)
        let color: Color =
            switch parsedStatus {
            case .valid: theme.success
            case .expired: theme.error
            default: theme.accent
            }
        let statusLabel: String =
            switch parsedStatus {
            case .valid: language.pick("Valid", "Vigente")
            case .expired: language.pick("Expired", "Caducado")
            case .notYetValid: language.pick("Not yet valid", "Aún no vigente")
            case .noExpiration: language.pick("No expiration", "Sin caducidad")
            case nil: output.status
            }
        return HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                claim(language.pick("Algorithm", "Algoritmo"), output.algorithm)
                claim(language.pick("Issuer", "Emisor"), output.issuer)
                claim(language.pick("Subject", "Asunto"), output.subject)
                claim(language.pick("Audience", "Destinatario"), output.audience?.joined(separator: ", "))
            }.frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(language.pick("Status", "Estado")).foregroundStyle(theme.muted)
                    Text(statusLabel).fontWeight(.medium).foregroundStyle(color)
                        .padding(.horizontal, 8).padding(.vertical, 3).background(
                            color.opacity(0.1), in: Capsule())
                }
                claim(language.pick("Issued", "Emitido"), output.issuedAt)
                claim(language.pick("Valid from", "Válido desde"), output.notBefore)
                claim(language.pick("Expires", "Caduca"), output.expiresAt)
            }
        }.font(OfficinaTheme.caption).padding(.horizontal, 6).padding(.vertical, 4)
    }

    private func claim(_ key: String, _ value: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(key).foregroundStyle(theme.muted)
            Text(value ?? "—").textSelection(.enabled)
        }.monospaced()
    }
}
