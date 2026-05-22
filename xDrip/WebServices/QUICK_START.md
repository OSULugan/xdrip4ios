# Quick Start Guide: JSON File Export

## What You Got

I've created a complete solution for automatically exporting web service endpoint data to JSON files whenever a new BgReading is received. Here's what was created:

### New Files
1. **WebServiceJSONFileWriter.swift** - Core file writing logic
2. **BgReadingJSONExportManager.swift** - Monitors for new readings and triggers export
3. **SettingsViewJSONFileExportViewModel.swift** - UI settings for the feature
4. **JSON_FILE_EXPORT_INTEGRATION.md** - Detailed documentation

### Modified Files
1. **RouteFinder.swift** - Added export methods

## Quick Integration (5 Minutes)

### Step 1: Add Files to Xcode
Drag these new files into your Xcode project:
- WebServiceJSONFileWriter.swift
- BgReadingJSONExportManager.swift
- SettingsViewJSONFileExportViewModel.swift (optional, for UI)

### Step 2: Enable iTunes File Sharing
Add to your `Info.plist`:
```xml
<key>UIFileSharingEnabled</key>
<true/>
<key>LSSupportsOpeningDocumentsInPlace</key>
<true/>
```

### Step 3: Initialize in AppDelegate (or your main app setup)

```swift
class AppDelegate: UIResponder, UIApplicationDelegate {
    
    // Add these properties
    var coreDataManager: CoreDataManager!
    var routeFinder: RouteFinder!
    var jsonExportManager: BgReadingJSONExportManager! // NEW
    
    func application(_ application: UIApplication, 
                    didFinishLaunchingWithOptions...) -> Bool {
        
        // Your existing Core Data setup
        coreDataManager = CoreDataManager(modelName: "xdrip4ios") {
            // Core Data ready
        }
        
        // Your existing RouteFinder setup (or wherever it's created)
        routeFinder = RouteFinder(coreDataManager: coreDataManager)
        
        // NEW: Initialize JSON Export Manager
        jsonExportManager = BgReadingJSONExportManager(
            routeFinder: routeFinder,
            coreDataManager: coreDataManager
        )
        
        // Optional: Log where files will be saved
        #if DEBUG
        if let dir = jsonExportManager.getExportDirectory() {
            print("📁 JSON files will be exported to: \(dir)")
        }
        #endif
        
        return true
    }
}
```

### Step 4: That's It!
The system will now automatically:
- ✅ Monitor for new BgReadings
- ✅ Export JSON files to `Documents/SharedJSON/`
- ✅ Create pebble.json, sgv.json, and treatments.json
- ✅ Only export if web server is enabled

## How to Access Files

### From Your Device (via Files App)
1. Connect iPhone/iPad to Mac
2. Open Finder
3. Select your device
4. Click "Files" tab
5. Find xDrip4iOS → SharedJSON folder
6. See the JSON files!

### From Another App (Your Code)
```swift
let documentsPath = FileManager.default.urls(
    for: .documentDirectory, 
    in: .userDomainMask
).first

let pebbleFile = documentsPath?
    .appendingPathComponent("SharedJSON")
    .appendingPathComponent("pebble.json")

if let data = try? Data(contentsOf: pebbleFile!),
   let json = try? JSONSerialization.jsonObject(with: data) {
    print("Got glucose data: \(json)")
}
```

## Testing

### Test 1: Verify It's Working
```swift
// Add this to a debug button or console
if let dir = jsonExportManager.getExportDirectory() {
    print("Export directory: \(dir)")
    
    let files = try? FileManager.default.contentsOfDirectory(atPath: dir)
    print("Files: \(files ?? [])")
}

// Force an export
jsonExportManager.forceExport()
```

### Test 2: Trigger from Console
In Xcode console or a debug method:
```swift
// Force export immediately
jsonExportManager.forceExport()

// Check files were created
let fm = FileManager.default
let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
let sharedDir = docs.appendingPathComponent("SharedJSON")
let files = try? fm.contentsOfDirectory(atPath: sharedDir.path)
print("Files created: \(files ?? [])")
```

