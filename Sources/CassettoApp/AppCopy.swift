import CassettoCore
import Foundation
import SwiftUI

enum AppLanguage: String, CaseIterable, Sendable {
    case english = "en"
    case spanish = "es"

    var shortLabel: String {
        switch self {
        case .english: "EN"
        case .spanish: "ES"
        }
    }

    var displayName: String {
        switch self {
        case .english: "English"
        case .spanish: "Español"
        }
    }

    func pick(_ english: String, _ spanish: String) -> String {
        self == .english ? english : spanish
    }
}

extension EnvironmentValues {
    @Entry var appLanguage = AppLanguage.english
}

extension Finish {
    func title(in language: AppLanguage) -> String {
        switch self {
        case .system: language.pick("System", "Sistema")
        case .nocturno: language.pick("Dark", "Oscuro")
        case .porcelana: language.pick("Light", "Claro")
        }
    }
}

extension ToolCategory {
    func localizedTitle(in language: AppLanguage) -> String {
        switch self {
        case .documents: language.pick("Documents & PDF", "Documentos y PDF")
        case .media: language.pick("Video & Audio", "Vídeo y audio")
        case .images: language.pick("Images", "Imágenes")
        case .text: language.pick("Text & Voice", "Texto y voz")
        case .developer: language.pick("Developer", "Desarrollo")
        case .files: language.pick("Files", "Archivos")
        }
    }
}

extension AnyCassettoTool {
    func displayTitle(in language: AppLanguage) -> String {
        switch id {
        case "dev.json": language.pick("Format JSON", "Formatear JSON")
        case "dev.jwt": language.pick("Inspect JWT", "Inspeccionar JWT")
        case "dev.base64": "Base64"
        case "dev.hash": language.pick("File & Text Hash", "Huella digital (Hash)")
        case "dev.uuid": language.pick("Generate UUID", "Generar UUID")
        case "dev.timestamp": language.pick("Dates & Timestamps", "Fechas y marcas de tiempo")
        case "pdf.info": language.pick("PDF Details", "Información del PDF")
        case "pdf.merge": language.pick("Merge PDFs", "Unir PDFs")
        case "pdf.split": language.pick("Split PDF", "Dividir PDF")
        case "pdf.ocr": language.pick("Extract Text (OCR)", "Extraer texto (OCR)")
        case "pdf.export_images": language.pick("PDF to Images", "PDF a imágenes")
        default: descriptor.name
        }
    }

    func friendlySummary(in language: AppLanguage) -> String {
        switch id {
        case "dev.json":
            language.pick(
                "Format, minify, and check JSON text for errors.",
                "Ordena, comprime y comprueba si un texto JSON tiene errores."
            )
        case "dev.jwt":
            language.pick(
                "Inspect the contents and expiration of a JWT token.",
                "Muestra el contenido y la caducidad de un token JWT."
            )
        case "dev.base64":
            language.pick(
                "Encode or decode text using Base64.",
                "Codifica o decodifica texto en formato Base64."
            )
        case "dev.hash":
            language.pick(
                "Compute a verification fingerprint for text or a file.",
                "Calcula la huella de verificación de un texto o archivo."
            )
        case "dev.uuid":
            language.pick(
                "Create unique identifiers ready to copy.",
                "Crea identificadores únicos listos para copiar."
            )
        case "dev.timestamp":
            language.pick(
                "Convert timestamps into readable dates and back.",
                "Convierte marcas de tiempo en fechas legibles y viceversa."
            )
        case "pdf.info":
            language.pick(
                "Check page count, file size, and details of a PDF.",
                "Consulta cuántas páginas, tamaño y datos tiene un documento PDF."
            )
        case "pdf.merge":
            language.pick(
                "Combine multiple PDF files into a single document.",
                "Combina varios documentos PDF en un único archivo."
            )
        case "pdf.split":
            language.pick(
                "Split a PDF into individual pages or selected ranges.",
                "Separa un PDF en páginas sueltas o extrae rangos concretos."
            )
        case "pdf.ocr":
            language.pick(
                "Recognize text from a scanned PDF locally on your Mac.",
                "Reconoce el texto de un PDF escaneado directamente en tu Mac."
            )
        case "pdf.export_images":
            language.pick(
                "Save PDF pages as PNG or JPEG images.",
                "Convierte las páginas de un PDF en imágenes PNG o JPEG."
            )
        default:
            descriptor.summary
        }
    }

