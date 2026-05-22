import Foundation
import CoreData

/// Base protocol for all web services, translated from Java BaseWebService
protocol WebServiceProtocol {
    func request(query: String) -> WebResponse
    func request(query: String, on managedObjectContext: NSManagedObjectContext) -> WebResponse
}

/// Base class providing URL parsing utilities shared by all web services
class BaseWebService: WebServiceProtocol {

    func request(query: String) -> WebResponse {
        return webError("Not implemented")
    }

    /// Context-aware entry point used by the JSON file export pipeline.
    /// Default implementation forwards to `request(query:)` for services that don't touch Core Data.
    /// Services that read managed objects must override this and run all Core Data work inside
    /// `managedObjectContext.performAndWait { ... }` to satisfy NSManagedObjectContext queue confinement.
    func request(query: String, on managedObjectContext: NSManagedObjectContext) -> WebResponse {
        return request(query: query)
    }

    func webError(_ msg: String, resultCode: Int = 400) -> WebResponse {
        return WebResponse(msg + "\n", resultCode: resultCode, mimeType: "text/plain")
    }

    func webOk(_ msg: String) -> WebResponse {
        return webError(msg, resultCode: 200)
    }

    /// Splits a URL path on "/" delimiters
    static func getUrlComponents(_ query: String) -> [String] {
        return getUrlComponents(query, delimiter: "/")
    }

    static func getUrlComponents(_ query: String, delimiter: String) -> [String] {
        return query.components(separatedBy: delimiter).filter { !$0.isEmpty }
    }

    /// Parses query string parameters after "?" into a dictionary
    static func getQueryParameters(_ query: String) -> [String: String] {
        var cgi: [String: String] = [:]
        guard let queryString = query.components(separatedBy: "?").dropFirst().first else {
            return cgi
        }
        for pair in queryString.components(separatedBy: "&") {
            let parts = pair.components(separatedBy: "=")
            if parts.count > 1 {
                cgi[parts[0]] = parts[1]
            }
        }
        return cgi
    }

    /// Removes the first path component so "/abc/xyz/123" becomes "xyz/123"
    static func stripFirstComponent(_ query: String) -> String {
        return stripFirstComponent(query, delimiter: Character("/"))
    }

    static func stripFirstComponent(_ query: String, delimiter: Character) -> String {
        guard let index = query.firstIndex(of: delimiter) else { return query }
        return String(query[query.index(after: index)...])
    }

    static func urlDecode(_ msg: String) -> String? {
        return msg.removingPercentEncoding
    }
}
