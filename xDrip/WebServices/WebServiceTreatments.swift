import Foundation
import CoreData
import os

/// Emulates the Nightscout /api/v1/treatments.json endpoint.
///
/// Supports ?count=N (default 24, max 100) and ?no_empty.
/// Translated from Java WebServiceTreatments.
class WebServiceTreatments: BaseWebService {

    private let log = OSLog(subsystem: ConstantsLog.subSystem, category: "WebServiceTreatments")
    private let coreDataManager: CoreDataManager
    private let treatmentEntryAccessor: TreatmentEntryAccessor

    // Only populated on the main-context path; the export path never reads or writes it.
    private var cachedTreatments: [TreatmentEntry]?

    init(coreDataManager: CoreDataManager) {
        self.coreDataManager = coreDataManager
        treatmentEntryAccessor = TreatmentEntryAccessor(coreDataManager: coreDataManager)
    }

    override func request(query: String) -> WebResponse {
        // Route the HTTP path through the context-aware variant so all reads happen on the main
        // context's queue, satisfying NSManagedObjectContext queue confinement.
        return request(query: query, on: coreDataManager.mainManagedObjectContext)
    }

    override func request(query: String, on managedObjectContext: NSManagedObjectContext) -> WebResponse {
        let (count, allowEmpty) = parseQuery(query)
        // Cache only on the main-context path. Managed objects retained in `cachedTreatments`
        // are pinned to whichever context produced them, so we never cache across contexts.
        let useCache = (managedObjectContext === coreDataManager.mainManagedObjectContext)

        var response: WebResponse!
        managedObjectContext.performAndWait {
            let treatments = fetchTreatments(count: count, on: managedObjectContext, useCache: useCache)
            response = buildResponse(treatments: treatments, allowEmpty: allowEmpty)
        }
        return response
    }

    private func parseQuery(_ query: String) -> (count: Int, allowEmpty: Bool) {
        let cgi = Self.getQueryParameters(query)
        var count = 24
        if let countStr = cgi["count"], let parsed = Int(countStr) {
            count = max(1, min(parsed, 100))
        }
        return (count, cgi["no_empty"] == nil)
    }

    /// Builds the JSON response. Callers must invoke this on the queue that owns the treatments' context.
    private func buildResponse(treatments: [TreatmentEntry], allowEmpty: Bool) -> WebResponse {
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
    private func fetchTreatments(count: Int, on managedObjectContext: NSManagedObjectContext, useCache: Bool) -> [TreatmentEntry] {
        if useCache {
            let latest = treatmentEntryAccessor.getLatestTreatments(limit: 1, on: managedObjectContext)

            if let cached = cachedTreatments, !cached.isEmpty,
               let latestTreatment = latest.first,
               cached.first?.id == latestTreatment.id,
               count <= cached.count {
                return Array(cached.prefix(count))
            }
        }

        let treatments = treatmentEntryAccessor.getLatestTreatments(limit: count, on: managedObjectContext)
        if useCache {
            cachedTreatments = treatments
        }
        return Array(treatments.prefix(count))
    }
}