    var symbol: String {
        switch id {
        case "dev.json": "curlybraces"
        case "dev.jwt": "lock.shield"
        case "dev.hash": "number"
        case "dev.timestamp": "clock"
        case "dev.uuid": "touchid"
        case "dev.base64": "chevron.left.forwardslash.chevron.right"
        case "pdf.info": "doc.text.magnifyingglass"
        case "pdf.merge": "doc.on.doc"
        case "pdf.split": "scissors"
        case "pdf.ocr": "text.viewfinder"
        case "pdf.export_images": "photo.stack"
        default: descriptor.category.symbolName
        }
    }

    func matches(query: String, in language: AppLanguage) -> Bool {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        guard !normalized.isEmpty else { return true }

        let fields =
            [
                displayTitle(in: .english),
                displayTitle(in: .spanish),
                friendlySummary(in: language),
                descriptor.category.localizedTitle(in: .english),
                descriptor.category.localizedTitle(in: .spanish),
                descriptor.name,
                descriptor.summary,
                id,
            ] + descriptor.keywords

        return fields.contains { field in
            field.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
                .contains(normalized)
        }
    }
}

enum AppCopy {
    static func parameterTitle(toolID: String, parameter: ToolParameter, in language: AppLanguage) -> String {
        switch (toolID, parameter.name) {
        case (_, "inputPath"): language.pick("PDF File", "Archivo PDF")
        case (_, "outputDirectory"): language.pick("Destination Folder", "Carpeta de destino")
        case (_, "overwrite"): language.pick("Replace existing files", "Reemplazar si ya existen")
        case (_, "prefix"): language.pick("File name prefix (optional)", "Nombre base (opcional)")
        case (_, "pages"): language.pick("Pages (optional)", "Páginas (opcional)")
        case ("pdf.split", "mode"): language.pick("Split mode", "Cómo dividirlo")
        case ("pdf.split", "ranges"): language.pick("Page ranges", "Rangos de páginas")
        case ("pdf.export_images", "format"): language.pick("Image format", "Formato de imagen")
        case ("pdf.export_images", "dpi"): language.pick("Image quality (DPI)", "Calidad de imagen (DPI)")
        case ("pdf.export_images", "jpegQuality"): language.pick("JPEG quality", "Calidad JPEG")
        case ("dev.base64", "input"): language.pick("Text", "Texto")
        case ("dev.base64", "action"): language.pick("Action", "Acción")
        case ("dev.base64", "urlSafe"):
            language.pick("Web-safe links (URL-safe)", "Compatible con enlaces (URL-safe)")
        case ("dev.base64", "omitPadding"): language.pick("Omit trailing '='", "Sin signos '=' al final")
        case ("dev.hash", "algorithm"): language.pick("Algorithm", "Algoritmo")
        case ("dev.hash", "text"): language.pick("Text", "Texto")
        case ("dev.hash", "filePath"): language.pick("Or choose a file", "O elige un archivo")
        case ("dev.hash", "uppercase"): language.pick("Uppercase result", "Resultado en mayúsculas")
        case ("dev.uuid", "version"): language.pick("Identifier type", "Tipo de identificador")
        case ("dev.uuid", "count"): language.pick("Quantity", "Cantidad")
        case ("dev.uuid", "uppercase"): language.pick("Uppercase", "En mayúsculas")
        case ("dev.timestamp", "input"): language.pick("Date or Unix timestamp", "Fecha o número Unix")
        case ("dev.timestamp", "timezone"): language.pick("Time zone", "Zona horaria")
        default: parameter.title
        }
    }