### Test 3: Read the JSON
```swift
// Read pebble.json
let docs = FileManager.default.urls(
    for: .documentDirectory, 
    in: .userDomainMask
)[0]
let pebbleURL = docs
    .appendingPathComponent("SharedJSON")
    .appendingPathComponent("pebble.json")

if let data = try? Data(contentsOf: pebbleURL),
   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
    print("Pebble JSON content:")
    print(json)
}
```

## Optional: Add Settings UI

To give users control, add the settings view model to your settings screen:

```swift
// In your SettingsViewController setup
let jsonExportViewModel = SettingsViewJSONFileExportViewModel(
    jsonExportManager: appDelegate.jsonExportManager
)

// Add to your settings sections
settingsSections.append(jsonExportViewModel)
```

This adds:
- Toggle to enable/disable export
- Button to show file location
- Button to manually trigger export

## File Contents

### pebble.json
```json
{
  "status": [{"now": 1621445820000}],
  "bgs": [{
    "sgv": "120",
    "trend": 4,
    "direction": "Flat",
    "datetime": 1621445760000,
    "bgdelta": -2,
    ...
  }]
}
```

### sgv.json
```json
[
  {
    "date": 1621445760000,
    "sgv": 120,
    "direction": "Flat",
    "delta": -0.4,
    "noise": 1,
    ...
  },
  ...
]
```

### treatments.json
```json
[
  {
    "_id": "uuid-here",
    "created_at": 1621445760000,
    "eventType": "Carbs",
    "carbs": 30,
    "insulin": 0,
    ...
  },
  ...
]
```

## Advanced: App Group Sharing

For better sharing with your own app extensions or other apps:

### 1. Enable App Groups
In Xcode:
- Select target → Signing & Capabilities
- Add "App Groups"
- Create: `group.com.yourcompany.xdrip`

### 2. Update WebServiceJSONFileWriter.swift
Change line 23 from:
```swift
let documentsPath = FileManager.default.urls(...)
```

To:
```swift
let sharedPath = FileManager.default.containerURL(
    forSecurityApplicationGroupIdentifier: "group.com.yourcompany.xdrip"
)
return sharedPath?.appendingPathComponent("SharedJSON")
```

### 3. Access from Other Apps
```swift
let container = FileManager.default.containerURL(
    forSecurityApplicationGroupIdentifier: "group.com.yourcompany.xdrip"
)
let fileURL = container?
    .appendingPathComponent("SharedJSON")
    .appendingPathComponent("sgv.json")
```

## Troubleshooting

### Files Not Created?
1. Check Console logs (filter: "WebServiceJSONFileWriter")
2. Verify `enableLocalWebServer` is true in Settings
3. Ensure BgReadings exist in Core Data
4. Try calling `jsonExportManager.forceExport()` manually

### Files Empty?
1. Check web service endpoints work via browser: http://127.0.0.1:17580/pebble
2. Verify BgReadings have `calculatedValue` set
3. Check Console for serialization errors

### Other Apps Can't See Files?
1. Verify iTunes File Sharing is enabled in Info.plist
2. Or use App Group container (see Advanced section)
3. Check file permissions

## Performance Notes

- **Debouncing**: Exports at most once per 30 seconds
- **Background Queue**: File writing happens off main thread
- **Atomic Writes**: Files written atomically to prevent corruption
- **Minimal Overhead**: Only triggers when BgReadings change

## Need Help?

Check the detailed documentation in `JSON_FILE_EXPORT_INTEGRATION.md` for:
- Alternative integration approaches
- File monitoring in other apps
- Security considerations
- Performance optimization tips

---

**You're Done!** 🎉

The system will now automatically export JSON files whenever new BgReadings arrive, and they'll be accessible to other apps on your device.
