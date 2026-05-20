//
//  WebServicePebble.swift
//  xdrip
//
//  Translation of WebServicePebble.java performed by Claude Code 05/17/2026
//  Prompts and editing performed by Daniel Binkis
//

import Foundation

// MARK: - WebServicePebble

class WebServicePebble: BaseWebService {

    // MARK: - Dependencies (inject or pass in as needed)

    var bestBridgeBattery: String = "0"

    /// reference to coreDataManager
    private var coreDataManager:CoreDataManager

    /// a BgReadingsAccessor
    ///
    private var bgReadingsAccessor:BgReadingsAccessor

    // MARK: - Request

    init(coreDataManager:CoreDataManager) {
        
        // initialize non optional private properties
        self.coreDataManager = coreDataManager
        self.bgReadingsAccessor = BgReadingsAccessor(coreDataManager: coreDataManager)
    }
    
    override func request(_ query: String) -> WebResponse {
        // Get latest reading - limit 15, in the last day, ignore raw data, need calculated value
        let lastReadings = bgReadingsAccessor.getLatestBgReadings(limit: 15, howOld: 1, forSensor: nil, ignoreRawData: true, ignoreCalculatedValue: false)

        // If there's no readings, then no further processing
        guard let bgReading = lastReadings.first else {
            return webError("No BG reading available", statusCode: 503)
        }

        // Get last valid calibration (can be nil)
        // Use CalibrationsAccessor to get the latest calibration from the last 60 days
        let calibrationsAccessor = CalibrationsAccessor(coreDataManager: coreDataManager)
        let calibrations = calibrationsAccessor.getLatestCalibrations(howManyDays: 60, forSensor: nil)
        let calibration = calibrations.first

        // Build the response dictionary
        var reply: [String: Any] = [:]

        let status: [String: Any] = [
            "now": Int64(Date().timeIntervalSince1970 * 1000)
        ]

        let numBGs = lastReadings.count
        
        var bgDelta : Int64 = 0
        
        if (numBGs > 1) {
            var lastBG = lastReadings[1]
            bgDelta = Int64(lastBG.calculatedValue - bgReading.calculatedValue)
        }
        
        // TODO: get real IOB
        let bgs: [String: Any] = [
            "sgv":       bgReading.calculatedValue,
            "trend":     bgReading.slopeOrdinal(),
            "direction": bgReading.slopeName,
            "datetime":  Int64(bgReading.timeStamp.timeIntervalSince1970 * 1000),
            "filtered":  Int64(bgReading.calculatedValue),
            "unfiltered": Int64(bgReading.rawData),
            "noise":     0,
            "bgdelta":   bgDelta,
            "battery":   bestBridgeBattery,
            "iob":       0,
        ]

        reply["status"] = [status]
        reply["bgs"] = [bgs]

        // Optional calibration block
        if let cal = calibration {
            let cals: [String: Any] = [
                "scale":     1,
                "slope":     cal.slope * 1000,
                "intercept": cal.intercept * 1000
            ]
            reply["cals"] = [cals]
        }

        // Serialize to JSON
        do {
            let jsonData = try JSONSerialization.data(withJSONObject: reply, options: [])
            let jsonString = String(data: jsonData, encoding: .utf8) ?? "{}"
            print("[WebServicePebble] Output: \(jsonString)")
            return WebResponse(body: jsonString, statusCode: 200, contentType: "application/json")
        } catch {
            print("[WebServicePebble] JSON serialization error: \(error)")
            return webError("JSON serialization failed: \(error)", statusCode: 500)
        }
    }
}
