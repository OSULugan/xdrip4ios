import Foundation
import CoreData

/// Emulates the Nightscout /pebble endpoint.
///
/// Set the data endpoint on Pebble Nightscout watchface to: http://127.0.0.1:17580/pebble
///
/// Translated from Java WebServicePebble.
class WebServicePebble: BaseWebService {

    private let coreDataManager: CoreDataManager
    private let bgReadingsAccessor: BgReadingsAccessor
    private let nightscoutSyncManager: NightscoutSyncManager

    init(coreDataManager: CoreDataManager, nightscoutSyncManager: NightscoutSyncManager) {
        self.coreDataManager = coreDataManager
        bgReadingsAccessor = BgReadingsAccessor(coreDataManager: coreDataManager)
        self.nightscoutSyncManager = nightscoutSyncManager
    }

    override func request(query: String) -> WebResponse {
        // Route the HTTP path through the context-aware variant so all reads happen on the main
        // context's queue, satisfying NSManagedObjectContext queue confinement.
        return request(query: query, on: coreDataManager.mainManagedObjectContext)
    }

    override func request(query: String, on managedObjectContext: NSManagedObjectContext) -> WebResponse {
        var response: WebResponse!
        managedObjectContext.performAndWait {
            let readings = bgReadingsAccessor.getLatestBgReadings(
                limit: 2, fromDate: nil, forSensor: nil,
                ignoreRawData: true, ignoreCalculatedValue: false,
                on: managedObjectContext)
            response = buildResponse(readings: readings)
        }
        return response
    }

    /// Builds the JSON response. Callers must invoke this on the queue that owns the readings' context.
    private func buildResponse(readings: [BgReading]) -> WebResponse {
        guard let latest = readings.first else {
            return webError("No readings available", resultCode: 503)
        }

        let unitIsMgDl = UserDefaults.standard.bloodGlucoseUnitIsMgDl
        let sgvDisplay = latest.unitizedString(unitIsMgDl: unitIsMgDl)

        let previous = readings.count > 1 ? readings[1] : nil
        let deltaDisplay: Any
        if unitIsMgDl {
            // integer delta in mg/dL
            let prev = previous?.calculatedValue ?? latest.calculatedValue
            deltaDisplay = Int((latest.calculatedValue - prev).rounded())
        } else {
            // string delta in mmol/L, strip leading "+"
            let deltaStr = latest.unitizedDeltaString(previousBgReading: previous, showUnit: false, highGranularity: false, mgDl: false)
            deltaDisplay = deltaStr.hasPrefix("+") ? String(deltaStr.dropFirst()) : deltaStr
        }

        let IOB: Double = nightscoutSyncManager.deviceStatus.iob ?? 0.0

        let bgs: [String: Any] = [
            "sgv":        sgvDisplay,
            "trend":      latest.slopeOrdinal(),
            "direction":  latest.slopeName,
            "datetime":   Int64(latest.timeStamp.timeIntervalSince1970 * 1000),
            "filtered":   Int64(latest.rawData * 1000),
            "unfiltered": Int64(latest.rawData * 1000),
            "noise":      0,
            "bgdelta":    deltaDisplay,
            "battery":    "",   // no bridge battery concept on iOS
            "iob":        IOB,
        ]

        let status: [String: Any] = [
            "now": Int64(Date().timeIntervalSince1970 * 1000)
        ]

        let reply: [String: Any] = [
            "status": [status],
            "bgs":    [bgs],
        ]

        guard let jsonData = try? JSONSerialization.data(withJSONObject: reply),
              let jsonString = String(data: jsonData, encoding: .utf8) else {
            return webError("JSON serialization failed", resultCode: 500)
        }

        return WebResponse(jsonString)
    }
}
