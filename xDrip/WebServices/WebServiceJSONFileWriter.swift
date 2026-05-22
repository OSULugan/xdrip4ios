import Foundation
import CoreData
import os

/// Writes JSON files from web service endpoints to a shared location accessible by other apps
/// This allows other apps on the device to read the latest glucose and treatment data
class WebServiceJSONFileWriter {

    // MARK: - Properties

    private let log = OSLog(subsystem: ConstantsLog.subSystem, category: "WebServiceJSONFileWriter")
    private let routeFinder: RouteFinder
    private let coreDataManager: CoreDataManager
    
    /// The shared directory where JSON files will be written
    /// This returns the app's Documents directory, which can be made accessible via iTunes File Sharing
    /// or you can modify this to use an App Group container for better sharing between apps
    private var sharedDirectory: URL? {
        // Option 1: Use Documents directory (accessible via iTunes File Sharing if enabled)
        // To enable: Set "Application supports iTunes file sharing" (UIFileSharingEnabled) to YES in Info.plist
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        
        // Option 2: Use an App Group container (better for sharing with other apps you own)
        // Uncomment this and replace with your App Group identifier:
        // let sharedPath = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.yourcompany.xdrip")
        
        // For now, create a subdirectory in Documents called "SharedJSON"
        if let documentsPath = documentsPath {
            let sharedPath = documentsPath.appendingPathComponent("SharedJSON", isDirectory: true)
            
            // Create directory if it doesn't exist
            do {
                try FileManager.default.createDirectory(at: sharedPath, withIntermediateDirectories: true, attributes: nil)
                return sharedPath
            } catch {
                trace("Failed to create SharedJSON directory: %{public}@", log: self.log, category: "WebServiceJSONFileWriter", type: .error, error.localizedDescription)
                return nil
            }
        }
        
        return nil
    }
    
    // MARK: - Initialization

    init(routeFinder: RouteFinder, coreDataManager: CoreDataManager) {
        self.routeFinder = routeFinder
        self.coreDataManager = coreDataManager
    }

    // MARK: - Public Methods

    /// Writes JSON files for all configured endpoints
    func writeAllEndpoints() {
        guard UserDefaults.standard.enableLocalWebServer else {
            trace("Local web server disabled, skipping JSON file write", log: self.log, category: "WebServiceJSONFileWriter", type: .info)
            return
        }

        guard UserDefaults.standard.enableJSONFileExport else {
            trace("JSON file export disabled, skipping", log: self.log, category: "WebServiceJSONFileWriter", type: .info)
            return
        }

        guard let directory = sharedDirectory else {
            trace("Could not access shared directory", log: self.log, category: "WebServiceJSONFileWriter", type: .error)
            return
        }

        // Use a dedicated private-queue child context so all Core Data reads triggered by the
        // export run on that context's queue (each web service wraps its work in performAndWait).
        let exportContext = coreDataManager.privateChildManagedObjectContext()

        // Write each endpoint to its own file
        writeEndpointToFile(route: "pebble", filename: "pebble.json", directory: directory, context: exportContext)
        writeEndpointToFile(route: "api/v1/entries/sgv.json", filename: "sgv.json", directory: directory, context: exportContext)
        writeEndpointToFile(route: "api/v1/treatments.json", filename: "treatments.json", directory: directory, context: exportContext)

        trace("Successfully wrote all endpoint JSON files", log: self.log, category: "WebServiceJSONFileWriter", type: .info)
    }

    // MARK: - Private Methods

    /// Writes the output of a web service endpoint to a JSON file
    private func writeEndpointToFile(route: String, filename: String, directory: URL, context: NSManagedObjectContext) {
        // Get the response from the route finder on the export context
        let response = routeFinder.handleRoute(route, on: context)

        // Check if the response was successful
        guard response.resultCode == 200 else {
            trace("Failed to get data from endpoint %{public}@: %{public}d", log: self.log, category: "WebServiceJSONFileWriter", type: .error, route, response.resultCode)
            return
        }

        // Write the data to file
        let fileURL = directory.appendingPathComponent(filename)

        do {
            try response.bytes.write(to: fileURL, options: .atomic)
            trace("Wrote %{public}@ (%{public}d bytes) to %{public}@", log: self.log, category: "WebServiceJSONFileWriter", type: .info, filename, response.bytes.count, fileURL.path)
        } catch {
            trace("Failed to write %{public}@: %{public}@", log: self.log, category: "WebServiceJSONFileWriter", type: .error, filename, error.localizedDescription)
        }
    }
    
    /// Returns the path where JSON files are stored (useful for debugging or UI display)
    public func getSharedDirectoryPath() -> String? {
        return sharedDirectory?.path
    }
}
