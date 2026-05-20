import Foundation

/// Emulates the Nightscout /status.json endpoint.
///
/// Returns current unit preference and alert thresholds.
/// Translated from Java WebServiceStatus.
class WebServiceStatus: BaseWebService {

    override func request(query: String) -> WebResponse {
        let unitIsMgDl = UserDefaults.standard.bloodGlucoseUnitIsMgDl

        var highMark = UserDefaults.standard.highMarkValue
        var lowMark  = UserDefaults.standard.lowMarkValue

        if !unitIsMgDl {
            // highMarkValue / lowMarkValue are stored in mg/dL internally;
            // Nightscout always expects thresholds expressed in mg/dL regardless of display unit.
            // Values are already in mg/dL from UserDefaults, so no conversion needed.
        }

        let thresholds: [String: Any] = [
            "bgHigh": highMark,
            "bgLow":  lowMark,
        ]

        let settings: [String: Any] = [
            "units":      unitIsMgDl ? "mg/dl" : "mmol",
            "thresholds": thresholds,
        ]

        let reply: [String: Any] = [
            "settings": settings
        ]

        guard let jsonData = try? JSONSerialization.data(withJSONObject: reply),
              let jsonString = String(data: jsonData, encoding: .utf8) else {
            return webError("JSON serialization failed", resultCode: 500)
        }

        return WebResponse(jsonString)
    }
}
