import Foundation
import Network
import CryptoKit
import UIKit
import os

/// Local HTTP web server providing Nightscout-compatible endpoints on port 17580.
///
/// Clients (watches, widgets, Pebble watch-faces) connect to:
///   http://127.0.0.1:17580/sgv.json          - glucose readings
///   http://127.0.0.1:17580/pebble            - Pebble Nightscout format
///   http://127.0.0.1:17580/treatments.json   - treatments
///   http://127.0.0.1:17580/status.json       - unit / threshold settings
///
/// Optionally protected by an api-secret SHA-1 hash passed in request headers.
/// Translated and adapted from the Java XdripWebService.
class XdripWebServer: NSObject {

    private static let TAG = "XdripWebServer"
    private static let port: UInt16 = 17580
    private static let maxConcurrentConnections = 15

    private let log = OSLog(subsystem: ConstantsLog.subSystem, category: "XdripWebServer")

    private var listener: NWListener?
    private let routeFinder: RouteFinder
    private let connectionSemaphore: DispatchSemaphore

    // MARK: - Singleton

    private static var shared: XdripWebServer?

    static func start(coreDataManager: CoreDataManager, nightscoutSyncManager: NightscoutSyncManager) {
        guard shared == nil else { return }
        let server = XdripWebServer(coreDataManager: coreDataManager, nightscoutSyncManager: nightscoutSyncManager)
        server.startListening()
        shared = server
    }

    static func stop() {
        shared?.stopListening()
        shared = nil
    }

    static func restart(coreDataManager: CoreDataManager, nightscoutSyncManager: NightscoutSyncManager) {
        stop()
        start(coreDataManager: coreDataManager, nightscoutSyncManager: nightscoutSyncManager)
    }

    // MARK: - Init

    private init(coreDataManager: CoreDataManager, nightscoutSyncManager: NightscoutSyncManager) {
        routeFinder = RouteFinder(coreDataManager: coreDataManager, nightscoutSyncManager: nightscoutSyncManager)
        connectionSemaphore = DispatchSemaphore(value: Self.maxConcurrentConnections)
    }

    // MARK: - Server lifecycle

    private func startListening() {
        let openService = UserDefaults.standard.localWebServiceIsOpen
        do {
            listener = try NWListener(using: .tcp, on: NWEndpoint.Port(rawValue: Self.port)!)
            listener?.newConnectionHandler = { [weak self] connection in
                // If not open, restrict to loopback connections only
                if !openService {
                    if case .hostPort(let host, _) = connection.endpoint {
                        let hostStr = "\(host)"
                        if hostStr != "127.0.0.1" && hostStr != "::1" && hostStr != "localhost" {
                            connection.cancel()
                            return
                        }
                    }
                }
                self?.handleNewConnection(connection)
            }
            listener?.stateUpdateHandler = { [weak self] state in
                switch state {
                case .ready:
                    os_log("Web server listening on port %d", log: self?.log ?? OSLog.disabled, type: .info, Self.port)
                case .failed(let error):
                    os_log("Web server failed: %{public}@", log: self?.log ?? OSLog.disabled, type: .error, error.localizedDescription)
                default:
                    break
                }
            }
            listener?.start(queue: DispatchQueue.global(qos: .utility))
        } catch {
            os_log("Failed to create web server listener: %{public}@", log: log, type: .error, error.localizedDescription)
        }
    }

    private func stopListening() {
        listener?.cancel()
        listener = nil
    }

    // MARK: - Connection handling

    private func handleNewConnection(_ connection: NWConnection) {
        guard connectionSemaphore.wait(timeout: .now()) == .success else {
            os_log("Web server: too many concurrent connections, dropping", log: log, type: .error)
            connection.cancel()
            return
        }

        connection.start(queue: DispatchQueue.global(qos: .utility))
        receiveRequest(on: connection)
    }

    private func receiveRequest(on connection: NWConnection) {
        var requestData = Data()

        func readMore() {
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
                guard let self else { return }

                if let data = data {
                    requestData.append(data)
                }

                let requestString = String(data: requestData, encoding: .utf8) ?? ""
                // HTTP headers end with double CRLF
                if requestString.contains("\r\n\r\n") || isComplete || error != nil {
                    self.processRequest(requestString, on: connection)
                    self.connectionSemaphore.signal()
                } else {
                    readMore()
                }
            }
        }

