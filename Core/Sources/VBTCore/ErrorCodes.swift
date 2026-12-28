import Foundation

/// Dominio e codice dell'errore e delle sue cause: il testo di sistema da solo non distingue i guasti.
public func errorCodes(_ error: Error) -> String {
    var parts: [String] = []
    var next: NSError? = error as NSError
    while let current = next, parts.count < 5 {
        parts.append("\(current.domain) \(current.code)")
        next = current.userInfo[NSUnderlyingErrorKey] as? NSError
    }
    return parts.joined(separator: " › ")
}
