import Foundation
import CoreData

/// Maps URL routes to their handler services, translated from Java RouteFinder
class RouteFinder {

    private let routes: [RouteInfo]

    /// Optional file writer that exports endpoint data to JSON files
    private var jsonFileWriter: WebServiceJSONFileWriter?

    init(coreDataManager: CoreDataManager, nightscoutSyncManager: NightscoutSyncManager) {
        routes = [
            RouteInfo(path: "pebble",                    service: WebServicePebble(coreDataManager: coreDataManager, nightscoutSyncManager: nightscoutSyncManager)),
            RouteInfo(path: "sgv.json",                  service: WebServiceSgv(coreDataManager: coreDataManager)),
            RouteInfo(path: "api/v1/entries/sgv.json",   service: WebServiceSgv(coreDataManager: coreDataManager)),
            RouteInfo(path: "treatments.json",           service: WebServiceTreatments(coreDataManager: coreDataManager)),
            RouteInfo(path: "api/v1/treatments.json",    service: WebServiceTreatments(coreDataManager: coreDataManager)),
            RouteInfo(path: "status.json",               service: WebServiceStatus()),
        ]

        // Initialize the JSON file writer
        jsonFileWriter = WebServiceJSONFileWriter(routeFinder: self, coreDataManager: coreDataManager)
    }

    func handleRoute(_ route: String) -> WebResponse {
        for routeEntry in routes {
            if route.hasPrefix(routeEntry.path) {
                let decoded = routeEntry.useRaw ? route : (route.removingPercentEncoding ?? route)
                return routeEntry.service.request(query: decoded)
            }
        }
        return WebResponse("Path not found: \(route)\r\n", resultCode: 404, mimeType: "text/plain")
    }

    /// Context-aware route dispatch — used by the JSON export pipeline so that all Core Data work
    /// runs on the given context's queue. The HTTP server keeps using `handleRoute(_:)`.
    func handleRoute(_ route: String, on managedObjectContext: NSManagedObjectContext) -> WebResponse {
        for routeEntry in routes {
            if route.hasPrefix(routeEntry.path) {
                let decoded = routeEntry.useRaw ? route : (route.removingPercentEncoding ?? route)
                return routeEntry.service.request(query: decoded, on: managedObjectContext)
            }
        }
        return WebResponse("Path not found: \(route)\r\n", resultCode: 404, mimeType: "text/plain")
    }
    
    // MARK: - JSON File Export
    
    /// Writes JSON files for key endpoints when new BgReading data is available
    /// Call this whenever a new BgReading is saved to Core Data
    func exportEndpointsToJSONFiles() {
        jsonFileWriter?.writeAllEndpoints()
    }
    
    /// Returns the directory path where JSON files are stored (useful for debugging)
    func getJSONFileDirectory() -> String? {
        return jsonFileWriter?.getSharedDirectoryPath()
    }
}

private struct RouteInfo {
    let path: String
    let service: BaseWebService
    var useRaw: Bool = false
}
