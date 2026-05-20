import UIKit
import os

fileprivate enum Setting: Int, CaseIterable {
    /// should we host a local webserver for access by other apps?
    case enabledWebServer = 0
    /// should the webserver be open to all network interfaces or localhost only?
    case webServerIsOpen = 1
}

/// conforms to SettingsViewModelProtocol for all healthkit settings in the first sections screen
class SettingsViewWebServerSettingsViewModel:SettingsViewModelProtocol {
    
    // MARK: - private properties
    
    /// for logging
    private var log = OSLog(subsystem: ConstantsLog.subSystem, category: ConstantsLog.categoryWebServerManager)
    
    /// Closure to reload a specific row
    private var rowReloadClosure: ((Int) -> Void)?
    
    // MARK: - functions in protocol SettingsViewModelProtocol
    
    func storeRowReloadClosure(rowReloadClosure: @escaping ((Int) -> Void)) {
        self.rowReloadClosure = rowReloadClosure
    }
    
    func storeUIViewController(uIViewController: UIViewController) {}
    
    func storeMessageHandler(messageHandler: ((String, String) -> Void)) {
        // this ViewModel does need to send back messages to the viewcontroller asynchronously
    }
    
    func completeSettingsViewRefreshNeeded(index: Int) -> Bool {
        return false
    }
    
    func isEnabled(index: Int) -> Bool {
        return true
    }
    
    func onRowSelect(index: Int) -> SettingsSelectedRowAction {
        guard let setting = Setting(rawValue: index) else { fatalError("Unexpected Section") }
        
        switch setting {
        case .enabledWebServer:
            return .nothing
        case .webServerIsOpen:
            return .nothing
        }
    }
    
    func sectionTitle() -> String? {
        return ConstantsSettingsIcons.webServerSettingsIcon + " " + Texts_SettingsView.sectionTitleWebserver
    }
    
    func numberOfRows() -> Int {
        return Setting.allCases.count
    }
    
    func settingsRowText(index: Int) -> String {
        guard let setting = Setting(rawValue: index) else { fatalError("Unexpected Section") }
        
        switch setting {
        case .enabledWebServer:
            return Texts_SettingsView.labelWebServerEnabled
        case .webServerIsOpen:
            return "Allow Network Access"
        }
    }
    
    func accessoryType(index: Int) -> UITableViewCell.AccessoryType {
        guard let setting = Setting(rawValue: index) else { fatalError("Unexpected Section") }
        
        switch setting {
        case .enabledWebServer:
            return .none
        case .webServerIsOpen:
            return .none
        }
    }
    
    func detailedText(index: Int) -> String? {
        guard let setting = Setting(rawValue: index) else { fatalError("Unexpected Section") }
        
        switch setting {
        case .enabledWebServer:
            return nil
        case .webServerIsOpen:
            return UserDefaults.standard.localWebServiceIsOpen ? "Accepts connections from any device" : "Localhost only (127.0.0.1)"
        }
    }
    
    func uiView(index:Int) -> UIView? {
        
        guard let setting = Setting(rawValue: index) else { fatalError("Unexpected Section") }
        
        switch setting {
        case .enabledWebServer:
            return UISwitch(isOn: UserDefaults.standard.enableLocalWebServer, action: {
                (isOn: Bool) in
                trace("enableLocalWebServer changed by user to %{public}@", log: self.log, category: ConstantsLog.categorySettingsViewWebserverSettingsViewModel, type: .info, isOn.description)
                              
                // set UserDefaults.standard.enableLocalWebServer to isOn
                UserDefaults.standard.enableLocalWebServer = isOn
                
            })
        case .webServerIsOpen:
            return UISwitch(isOn: UserDefaults.standard.localWebServiceIsOpen, action: {
                (isOn: Bool) in
                trace("localWebServiceIsOpen changed by user to %{public}@", log: self.log, category: ConstantsLog.categorySettingsViewWebserverSettingsViewModel, type: .info, isOn.description)
                              
                // set UserDefaults.standard.localWebServiceIsOpen to isOn
                UserDefaults.standard.localWebServiceIsOpen = isOn
                
                // reload the row to update the detailed text
                self.rowReloadClosure?(index)
                
            })
        }
    }
}


