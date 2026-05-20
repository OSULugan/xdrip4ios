import Foundation
import os

/// Emulates the Nightscout /api/v1/treatments.json endpoint.
///
/// Supports ?count=N (default 24, max 100) and ?no_empty.
/// Translated from Java WebServiceTreatments.
class WebServiceTreatments: BaseWebService {

    private let log = OSLog(subsystem: ConstantsLog.subSystem, category: "WebServiceTreatments")
    private let treatmentEntryAccessor: TreatmentEntryAccessor

    private var cachedTreatments: [TreatmentEntry]?

    init(coreDataManager: CoreDataManager) {
        treatmentEntryAccessor = TreatmentEntryAccessor(coreDataManager: coreDataManager)
    }

    override func request(query: String) -> WebResponse {
        let cgi = Self.getQueryParameters(query)

        var count = 24
        if let countStr = cgi["count"], let parsed = Int(countStr) {
            count = max(1, min(parsed, 100))
        }

        let treatments = fetchTreatments(count: count)

        var reply: [[String: Any]] = []

        for treatment in treatments {
            guard !treatment.treatmentdeleted else { continue }

            let item: [String: Any] = [
                "_id":       treatment.id,
                "created_at": Int64(treatment.date.timeIntervalSince1970 * 1000),
                "eventType": treatment.treatmentType.asString(),
                "enteredBy": treatment.enteredBy ?? "xDrip4iOS",
                "notes":     "",
                "carbs":     treatment.treatmentType == .Carbs    ? treatment.value : 0,
                "insulin":   treatment.treatmentType == .Insulin  ? treatment.value : 0,
            ]
            reply.append(item)
        }

        if cgi["no_empty"] != nil && reply.isEmpty {
            return WebResponse("")
        }

        guard let jsonData = try? JSONSerialization.data(withJSONObject: reply),
              let jsonString = String(data: jsonData, encoding: .utf8) else {
            return webError("JSON serialization failed", resultCode: 500)
        }

        return WebResponse(jsonString)
    }

    private func fetchTreatments(count: Int) -> [TreatmentEntry] {
        let latest = treatmentEntryAccessor.getLatestTreatments(limit: 1)

        if let cached = cachedTreatments, !cached.isEmpty,
           let latestTreatment = latest.first,
           cached.first?.id == latestTreatment.id,
           count <= cached.count {
            return Array(cached.prefix(count))
        }

        let treatments = treatmentEntryAccessor.getLatestTreatments(limit: count)
        cachedTreatments = treatments
        return Array(treatments.prefix(count))
    }
}