    static func parameterDescription(
        toolID: String, parameter: ToolParameter, in language: AppLanguage
    ) -> String {
        switch (toolID, parameter.name) {
        case (_, "inputPath"):
            language.pick(
                "Drop a PDF file here or click Choose…",
                "Arrastra aquí un archivo PDF o pulsa «Elegir…»."
            )
        case (_, "outputDirectory"):
            language.pick(
                "Folder where generated files will be saved.",
                "Carpeta donde se guardarán los archivos generados."
            )
        case (_, "overwrite"):
            language.pick(
                "When off, existing files with the same name are kept safe.",
                "Si está desactivado, evita sobreescribir archivos que ya existan."
            )
        case (_, "prefix"):
            language.pick(
                "Leave empty to reuse the original file name.",
                "Si lo dejas vacío se usará el nombre del archivo original."
            )
        case (_, "pages"):
            language.pick(
                "Example: 1-3, 5. Leave empty to include all pages.",
                "Ejemplo: 1-3, 5. Déjalo vacío para procesar todas las páginas."
            )
        case ("pdf.split", "mode"):
            language.pick(
                "Extract custom ranges or save each page as its own PDF.",
                "Elige si quieres extraer rangos o separar cada página en un archivo."
            )
        case ("pdf.split", "ranges"):
            language.pick(
                "Example: 1-2, 4, 6-8 (only needed when splitting by ranges).",
                "Ejemplo: 1-2, 4, 6-8 (solo necesario si divides por rangos)."
            )
        case ("pdf.export_images", "format"):
            language.pick(
                "PNG keeps crisp quality; JPEG creates smaller files.",
                "PNG conserva máxima nitidez; JPEG ocupa menos espacio."
            )
        case ("pdf.export_images", "dpi"):
            language.pick(
                "150 is great for screens; 300 is ideal for printing.",
                "150 es buena calidad para pantalla; 300 es ideal para imprimir."
            )
        case ("pdf.export_images", "jpegQuality"):
            language.pick(
                "Value between 0.1 and 1.0 (JPEG only).",
                "Valor entre 0.1 y 1.0 (solo se aplica a JPEG)."
            )
        case ("dev.base64", "input"):
            language.pick(
                "Paste the text you want to convert.",
                "Pega aquí el texto que quieres transformar."
            )
        case ("dev.base64", "action"):
            language.pick(
                "Encode plain text into Base64 or decode it back.",
                "Elige si quieres codificar a Base64 o recuperar el texto original."
            )
        case ("dev.base64", "urlSafe"):
            language.pick(
                "Replaces + and / so the output works safely in URLs.",
                "Sustituye los caracteres + y / para usarlo en direcciones web."
            )
        case ("dev.base64", "omitPadding"):
            language.pick(
                "Removes trailing padding characters when encoding.",
                "Quita el relleno final al codificar."
            )
        case ("dev.hash", "algorithm"):
            language.pick(
                "SHA-256 is the recommended standard for verifying files.",
                "SHA-256 es el estándar recomendado para verificar archivos."
            )
        case ("dev.hash", "text"):
            language.pick(
                "Enter text here, or leave empty to pick a file below.",
                "Escribe texto aquí, o déjalo vacío si prefieres elegir un archivo abajo."
            )
        case ("dev.hash", "filePath"):
            language.pick(
                "Drop any file here or click Choose…",
                "Arrastra un archivo aquí o pulsa «Elegir…»."
            )
        case ("dev.hash", "uppercase"):
            language.pick(
                "Format the resulting hash in uppercase letters.",
                "Muestra el código resultante en mayúsculas."
            )
        case ("dev.uuid", "version"):
            language.pick(
                "v4 is fully random; v7 sorts naturally by creation time.",
                "v4 es totalmente aleatorio; v7 se ordena por fecha."
            )
        case ("dev.uuid", "count"):
            language.pick(
                "How many identifiers to generate (1 to 100).",
                "Cuántos identificadores generar (entre 1 y 100)."
            )
        case ("dev.uuid", "uppercase"):
            language.pick(
                "Output identifiers in uppercase letters.",
                "Muestra los identificadores en mayúsculas."
            )
        case ("dev.timestamp", "input"):
            language.pick(
                "Type 'now', a Unix number, or a date (e.g. 2026-12-16T10:00:00Z).",
                "Escribe «now», un número Unix o una fecha (ej. 2026-12-16T10:00:00Z)."
            )
        case ("dev.timestamp", "timezone"):
            language.pick(
                "For example: Europe/Madrid, America/New_York, UTC, or local.",
                "Por ejemplo: Europe/Madrid, UTC o local."
            )
        default: parameter.description
        }
    }

