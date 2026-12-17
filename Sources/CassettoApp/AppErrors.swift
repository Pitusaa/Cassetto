import CassettoCore
import Foundation

extension AppCopy {
    /// Tools report errors in English for the command line and MCP. The app shows them in its own language.
    static func errorMessage(_ error: any Error, in language: AppLanguage) -> String {
        let message: String
        switch error {
        case ToolError.invalidInput(let text), ToolError.executionFailed(let text): message = text
        default: message = error.localizedDescription
        }
        return translated(message, in: language)
    }

    static func translated(_ message: String, in language: AppLanguage) -> String {
        guard language == .spanish else { return message }
        for (pattern, spanish) in spanishErrors {
            guard
                let match = try? NSRegularExpression(
                    pattern: "^\(pattern)$", options: .dotMatchesLineSeparators),
                let found = match.firstMatch(
                    in: message, range: NSRange(message.startIndex..., in: message))
            else { continue }
            var result = spanish
            for group in 1..<max(found.numberOfRanges, 1) {
                guard let range = Range(found.range(at: group), in: message) else { continue }
                result = result.replacingOccurrences(
                    of: "$\(group)", with: translated(String(message[range]), in: language))
            }
            return result
        }
        return message
    }

    /// Placeholders are translated too, so nested messages only need one entry.
    private static let spanishErrors: [(String, String)] = [
        // JSON
        (#"Invalid JSON at line (\d+), column (\d+): (.+)"#, "JSON no válido en la línea $1, columna $2: $3"),
        (#"Empty input; expected a JSON value\."#, "No hay ningún texto que leer."),
        (
            #"Unexpected content after the end of the JSON value\."#,
            "Hay contenido de más después del final del JSON."
        ),
        (
            #"Unexpected end of input; expected (.+)\."#,
            "El texto termina antes de tiempo; falta $1."
        ),
        (#"a JSON value"#, "un valor JSON"),
        (#"a property name or '\}'"#, "el nombre de una propiedad o «}»"),
        (#"',' or '\}'"#, "«,» o «}»"),
        (#"',' or '\]'"#, "«,» o «]»"),
        (#"end of input"#, "el final del texto"),
        (
            #"the curly quote '(.)' \(use straight quotes\)"#,
            "la comilla tipográfica $1 (usa comillas rectas)"
        ),
        (#"the invisible character (U\+[0-9A-F]+)"#, "el carácter invisible $1"),
        (
            #"Strings must use double quotes, not single quotes\."#,
            "Los textos van entre comillas dobles, no simples."
        ),
        (#"Unexpected (.+); expected a JSON value\."#, "No se esperaba $1; falta un valor JSON."),
        (#"Invalid literal; expected '(.+)'\."#, "Palabra no válida; se esperaba «$1»."),
        (#"Maximum nesting depth of (\d+) exceeded\."#, "Hay más de $1 niveles anidados."),
        (#"Trailing comma before '(.)' is not allowed\."#, "Sobra la coma antes de «$1»."),
        (
            #"Expected a double-quoted property name but found (.+)\."#,
            "Falta el nombre de una propiedad entre comillas dobles; se encontró $1."
        ),
        (
            #"Expected ':' after property name but found (.+)\."#,
            "Faltan los dos puntos tras el nombre; se encontró $1."
        ),
        (#"Expected (',' or '.') but found (.+)\."#, "Falta $1; se encontró $2."),
        (#"Invalid number; expected .+"#, "Número no válido o incompleto."),
        (#"Leading zeros are not allowed in numbers\."#, "Los números no pueden empezar por cero."),
        (#"Unterminated string\."#, "Falta la comilla de cierre del texto."),
        (
            #"Unescaped control character in string; .+"#,
            #"Hay un salto de línea o tabulador dentro de un texto; escríbelo como \n o \t."#
        ),
        (#"Invalid escape sequence '(.+)'\."#, "Secuencia de escape no válida: $1"),
        (
            #"(?:Unterminated escape sequence|Incomplete \\u escape|Invalid \\u escape|Unpaired UTF-16|Invalid UTF-16|Invalid Unicode).*"#,
            "Secuencia de escape no válida o incompleta."
        ),
        // Base64, hash, and dates
        (
            #"The input contains characters that are not Base64\."#,
            "El texto contiene caracteres que no son Base64."
        ),
        (
            #"The Base64 is valid, but it does not contain UTF-8 text\."#,
            "El Base64 es correcto, pero no contiene texto: puede ser una imagen u otro archivo."
        ),
        (#"Invalid Base64 padding\."#, "El texto Base64 está incompleto o no es válido."),
        (#"Invalid Base64URL alphabet\."#, "Contiene + o /, que no se usan en el formato para enlaces."),
        (
            #"Provide exactly one of text or filePath\."#,
            "Escribe un texto o elige un archivo, pero no las dos cosas."
        ),
        (#"File does not exist\."#, "El archivo no existe."),
        (#"Choose a file, not a folder\."#, "Elige un archivo, no una carpeta."),
        (#"Count must be between 1 and 100\."#, "La cantidad debe estar entre 1 y 100."),
        (
            #"Could not parse '(.*)'\. Use 'now'.*"#,
            "No se reconoce la fecha «$1». Prueba con «now», un número Unix o una fecha como 2024-01-15 10:30."
        ),
        (
            #"(?:Timestamp is outside the supported range.*|Numeric timestamp .* is out of range\.)"#,
            "La fecha está fuera del intervalo admitido (años 1 a 9999)."
        ),
        (
            #"Unknown time zone '(.*)'\..*"#,
            "No se reconoce la zona horaria «$1». Prueba con Europe/Madrid, UTC o local."
        ),
        // JWT
        (#"Token is empty\."#, "No hay ningún token."),
        (
            #"Token has 5 segments.*"#,
            "El token está cifrado (JWE). Solo se puede mostrar el contenido de los firmados."
        ),
        (
            #"Malformed JWT: expected 3 dot-separated segments .*found (\d+)\."#,
            "El token debe tener 3 partes separadas por puntos y tiene $1."
        ),
        (#"Malformed JWT: header.*"#, "La cabecera del token no es válida."),
        (#"Malformed JWT: payload.*"#, "Los datos del token no son válidos."),
        (#"Malformed JWT: signature.*"#, "La firma del token no es válida."),
        (
            #"Claim '(.+)' is not a valid date in seconds\. It looks like milliseconds\."#,
            "La fecha «$1» del token no es válida: parece estar en milisegundos y debe ir en segundos."
        ),
        (#"Claim '(.+)' (?:is not|must be).*"#, "La fecha «$1» del token no es válida."),
        // PDF
        (#"Cannot (?:open|read) PDF: (.*)"#, "No se puede abrir el PDF: $1"),
        (#"(?:Password-protected PDF: .*|PDF is locked\.)"#, "El PDF está protegido con contraseña."),
        (#"Empty PDF: .*"#, "El PDF no tiene páginas."),
        (#"Output (?:path is empty|directory is required)\."#, "Elige dónde guardar el resultado."),
        (#"Output already exists: (.*)"#, "Ya existe un archivo con ese nombre: $1"),
        (#"Duplicate output paths\."#, "Hay páginas repetidas."),
        (#"Cannot write (.*)"#, "No se puede guardar $1"),
        (#"Provide at least two PDF files\."#, "Elige al menos dos archivos PDF."),
        (
            #"Invalid page range '(.*)'\. Use pages 1 through (\d+)\."#,
            "Rango de páginas no válido: «$1». El documento tiene $2 páginas."
        ),
        (#"Enter the pages you want, .*"#, "Indica qué páginas quieres; por ejemplo, 1-2, 4."),
        (#"Invalid output prefix\."#, "El nombre base no es válido."),
        (#"DPI must be 72 through 400\."#, "La calidad debe estar entre 72 y 400 DPI."),
        (
            #"Invalid image format, DPI or JPEG quality\."#,
            "La calidad debe estar entre 72 y 600 DPI, y la de JPEG, entre 0.1 y 1."
        ),
        (
            #"Invalid or oversized PDF page\. Try a lower DPI\."#,
            "La página es demasiado grande. Prueba con menos calidad."
        ),
        (#"The PDF has too many bookmarks\."#, "El PDF tiene demasiados marcadores."),
        (#"OCR failed on page (\d+): (.*)"#, "No se pudo leer el texto de la página $1: $2"),
        (#"Cannot (?:read|load|copy) page (\d+)\."#, "No se puede leer la página $1."),
        (#"Cannot (?:copy every page|render PDF page)\."#, "No se pudieron procesar todas las páginas."),
        (
            #"Cannot (?:serialize merged PDF|create image destination)\."#,
            "No se pudo crear el archivo de salida."
        ),
        (#"Provide nonempty recognition languages\."#, "Indica al menos un idioma."),
        // Forms
        (#"Parameter '.*' must be an integer\."#, "Escribe un número entero."),
        (#"Parameter '.*' must be a number\."#, "Escribe un número."),
        (#"Operation was cancelled\."#, "Operación cancelada."),
        // Relative dates
        (#"just now"#, "ahora mismo"),
        (#"in (\d+ \w+)"#, "dentro de $1"),
        (#"(\d+ \w+) ago"#, "hace $1"),
        (#"1 year"#, "un año"),
        (#"(\d+) years"#, "$1 años"),
        (#"1 month"#, "un mes"),
        (#"(\d+) months"#, "$1 meses"),
        (#"1 week"#, "una semana"),
        (#"(\d+) weeks"#, "$1 semanas"),
        (#"1 day"#, "un día"),
        (#"(\d+) days"#, "$1 días"),
        (#"1 hour"#, "una hora"),
        (#"(\d+) hours"#, "$1 horas"),
        (#"1 minute"#, "un minuto"),
        (#"(\d+) minutes"#, "$1 minutos"),
        (#"1 second"#, "un segundo"),
        (#"(\d+) seconds"#, "$1 segundos"),
    ]
}
