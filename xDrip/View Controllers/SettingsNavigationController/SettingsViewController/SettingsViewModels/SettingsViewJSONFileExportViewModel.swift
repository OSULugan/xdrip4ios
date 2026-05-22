import UIKit
import os

fileprivate enum Setting: Int, CaseIterable {
    /// Enable/disable JSON file export
    case enableJSONFileExport = 0
    /// Show the directory where files are stored
    case showExportDirectory = 1
    /// Manual export trigger
    case manualExport = 2
}

/// Settings view model for JSON file export feature
/// This can be added as a new section in your settings or integrated into web server settings
class SettingsViewJSONFileExportViewModel: SettingsViewModelProtocol {
    
    // MARK: - private properties
    
    /// for logging
    private var log = OSLog(subsystem: ConstantsLog.subSystem, category: "SettingsViewJSONFileExport")
    
    /// Reference to the JSON export manager
    private weak var jsonExportManager: BgReadingJSONExportManager?
    
    /// Reference to the view controller for showing alerts
    private weak var uiViewController: UIViewController?
    
    // MARK: - Initialization
    
    init(jsonExportManager: BgReadingJSONExportManager?) {
        self.jsonExportManager = jsonExportManager
    }
    
    // MARK: - SettingsViewModelProtocol
    
    func storeRowReloadClosure(rowReloadClosure: @escaping ((Int) -> Void)) {
        // Not needed for this view model
    }
    
    func storeUIViewController(uIViewController: UIViewController) {
        self.uiViewController = uIViewController
    }
    
    func storeMessageHandler(messageHandler: ((String, String) -> Void)) {
        // Not needed for this view model
    }
    
    func completeSettingsViewRefreshNeeded(index: Int) -> Bool {
        return false
    }
    
    func isEnabled(index: Int) -> Bool {
        guard let setting = Setting(rawValue: index) else { return false }
        
        switch setting {
        case .enableJSONFileExport:
            // Only enable if web server is enabled
            return UserDefaults.standard.enableLocalWebServer
        case .showExportDirectory:
            return UserDefaults.standard.enableLocalWebServer && 
                   UserDefaults.standard.enableJSONFileExport
        case .manualExport:
            return UserDefaults.standard.enableLocalWebServer && 
                   UserDefaults.standard.enableJSONFileExport
        }
    }
    
    func onRowSelect(index: Int) -> SettingsSelectedRowAction {
        guard let setting = Setting(rawValue: index) else { 
            fatalError("Unexpected Section") 
        }
        
        switch setting {
        case .enableJSONFileExport:
            return .nothing
        case .showExportDirectory:
            showExportDirectory()
            return .nothing
        case .manualExport:
            performManualExport()
            return .nothing
        }
    }
    
    func sectionTitle() -> String? {
        return "📁 JSON File Export"
    }
    
    func numberOfRows() -> Int {
        return Setting.allCases.count
    }
    
    func settingsRowText(index: Int) -> String {
        guard let setting = Setting(rawValue: index) else { 
            fatalError("Unexpected Section") 
        }
        
        switch setting {
        case .enableJSONFileExport:
            return "Export to JSON Files"
        case .showExportDirectory:
            return "Show Export Location"
        case .manualExport:
            return "Export Now"
        }
    }
    
    func accessoryType(index: Int) -> UITableViewCell.AccessoryType {
        guard let setting = Setting(rawValue: index) else { 
            fatalError("Unexpected Section") 
        }
        
        switch setting {
        case .enableJSONFileExport:
            return .none
        case .showExportDirectory:
            return .disclosureIndicator
        case .manualExport:
            return .none
        }
    }
    
    func detailedText(index: Int) -> String? {
        guard let setting = Setting(rawValue: index) else { 
            fatalError("Unexpected Section") 
        }
        
        switch setting {
        case .enableJSONFileExport:
            return "Automatically export endpoint data to files accessible by other apps"
        case .showExportDirectory:
            return nil
        case .manualExport:
            return "Trigger an immediate export"
        }
    }
    
    func uiView(index: Int) -> UIView? {
        guard let setting = Setting(rawValue: index) else { 
            fatalError("Unexpected Section") 
        }
        
        switch setting {
        case .enableJSONFileExport:
            return UISwitch(
                isOn: UserDefaults.standard.enableJSONFileExport, 
                action: { [weak self] (isOn: Bool) in
                    trace("enableJSONFileExport changed by user to %{public}@", 
                          log: self?.log ?? OSLog.default, 
                          category: "SettingsViewJSONFileExport", 
                          type: .info, 
                          isOn.description)
                    
                    UserDefaults.standard.enableJSONFileExport = isOn
                    
                    // If enabled, trigger an immediate export
                    if isOn {
                        self?.jsonExportManager?.forceExport()
                    }
                }
            )
        case .showExportDirectory, .manualExport:
            return nil
        }
    }
    
    // MARK: - Private Methods
    
    private func showExportDirectory() {
        guard let directory = jsonExportManager?.getExportDirectory() else {
            showAlert(title: "Export Location", message: "Export directory not available")
            return
        }
        
        // Check if files exist
        let fileManager = FileManager.default
        var filesInfo = ""
        
        if let files = try? fileManager.contentsOfDirectory(atPath: directory) {
            if files.isEmpty {
                filesInfo = "\n\nNo files exported yet."
            } else {
                filesInfo = "\n\nFiles:\n" + files.joined(separator: "\n")
            }
        }
        
        showAlert(
            title: "Export Location",
            message: "Files are exported to:\n\n\(directory)\(filesInfo)"
        )
    }
    
    private func performManualExport() {
        jsonExportManager?.forceExport()
        
        // Show confirmation
        showAlert(
            title: "Export Complete",
            message: "JSON files have been exported.\n\nFiles: pebble.json, sgv.json, treatments.json"
        )
    }
    
    private func showAlert(title: String, message: String) {
        guard let viewController = uiViewController else { return }
        
        let alert = UIAlertController(
            title: title,
            message: message,
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        
        viewController.present(alert, animated: true)
    }
}

// MARK: - UserDefaults Extension

extension UserDefaults {
    
    private enum Keys {
        static let enableJSONFileExport = "enableJSONFileExport"
    }
    
    /// Enable or disable automatic JSON file export
    @objc dynamic var enableJSONFileExport: Bool {
        get {
            // Default to false for new installations
            return bool(forKey: Keys.enableJSONFileExport)
        }
        set {
            set(newValue, forKey: Keys.enableJSONFileExport)
        }
    }
}

// MARK: - Integration Instructions

/*
 
 TO INTEGRATE THIS INTO YOUR SETTINGS:
 
 1. Add this view model to your settings sections array:
 
 // In your SettingsViewController or wherever you manage settings sections
 let jsonExportViewModel = SettingsViewJSONFileExportViewModel(
     jsonExportManager: yourAppDelegate.jsonExportManager
 )
 settingsSections.append(jsonExportViewModel)
 
 2. Or integrate into existing Web Server Settings:
 
 You can add these settings to your existing SettingsViewWebServerSettingsViewModel
 by extending the Setting enum and adding the cases there.
 
 3. Update WebServiceJSONFileWriter to check the new UserDefault:
 
 In WebServiceJSONFileWriter.swift, update writeAllEndpoints():
 
 func writeAllEndpoints() {
     guard UserDefaults.standard.enableLocalWebServer else {
         trace("Local web server disabled, skipping JSON file write", ...)
         return
     }
     
     // Add this check:
     guard UserDefaults.standard.enableJSONFileExport else {
         trace("JSON file export disabled, skipping", ...)
         return
     }
     
     // ... rest of method
 }
 
 */