    static func choiceLabel(
        toolID: String, parameterName: String, value: String, in language: AppLanguage
    ) -> String {
        switch (toolID, parameterName, value) {
        case ("pdf.split", "mode", "ranges"): language.pick("By ranges", "Por rangos")
        case ("pdf.split", "mode", "every_page"): language.pick("Every page", "Cada página")
        case ("pdf.export_images", "format", "png"): "PNG"
        case ("pdf.export_images", "format", "jpeg"): "JPEG"
        case ("dev.base64", "action", "encode"): language.pick("Encode", "Codificar")
        case ("dev.base64", "action", "decode"): language.pick("Decode", "Decodificar")
        case ("dev.hash", "algorithm", "sha256"): "SHA-256"
        case ("dev.hash", "algorithm", "sha512"): "SHA-512"
        case ("dev.hash", "algorithm", "md5"): "MD5"
        case ("dev.uuid", "version", "v4"): language.pick("Random (v4)", "Aleatorio (v4)")
        case ("dev.uuid", "version", "v7"): language.pick("Time-sorted (v7)", "Por fecha (v7)")
        default: value
        }
    }

    static func fieldLabel(_ key: String, in language: AppLanguage) -> String {
        switch key {
        case "result": language.pick("Result", "Resultado")
        case "digest": language.pick("Fingerprint", "Huella")
        case "algorithm": language.pick("Algorithm", "Algoritmo")
        case "byteCount": language.pick("Size", "Tamaño")
        case "uuids": language.pick("Identifiers", "Identificadores")
        case "version": language.pick("Version", "Versión")
        case "count": language.pick("Count", "Cantidad")
        case "formattedInTimezone": language.pick("Date in selected time zone", "Fecha en la zona elegida")
        case "iso8601UTC": language.pick("UTC date (ISO-8601)", "Fecha UTC (ISO-8601)")
        case "unixSeconds": language.pick("Unix (seconds)", "Unix (segundos)")
        case "unixMilliseconds": language.pick("Unix (milliseconds)", "Unix (milisegundos)")
        case "relativeToNow": language.pick("Relative time", "Diferencia")
        case "timezone": language.pick("Time zone", "Zona horaria")
        case "inputFormat": language.pick("Detected format", "Formato detectado")
        case "pageCount": language.pick("Pages", "Páginas")
        case "fileSizeBytes": language.pick("File size", "Tamaño del archivo")
        case "isEncrypted": language.pick("Encrypted", "Cifrado")
        case "isLocked": language.pick("Locked", "Bloqueado")
        case "pdfVersion": language.pick("PDF version", "Versión PDF")
        case "title": language.pick("Title", "Título")
        case "author": language.pick("Author", "Autor")
        case "subject": language.pick("Subject", "Asunto")
        case "creator": language.pick("Created with", "Creado con")
        case "producer": language.pick("Generated by", "Generado por")
        case "firstPageWidthPoints": language.pick("Width (1st page)", "Ancho (1.ª pág.)")
        case "firstPageHeightPoints": language.pick("Height (1st page)", "Alto (1.ª pág.)")
        case "uniformPageSize": language.pick("Uniform page size", "Todas las páginas iguales")
        case "exportedCount": language.pick("Images created", "Imágenes creadas")
        case "fileCount": language.pick("Files created", "Archivos creados")
        case "totalPagesWritten": language.pick("Pages saved", "Páginas guardadas")
        case "format": language.pick("Format", "Formato")
        case "dpi": language.pick("Quality (DPI)", "Calidad (DPI)")
        default: key
        }
    }

    static func formattedValue(key: String, value: JSONValue, in language: AppLanguage) -> String {
        switch value {
        case .bool(let flag):
            return flag ? language.pick("Yes", "Sí") : "No"
        case .integer(let number):
            if key == "fileSizeBytes" || key == "byteCount" {
                return ByteCountFormatter.string(fromByteCount: number, countStyle: .file)
            }
            return String(number)
        case .number(let number):
            if key == "firstPageWidthPoints" || key == "firstPageHeightPoints" {
                return String(format: "%.0f pt", number)
            }
            return String(number)
        case .string(let text):
            if key == "relativeToNow" { return translated(text, in: language) }
            if key == "inputFormat" {
                switch text {
                case "now": return language.pick("Current time", "Hora actual")
                case "unixSeconds": return language.pick("Unix seconds", "Segundos Unix")
                case "unixMilliseconds": return language.pick("Unix milliseconds", "Milisegundos Unix")
                case "iso8601": return "ISO 8601"
                case "rfc2822": return "RFC 2822"
                default: return text
                }
            }
            return text
        case .array(let items):
            return items.compactMap(\.stringValue).joined(separator: "\n")
        case .null:
            return "—"
        case .object:
            return (try? value.toJSONString(prettyPrinted: true)) ?? "—"
        }
    }
}