        readMore()
    }

    private func processRequest(_ requestText: String, on connection: NWConnection) {
        let lines = requestText.components(separatedBy: "\r\n")

        var route: String?
        var headersOnly = false
        var suppliedSecret: String?

        for (index, line) in lines.enumerated() {
            if index >= 50 { break }
            if line.hasPrefix("GET /") || line.hasPrefix("HEAD /") {
                let parts = line.components(separatedBy: " ")
                if parts.count >= 2 {
                    let path = parts[1]
                    // strip leading slash
                    route = path.hasPrefix("/") ? String(path.dropFirst()) : path
                }
                headersOnly = line.hasPrefix("HEAD /")
            } else if line.lowercased().hasPrefix("api-secret") {
                let secretParts = line.components(separatedBy: ": ")
                if secretParts.count >= 2 {
                    suppliedSecret = secretParts[1]
                }
            }
        }

        guard let route = route else {
            sendError(on: connection)
            return
        }

        let configuredSecret = UserDefaults.standard.localWebServiceApiSecret
        let hashedConfigured = hashPassword(configuredSecret)

        // Determine if auth is required: only when a secret is set
        let authRequired = hashedConfigured != nil
        let authPassed: Bool
        if !authRequired {
            authPassed = true
        } else if let supplied = suppliedSecret, let hashed = hashedConfigured {
            authPassed = hashed.lowercased() == supplied.lowercased()
        } else {
            authPassed = false
        }

        let response: WebResponse
        if !authPassed {
            let msg = "Authentication failed - check api-secret\n"
            response = WebResponse(msg, resultCode: 403, mimeType: "text/plain")
        } else {
            response = routeFinder.handleRoute(route)
        }

        sendResponse(response, headersOnly: headersOnly, on: connection)
    }

    private func sendResponse(_ response: WebResponse, headersOnly: Bool, on connection: NWConnection) {
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.timeZone = TimeZone(identifier: "UTC")

        var headers = "HTTP/1.0 \(response.resultCode) \(response.resultDescription)\r\n"
        headers += "Date: \(dateFormatter.string(from: Date()))\r\n"
        headers += "Access-Control-Allow-Origin: *\r\n"
        headers += "Content-Type: \(response.mimeType)\r\n"
        headers += "Content-Length: \(response.bytes.count)\r\n"
        headers += "\r\n"

        var responseData = headers.data(using: .utf8)!
        if !headersOnly {
            responseData.append(response.bytes)
        }

        connection.send(content: responseData, completion: .contentProcessed { [weak self] error in
            if let error = error {
                os_log("Web server send error: %{public}@", log: self?.log ?? OSLog.disabled, type: .error, error.localizedDescription)
            }
            connection.cancel()
        })
    }

    private func sendError(on connection: NWConnection) {
        let errorResponse = "HTTP/1.0 500 Internal Server Error\r\n\r\n"
        connection.send(content: errorResponse.data(using: .utf8), completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    // MARK: - Auth

    static func hashPassword(_ secret: String?) -> String? {
        guard let secret = secret, !secret.isEmpty else { return nil }
        guard let data = secret.data(using: .utf8) else { return nil }
        let digest = Insecure.SHA1.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private func hashPassword(_ secret: String?) -> String? {
        return Self.hashPassword(secret)
    }
}

// MARK: - UserDefaults keys

extension UserDefaults {

    private enum WebServiceKey: String {
        case localWebServiceEnabled = "local_webservice_enabled"
        case localWebServiceIsOpen  = "local_webservice_open"
        case localWebServiceSecret  = "local_webservice_secret"
    }

    /// Whether the local web service is enabled
    var localWebServiceEnabled: Bool {
        get { bool(forKey: WebServiceKey.localWebServiceEnabled.rawValue) }
        set { set(newValue, forKey: WebServiceKey.localWebServiceEnabled.rawValue) }
    }

    /// Whether the service should listen on all interfaces (true) or localhost only (false)
    var localWebServiceIsOpen: Bool {
        get { bool(forKey: WebServiceKey.localWebServiceIsOpen.rawValue) }
        set { set(newValue, forKey: WebServiceKey.localWebServiceIsOpen.rawValue) }
    }

    /// Optional api-secret for authenticating requests
    var localWebServiceApiSecret: String? {
        get {
            let v = string(forKey: WebServiceKey.localWebServiceSecret.rawValue) ?? ""
            return v.isEmpty ? nil : v
        }
        set { set(newValue ?? "", forKey: WebServiceKey.localWebServiceSecret.rawValue) }
    }
}
