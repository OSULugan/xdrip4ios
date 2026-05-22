# JSON File Export Integration Guide

## Overview
This implementation allows xDrip4iOS to automatically export web service endpoint data to JSON files whenever a new BgReading is received. These files can be accessed by other apps on the same device.

## Files Created
1. **WebServiceJSONFileWriter.swift** - Handles writing endpoint data to JSON files
2. **Updated RouteFinder.swift** - Added methods to trigger JSON export

## How It Works

### 1. JSON Files Generated
The following JSON files are created in the SharedJSON directory:
- `pebble.json` - Pebble watchface format data
- `sgv.json` - Sensor glucose values (Nightscout format)
- `treatments.json` - Treatment data (insulin, carbs, etc.)

### 2. File Location Options

#### Option A: iTunes File Sharing (Current Default)
Files are stored in: `Documents/SharedJSON/`

**To enable iTunes File Sharing:**
- Add to your `Info.plist`:
  ```xml
  <key>UIFileSharingEnabled</key>
  <true/>
  <key>LSSupportsOpeningDocumentsInPlace</key>
  <true/>
  ```

**Accessing files:**
- Connect device to computer
- Open Finder (Mac) or iTunes (Windows)
- Select device → Files tab → xDrip4iOS
- Files visible in SharedJSON folder

#### Option B: App Group Container (Recommended for App Extensions)
For sharing with your own app extensions or other apps you develop:

**1. Enable App Groups in Xcode:**
   - Select your target → Signing & Capabilities
   - Click "+ Capability" → Add "App Groups"
   - Create group: `group.com.yourcompany.xdrip` (use your bundle ID)

**2. Update `WebServiceJSONFileWriter.swift`:**
   - Uncomment line 23-24:
     ```swift
     let sharedPath = FileManager.default.containerURL(
         forSecurityApplicationGroupIdentifier: "group.com.yourcompany.xdrip")
     ```
   - Comment out lines 26-37 (the Documents directory code)

**3. Access from other apps:**
   - Add same App Group capability to other app
   - Read files:
     ```swift
     let container = FileManager.default.containerURL(
         forSecurityApplicationGroupIdentifier: "group.com.yourcompany.xdrip")
     let fileURL = container?.appendingPathComponent("SharedJSON/sgv.json")
     ```

## Integration Steps

### Step 1: Add Files to Your Xcode Project
1. Add `WebServiceJSONFileWriter.swift` to your project
2. The updated `RouteFinder.swift` is already in your project

### Step 2: Trigger JSON Export on New BgReading

You need to call `routeFinder.exportEndpointsToJSONFiles()` whenever a new BgReading is saved.

#### Option A: In Your BgReading Save Logic
Find where BgReadings are saved to Core Data (likely in a transmitter manager or similar class) and add:

```swift
// After saving new BgReading to Core Data
coreDataManager.saveChanges()

// Export to JSON files
if let routeFinder = self.routeFinder {
    routeFinder.exportEndpointsToJSONFiles()
}
```

#### Option B: Using Core Data Notifications
If you want a centralized approach, you can observe Core Data changes:

```swift
// In your app initialization (AppDelegate or similar)
NotificationCenter.default.addObserver(
    forName: .NSManagedObjectContextDidSave,
    object: coreDataManager.mainManagedObjectContext,
    queue: nil
) { notification in
    // Check if BgReading entities were inserted
    if let insertedObjects = notification.userInfo?[NSInsertedObjectsKey] as? Set<NSManagedObject> {
        let hasBgReading = insertedObjects.contains { $0 is BgReading }
        if hasBgReading {
            routeFinder.exportEndpointsToJSONFiles()
        }
    }
}
```

#### Option C: In LoopManager (If That's Where Data Flows)
Based on the code, `LoopManager.share()` seems to be called when new readings arrive. You could add:

```swift
// In LoopManager.swift, in the share() method after getting lastReadings
public func share() {
    // ... existing code ...
    
    let lastReadings = bgReadingsAccessor.getLatestBgReadings(...)
    
    // Export JSON files for other apps
    if let routeFinder = self.routeFinder {
        routeFinder.exportEndpointsToJSONFiles()
    }
    
    // ... rest of existing code ...
}
```

### Step 3: Store RouteFinder Reference
Make sure your RouteFinder instance is accessible where you need it. You may need to:

