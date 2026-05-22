import Foundation
import CoreData
import os

/// Example integration helper that monitors for new BgReadings and triggers JSON file export
/// This class demonstrates how to integrate the JSON file export feature
class BgReadingJSONExportManager {
    
    // MARK: - Properties
    
    private let log = OSLog(subsystem: ConstantsLog.subSystem, category: "BgReadingJSONExportManager")
    private let routeFinder: RouteFinder
    private let coreDataManager: CoreDataManager
    
    /// Debounce: prevent exporting more than once every N seconds
    private var lastExportTime: Date?
    private let minimumExportInterval: TimeInterval = 30.0 // 30 seconds
    
    // MARK: - Initialization
    
    init(routeFinder: RouteFinder, coreDataManager: CoreDataManager) {
        self.routeFinder = routeFinder
        self.coreDataManager = coreDataManager
        
        setupNotificationObserver()
    }
    
    // MARK: - Setup
    
    private func setupNotificationObserver() {
        // Listen for Core Data context saves
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(contextDidSave(_:)),
            name: .NSManagedObjectContextDidSave,
            object: coreDataManager.mainManagedObjectContext
        )
        
        trace("BgReadingJSONExportManager initialized and observing Core Data changes", log: self.log, category: "BgReadingJSONExportManager", type: .info)
    }
    
    // MARK: - Notification Handlers
    
    @objc private func contextDidSave(_ notification: Notification) {
        // Check if any BgReading entities were inserted or updated
        var shouldExport = false
        
        if let insertedObjects = notification.userInfo?[NSInsertedObjectsKey] as? Set<NSManagedObject> {
            shouldExport = insertedObjects.contains { $0.entity.name == "BgReading" }
        }
        
        if !shouldExport, let updatedObjects = notification.userInfo?[NSUpdatedObjectsKey] as? Set<NSManagedObject> {
            shouldExport = updatedObjects.contains { $0.entity.name == "BgReading" }
        }
        
        if shouldExport {
            exportWithDebounce()
        }
    }
    
    // MARK: - Export Methods
    
    /// Export JSON files with debouncing to prevent too-frequent writes
    private func exportWithDebounce() {
        let now = Date()
        
        // Check if enough time has passed since last export
        if let lastTime = lastExportTime,
           now.timeIntervalSince(lastTime) < minimumExportInterval {
            trace("Skipping JSON export, too soon since last export (%.1f seconds ago)", log: self.log, category: "BgReadingJSONExportManager", type: .debug, now.timeIntervalSince(lastTime))
            return
        }
        
        lastExportTime = now
        
        // Perform export on background queue
        DispatchQueue.global(qos: .utility).async { [weak self] in
            self?.performExport()
        }
    }
    
    /// Perform the actual export
    private func performExport() {
        trace("Triggering JSON file export due to BgReading change", log: self.log, category: "BgReadingJSONExportManager", type: .info)
        
        routeFinder.exportEndpointsToJSONFiles()
    }
    
    /// Force an immediate export (useful for testing or manual triggers)
    public func forceExport() {
        trace("Force export triggered", log: self.log, category: "BgReadingJSONExportManager", type: .info)
        lastExportTime = nil
        performExport()
    }
    
    /// Get the directory where JSON files are stored
    public func getExportDirectory() -> String? {
        return routeFinder.getJSONFileDirectory()
    }
    
    // MARK: - Cleanup
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}

// MARK: - Integration Example

/*
 
 HOW TO USE THIS CLASS:
 
 1. In your AppDelegate or main app coordinator, create an instance:
 
 class AppDelegate: UIResponder, UIApplicationDelegate {
     
     var coreDataManager: CoreDataManager!
     var routeFinder: RouteFinder!
     var jsonExportManager: BgReadingJSONExportManager!
     
     func application(_ application: UIApplication, didFinishLaunchingWithOptions...) -> Bool {
         
         // Initialize Core Data
         coreDataManager = CoreDataManager(modelName: "YourModel") {
             // Core Data ready
         }
         
         // Initialize RouteFinder
         routeFinder = RouteFinder(coreDataManager: coreDataManager)
         
         // Initialize JSON Export Manager (starts monitoring automatically)
         jsonExportManager = BgReadingJSONExportManager(
             routeFinder: routeFinder,
             coreDataManager: coreDataManager
         )
         
         // Optional: Get the export directory for debugging
         if let directory = jsonExportManager.getExportDirectory() {
             print("JSON files will be exported to: \(directory)")
         }
         
         return true
     }
 }
 
 2. For manual/immediate export (e.g., from a debug button):
 
 @IBAction func debugExportButtonTapped() {
     jsonExportManager.forceExport()
     
     // Show the directory in an alert
     if let dir = jsonExportManager.getExportDirectory() {
         let alert = UIAlertController(
             title: "Export Complete",
             message: "Files exported to:\n\(dir)",
             preferredStyle: .alert
         )
         alert.addAction(UIAlertAction(title: "OK", style: .default))
         present(alert, animated: true)
     }
 }
 
 3. Alternative: Call export directly when you know a BgReading was saved
 
 // In your transmitter manager or wherever BgReadings are created:
 func saveBgReading(_ reading: BgReading) {
     coreDataManager.saveChanges()
     
     // Trigger export
     jsonExportManager.forceExport()
 }
 
 */
