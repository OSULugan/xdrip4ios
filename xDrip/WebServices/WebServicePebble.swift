import Foundation

/// Emulates the Nightscout /pebble endpoint.
///
/// Set the data endpoint on Pebble Nightscout watchface to: http://127.0.0.1:17580/pebble
///
/// Translated from Java WebServicePebble.
class WebServicePebble: BaseWebService {

    private let bgReadingsAccessor: BgReadingsAccessor

    init(coreDataManager: CoreDataManager) {
        bgReadingsAccessor = BgReadingsAccessor(coreDataManager: coreDataManager)
    }

    override func request(query: String) -> WebResponse {
        let readings = bgReadingsAccessor.getLatestBgReadings(
            limit: 2, fromDate: nil, forSensor: nil,
            ignoreRawData: true, ignoreCalculatedValue: false)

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
            "iob":        0,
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
