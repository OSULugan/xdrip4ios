import Foundation
import UIKit
import CoreData
import os

/// Emulates the Nightscout /api/v1/entries/sgv.json endpoint.
///
/// Supports ?count=N to specify number of readings (default 24, max 1000).
/// Supports ?no_empty to return empty string instead of empty JSON array.
/// Supports ?brief_mode to reduce JSON payload.
/// Always uses display glucose values in mg/dL.
///
/// Translated from Java WebServiceSgv.
class WebServiceSgv: BaseWebService {

    private let log = OSLog(subsystem: ConstantsLog.subSystem, category: "WebServiceSgv")
    private let coreDataManager: CoreDataManager
    private let bgReadingsAccessor: BgReadingsAccessor

    // Simple LRU cache: uuid -> JSON dictionary snapshot. Only populated on the main-context path
    // so cache state is always touched from the main queue; the export path never reads or writes it.
    private var cachedJsonByUuid: [String: [String: Any]] = [:]
    private var cachedReadings: [BgReading]?

    init(coreDataManager: CoreDataManager) {
        self.coreDataManager = coreDataManager
        bgReadingsAccessor = BgReadingsAccessor(coreDataManager: coreDataManager)
    }

    override func request(query: String) -> WebResponse {
        // Route the HTTP path through the context-aware variant so all reads happen on the main
        // context's queue, satisfying NSManagedObjectContext queue confinement.
        return request(query: query, on: coreDataManager.mainManagedObjectContext)
    }

    override func request(query: String, on managedObjectContext: NSManagedObjectContext) -> WebResponse {
        let (count, brief, allowEmpty) = parseQuery(query)
        // Cache only on the main-context path. Managed objects retained in `cachedReadings` are
        // pinned to whichever context produced them, so we never cache across contexts.
        let useCache = (managedObjectContext === coreDataManager.mainManagedObjectContext)

        var response: WebResponse!
        managedObjectContext.performAndWait {
            let readings = fetchReadings(count: count, on: managedObjectContext, useCache: useCache)
            response = buildResponse(readings: readings, brief: brief, allowEmpty: allowEmpty, useCache: useCache)
        }
        return response
    }

    private func parseQuery(_ query: String) -> (count: Int, brief: Bool, allowEmpty: Bool) {
        let cgi = Self.getQueryParameters(query)
        let brief = cgi["brief_mode"] != nil
        let allowEmpty = cgi["no_empty"] == nil

        var count = 24
        if let countStr = cgi["count"], let parsed = Int(countStr) {
            count = max(1, min(parsed, 1000))
        }
        return (count, brief, allowEmpty)
    }

    /// Builds the JSON response. Callers must invoke this on the queue that owns the readings' context.
    private func buildResponse(readings: [BgReading], brief: Bool, allowEmpty: Bool, useCache: Bool) -> WebResponse {
        var reply: [[String: Any]] = []

        for reading in readings {
            let uuid = reading.id
            let devName = reading.deviceName
            if useCache, !brief, let cached = cachedJsonByUuid[uuid] {
                reply.append(cached)
                continue
            }

            var item: [String: Any] = [:]

            if !brief {
                item["_id"]        = uuid
                item["device"]     = devName
                item["dateString"] = nightscoutDateString(reading.timeStamp)
                item["sysTime"]    = nightscoutDateString(reading.timeStamp)
            }

            item["date"]      = Int64(reading.timeStamp.timeIntervalSince1970 * 1000)
            item["sgv"]       = Int(reading.calculatedValue)
            item["delta"]     = (reading.calculatedValueSlope * 5 * 60 * 1000).rounded(to: 3)
            item["direction"] = reading.slopeName
            item["noise"]     = 1 // iOS BgReading has no noise field; emit 1 (clean)

            if !brief {
                item["filtered"]   = Int64(reading.rawData * 1000)
                item["unfiltered"] = Int64(reading.rawData * 1000)
                item["rssi"]       = 100
                item["type"]       = "sgv"
                if useCache {
                    cachedJsonByUuid[uuid] = item
                    // prevent unbounded growth
                    if cachedJsonByUuid.count > 1000 {
                        cachedJsonByUuid.removeValue(forKey: cachedJsonByUuid.keys.first!)
                    }
                }
            }

            reply.append(item)
        }

        // Augment the first entry with extra metadata
        if !reply.isEmpty {
            var first = reply[0]
            let unitHint = UserDefaults.standard.bloodGlucoseUnitIsMgDl ? "mgdl" : "mmol"
            first["units_hint"] = unitHint
            reply[0] = first
        }

        if !allowEmpty && reply.isEmpty {
            return WebResponse("")
        }

        guard let jsonData = try? JSONSerialization.data(withJSONObject: reply),
              let jsonString = String(data: jsonData, encoding: .utf8) else {
            return webError("JSON serialization failed", resultCode: 500)
        }

        return WebResponse(jsonString)
    }

    /// Must be called from inside the context's queue (callers wrap in performAndWait).
    private func fetchReadings(count: Int, on managedObjectContext: NSManagedObjectContext, useCache: Bool) -> [BgReading] {
        if useCache {
            // Cache invalidation: if the latest reading uuid matches cached head, reuse cache
            let latest = bgReadingsAccessor.getLatestBgReadings(
                limit: 1, fromDate: nil, forSensor: nil,
                ignoreRawData: true, ignoreCalculatedValue: false,
                on: managedObjectContext)

            if let cached = cachedReadings, !cached.isEmpty,
               let latestReading = latest.first,
               cached.first?.id == latestReading.id,
               count <= cached.count {
                return Array(cached.prefix(count))
            }
        }

        let readings = bgReadingsAccessor.getLatestBgReadings(
            limit: count, fromDate: nil, forSensor: nil,
            ignoreRawData: true, ignoreCalculatedValue: false,
            on: managedObjectContext)
        if useCache {
            cachedReadings = readings
        }
        return Array(readings.prefix(count))
    }

    private func nightscoutDateString(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }
}

private extension Double {
    func rounded(to places: Int) -> Double {
        let multiplier = pow(10.0, Double(places))
        return (self * multiplier).rounded() / multiplier
    }
}
