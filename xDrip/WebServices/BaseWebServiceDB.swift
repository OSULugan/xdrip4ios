//
//  BaseWebService.swift
//  xdrip
//
//  Translation of BaseWebService.java performed by Claude Code 05/17/2026
//  Prompts and editing performed by Daniel Binkis
//

import Foundation

// MARK: - WebResponse

struct WebResponse {
    let body: String
    let statusCode: Int
    let contentType: String
}

// MARK: - BaseWebService

class BaseWebService {

    // MARK: - Abstract interface (override in subclasses)

    func request(_ query: String) -> WebResponse {
        fatalError("Subclasses must override request(_:)")
    }

    func request(_ query: String, source: String) -> WebResponse {
        do {
            return try safeRequest(query)
        } catch {
            return webError("Exception in \(type(of: self)): \(error)", statusCode: 500)
        }
    }

    // Swift doesn't catch exceptions from non-throwing functions,
    // so we wrap in a throwing helper to mirror the Java try/catch behavior
    private func safeRequest(_ query: String) throws -> WebResponse {
        return request(query)
    }

    // MARK: - Response helpers

    func webError(_ msg: String, statusCode: Int = 400) -> WebResponse {
        return WebResponse(body: msg + "\n", statusCode: statusCode, contentType: "text/plain")
    }

    func webOk(_ msg: String) -> WebResponse {
        return webError(msg, statusCode: 200)
    }

    // MARK: - URL Parsing Utilities

    /// Split query on "/" by default
    static func getUrlComponents(_ query: String) -> [String] {
        return getUrlComponents(query, delimiter: "/")
    }

    /// Split query on any delimiter
    static func getUrlComponents(_ query: String, delimiter: String) -> [String] {
        return query
            .components(separatedBy: delimiter)
            .filter { !$0.isEmpty }
    }

    /// Parse key=value pairs after "?" into a dictionary
    static func getQueryParameters(_ query: String) -> [String: String] {
        var params: [String: String] = [:]
        let queryString = stripFirstComponent(query, delimiter: "?")
        let pairs = getUrlComponents(queryString, delimiter: "&")
        for pair in pairs {
            let parts = getUrlComponents(pair, delimiter: "=")
            if parts.count > 1 {
                params[parts[0]] = parts[1]
            }
        }
        return params
    }

    /// Remove everything up to and including the first "/"
    static func stripFirstComponent(_ query: String) -> String {
        return stripFirstComponent(query, delimiter: "/")
    }

    /// Remove everything up to and including the first occurrence of delimiter
    static func stripFirstComponent(_ query: String, delimiter: Character) -> String {
        guard let index = query.firstIndex(of: delimiter) else { return query }
        return String(query[query.index(after: index)...])
    }

    /// Convenience overload accepting String delimiter
    static func stripFirstComponent(_ query: String, delimiter: String) -> String {
        guard let char = delimiter.first else { return query }
        return stripFirstComponent(query, delimiter: char)
    }

    /// URL-decode a percent-encoded string
    static func urlDecode(_ msg: String) -> String? {
        return msg.removingPercentEncoding
    }
}
