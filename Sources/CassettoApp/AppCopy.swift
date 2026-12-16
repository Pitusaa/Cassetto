import CassettoCore
import Foundation

extension ToolCategory {
    var localizedTitle: String {
        switch self {
        case .documents: "Documentos y PDF"
        case .media: "Vídeo y audio"
        case .images: "Imágenes"
        case .text: "Texto y voz"
        case .developer: "Desarrollo"
        case .files: "Archivos"
        }
    }
}

extension AnyCassettoTool {
    var displayTitle: String {
        switch id {
        case "dev.json": "Formatear JSON"
        case "dev.jwt": "Inspeccionar JWT"
        case "dev.base64": "Base64"
        case "dev.hash": "Huella digital (Hash)"
        case "dev.uuid": "Generar UUID"
        case "dev.timestamp": "Fechas y marcas de tiempo"
        case "pdf.info": "Información del PDF"
        case "pdf.merge": "Unir PDFs"
        case "pdf.split": "Dividir PDF"
        case "pdf.ocr": "Extraer texto (OCR)"
        case "pdf.export_images": "PDF a imágenes"
        default: descriptor.name
        }
    }

    var friendlySummary: String {
        switch id {
        case "dev.json":
            "Ordena, comprime y comprueba si un texto JSON tiene errores."
        case "dev.jwt":
            "Muestra el contenido y la caducidad de un token JWT."
        case "dev.base64":
            "Codifica o decodifica texto en formato Base64."
        case "dev.hash":
            "Calcula la huella de verificación de un texto o archivo."
        case "dev.uuid":
            "Crea identificadores únicos listos para copiar."
        case "dev.timestamp":
            "Convierte marcas de tiempo en fechas legibles y viceversa."
        case "pdf.info":
            "Consulta cuántas páginas, tamaño y datos tiene un documento PDF."
        case "pdf.merge":
            "Combina varios documentos PDF en un único archivo."
        case "pdf.split":
            "Separa un PDF en páginas sueltas o extrae rangos concretos."
        case "pdf.ocr":
            "Reconoce el texto de un PDF escaneado directamente en tu Mac."
        case "pdf.export_images":
            "Convierte las páginas de un PDF en imágenes PNG o JPEG."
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

    func matches(query: String) -> Bool {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        guard !normalized.isEmpty else { return true }

        let fields =
            [
                displayTitle,
                friendlySummary,
                descriptor.category.localizedTitle,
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
    static func parameterTitle(toolID: String, parameter: ToolParameter) -> String {
        switch (toolID, parameter.name) {
        case (_, "inputPath"): "Archivo PDF"
        case (_, "outputDirectory"): "Carpeta de destino"
        case (_, "overwrite"): "Reemplazar si ya existen"
        case (_, "prefix"): "Nombre base (opcional)"
        case (_, "pages"): "Páginas (opcional)"
        case ("pdf.split", "mode"): "Cómo dividirlo"
        case ("pdf.split", "ranges"): "Rangos de páginas"
        case ("pdf.export_images", "format"): "Formato de imagen"
        case ("pdf.export_images", "dpi"): "Calidad de imagen (DPI)"
        case ("pdf.export_images", "jpegQuality"): "Calidad JPEG"
        case ("dev.base64", "input"): "Texto"
        case ("dev.base64", "action"): "Acción"
        case ("dev.base64", "urlSafe"): "Compatible con enlaces (URL-safe)"
        case ("dev.base64", "omitPadding"): "Sin signos '=' al final"
        case ("dev.hash", "algorithm"): "Algoritmo"
        case ("dev.hash", "text"): "Texto"
        case ("dev.hash", "filePath"): "O elige un archivo"
        case ("dev.hash", "uppercase"): "Resultado en mayúsculas"
        case ("dev.uuid", "version"): "Tipo de identificador"
        case ("dev.uuid", "count"): "Cantidad"
        case ("dev.uuid", "uppercase"): "En mayúsculas"
        case ("dev.timestamp", "input"): "Fecha o número Unix"
        case ("dev.timestamp", "timezone"): "Zona horaria"
        default: parameter.title
        }
    }

    static func parameterDescription(toolID: String, parameter: ToolParameter) -> String {
        switch (toolID, parameter.name) {
        case (_, "inputPath"): "Arrastra aquí un archivo PDF o pulsa «Elegir…»."
        case (_, "outputDirectory"): "Carpeta donde se guardarán los archivos generados."
        case (_, "overwrite"): "Si está desactivado, evita sobreescribir archivos que ya existan."
        case (_, "prefix"): "Si lo dejas vacío se usará el nombre del archivo original."
        case (_, "pages"): "Ejemplo: 1-3, 5. Déjalo vacío para procesar todas las páginas."
        case ("pdf.split", "mode"): "Elige si quieres extraer rangos o separar cada página en un archivo."
        case ("pdf.split", "ranges"): "Ejemplo: 1-2, 4, 6-8 (solo necesario si divides por rangos)."
        case ("pdf.export_images", "format"): "PNG conserva máxima nitidez; JPEG ocupa menos espacio."
        case ("pdf.export_images", "dpi"): "150 es buena calidad para pantalla; 300 es ideal para imprimir."
        case ("pdf.export_images", "jpegQuality"): "Valor entre 0.1 y 1.0 (solo se aplica a JPEG)."
        case ("dev.base64", "input"): "Pega aquí el texto que quieres transformar."
        case ("dev.base64", "action"): "Elige si quieres codificar a Base64 o recuperar el texto original."
        case ("dev.base64", "urlSafe"): "Sustituye los caracteres + y / para usarlo en direcciones web."
        case ("dev.base64", "omitPadding"): "Quita el relleno final al codificar."
        case ("dev.hash", "algorithm"): "SHA-256 es el estándar recomendado para verificar archivos."
        case ("dev.hash", "text"): "Escribe texto aquí, o déjalo vacío si prefieres elegir un archivo abajo."
        case ("dev.hash", "filePath"): "Arrastra un archivo aquí o pulsa «Elegir…»."
        case ("dev.hash", "uppercase"): "Muestra el código resultante en mayúsculas."
        case ("dev.uuid", "version"): "v4 es totalmente aleatorio; v7 se ordena por fecha."
        case ("dev.uuid", "count"): "Cuántos identificadores generar (entre 1 y 100)."
        case ("dev.uuid", "uppercase"): "Muestra los identificadores en mayúsculas."
        case ("dev.timestamp", "input"):
            "Escribe «now», un número Unix o una fecha (ej. 2026-12-16T10:00:00Z)."
        case ("dev.timestamp", "timezone"): "Por ejemplo: Europe/Madrid, UTC o local."
        default: parameter.description
        }
    }

    static func choiceLabel(toolID: String, parameterName: String, value: String) -> String {
        switch (toolID, parameterName, value) {
        case ("pdf.split", "mode", "ranges"): "Por rangos"
        case ("pdf.split", "mode", "every_page"): "Cada página"
        case ("pdf.export_images", "format", "png"): "PNG"
        case ("pdf.export_images", "format", "jpeg"): "JPEG"
        case ("dev.base64", "action", "encode"): "Codificar"
        case ("dev.base64", "action", "decode"): "Decodificar"
        case ("dev.hash", "algorithm", "sha256"): "SHA-256"
        case ("dev.hash", "algorithm", "sha512"): "SHA-512"
        case ("dev.hash", "algorithm", "md5"): "MD5"
        case ("dev.uuid", "version", "v4"): "Aleatorio (v4)"
        case ("dev.uuid", "version", "v7"): "Por fecha (v7)"
        default: value
        }
    }

    static func fieldLabel(_ key: String) -> String {
        switch key {
        case "result": "Resultado"
        case "digest": "Huella"
        case "algorithm": "Algoritmo"
        case "byteCount": "Tamaño"
        case "uuids": "Identificadores"
        case "version": "Versión"
        case "count": "Cantidad"
        case "formattedInTimezone": "Fecha en la zona elegida"
        case "iso8601UTC": "Fecha UTC (ISO-8601)"
        case "unixSeconds": "Unix (segundos)"
        case "unixMilliseconds": "Unix (milisegundos)"
        case "relativeToNow": "Diferencia"
        case "timezone": "Zona horaria"
        case "inputFormat": "Formato detectado"
        case "pageCount": "Páginas"
        case "fileSizeBytes": "Tamaño del archivo"
        case "isEncrypted": "Cifrado"
        case "isLocked": "Bloqueado"
        case "pdfVersion": "Versión PDF"
        case "title": "Título"
        case "author": "Autor"
        case "subject": "Asunto"
        case "creator": "Creado con"
        case "producer": "Generado por"
        case "firstPageWidthPoints": "Ancho (1.ª pág.)"
        case "firstPageHeightPoints": "Alto (1.ª pág.)"
        case "uniformPageSize": "Todas las páginas iguales"
        case "exportedCount": "Imágenes creadas"
        case "fileCount": "Archivos creados"
        case "totalPagesWritten": "Páginas guardadas"
        case "format": "Formato"
        case "dpi": "Calidad (DPI)"
        default: key
        }
    }

    static func formattedValue(key: String, value: JSONValue) -> String {
        switch value {
        case .bool(let flag):
            return flag ? "Sí" : "No"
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