```swift
// In your class that creates BgReadings
class YourTransmitterManager {
    private var routeFinder: RouteFinder?
    
    init(coreDataManager: CoreDataManager, routeFinder: RouteFinder) {
        self.routeFinder = routeFinder
        // ... rest of init
    }
    
    func processBgReading() {
        // ... save BgReading ...
        
        // Export to JSON files
        routeFinder?.exportEndpointsToJSONFiles()
    }
}
```

## Testing

### 1. Verify Files Are Created
```swift
// Add this somewhere you can trigger it (like a debug button)
if let path = routeFinder.getJSONFileDirectory() {
    print("JSON files location: \(path)")
    
    // List files
    if let files = try? FileManager.default.contentsOfDirectory(atPath: path) {
        print("Files: \(files)")
    }
}
```

### 2. Read and Verify JSON Content
```swift
// Read pebble.json
let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
let pebbleURL = documentsPath?.appendingPathComponent("SharedJSON/pebble.json")

if let data = try? Data(contentsOf: pebbleURL!),
   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
    print("Pebble JSON: \(json)")
}
```

## Reading Files from Another App

### Example: Reading from Another iOS App
```swift
import Foundation

class XDripDataReader {
    // Change this to match your App Group if using that approach
    private let appGroupID = "group.com.yourcompany.xdrip"
    
    func readLatestGlucose() -> GlucoseData? {
        guard let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroupID) else {
            return nil
        }
        
        let fileURL = container.appendingPathComponent("SharedJSON/pebble.json")
        
        guard let data = try? Data(contentsOf: fileURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let bgsArray = json["bgs"] as? [[String: Any]],
              let latest = bgsArray.first else {
            return nil
        }
        
        return GlucoseData(
            value: latest["sgv"] as? String ?? "",
            timestamp: latest["datetime"] as? Int64 ?? 0,
            trend: latest["trend"] as? Int ?? 0
        )
    }
}

struct GlucoseData {
    let value: String
    let timestamp: Int64
    let trend: Int
}
```

## Performance Considerations

### File Writing is Conditional
- Only writes when `enableLocalWebServer` is enabled in UserDefaults
- Writing happens on background thread (if you implement it that way)
- Files use atomic writes to prevent corruption

### Optimization Tips
```swift
// Optional: Add debouncing to prevent too-frequent writes
private var lastExportTime: Date?

func exportEndpointsToJSONFiles() {
    let now = Date()
    
    // Only export if more than 30 seconds have passed
    if let lastTime = lastExportTime,
       now.timeIntervalSince(lastTime) < 30 {
        return
    }
    
    jsonFileWriter?.writeAllEndpoints()
    lastExportTime = now
}
```

## Troubleshooting

### Files Not Created
1. Check that `enableLocalWebServer` is true in UserDefaults
2. Verify Documents directory is accessible
3. Check console logs for errors (filter by "WebServiceJSONFileWriter")

### Files Empty or Missing Data
1. Verify BgReadings exist in Core Data
2. Check that web service endpoints return valid data
3. Test endpoints directly via local web server

### Other Apps Can't Read Files
1. Verify both apps use same App Group ID
2. Check App Group is enabled in both app targets
3. Verify provisioning profiles include App Groups

## Alternative: File System Monitoring

If the other app needs real-time updates, it can monitor file changes:

```swift
import Foundation

class JSONFileMonitor {
    private var fileDescriptor: CInt = -1
    private var source: DispatchSourceFileSystemObject?
    
    func startMonitoring(url: URL, onChange: @escaping () -> Void) {
        fileDescriptor = open(url.path, O_EVTONLY)
        guard fileDescriptor >= 0 else { return }
        
        source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fileDescriptor,
            eventMask: .write,
            queue: DispatchQueue.global()
        )
        
        source?.setEventHandler {
            onChange()
        }
        
        source?.resume()
    }
    
    deinit {
        source?.cancel()
        if fileDescriptor >= 0 {
            close(fileDescriptor)
        }
    }
}
```

## Summary

This implementation provides a robust way to share glucose data with other apps:

1. ✅ JSON files written automatically on new BgReadings
2. ✅ Multiple sharing options (iTunes File Sharing or App Groups)
3. ✅ Three endpoints exported (pebble, sgv, treatments)
4. ✅ Respects existing web server enable/disable setting
5. ✅ Atomic file writes prevent corruption
6. ✅ Comprehensive error logging

Choose the integration point that best fits your app's architecture!
