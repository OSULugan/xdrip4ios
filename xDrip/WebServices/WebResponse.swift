import Foundation

/// Data class for webservice responses, translated from Java WebResponse
struct WebResponse {

    let bytes: Data
    let mimeType: String
    let resultCode: Int

    init(_ str: String) {
        self.init(str, resultCode: 200, mimeType: "application/json")
    }

    init(_ str: String, resultCode: Int, mimeType: String) {
        self.bytes = str.data(using: .utf8) ?? Data()
        self.mimeType = mimeType
        self.resultCode = resultCode
    }

    var resultDescription: String {
        switch resultCode {
        case 200: return "OK"
        case 400: return "Bad Request"
        case 403: return "Forbidden"
        case 404: return "Not Found"
        case 500: return "Server Error"
        default:  return "Unknown"
        }
    }
}
