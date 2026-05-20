import Foundation

/// Maps URL routes to their handler services, translated from Java RouteFinder
class RouteFinder {

    private let routes: [RouteInfo]

    init(coreDataManager: CoreDataManager) {
        routes = [
            RouteInfo(path: "pebble",                    service: WebServicePebble(coreDataManager: coreDataManager)),
            RouteInfo(path: "sgv.json",                  service: WebServiceSgv(coreDataManager: coreDataManager)),
            RouteInfo(path: "api/v1/entries/sgv.json",   service: WebServiceSgv(coreDataManager: coreDataManager)),
            RouteInfo(path: "treatments.json",           service: WebServiceTreatments(coreDataManager: coreDataManager)),
            RouteInfo(path: "api/v1/treatments.json",    service: WebServiceTreatments(coreDataManager: coreDataManager)),
            RouteInfo(path: "status.json",               service: WebServiceStatus()),
        ]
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
}

private struct RouteInfo {
    let path: String
    let service: BaseWebService
    var useRaw: Bool = false
}
