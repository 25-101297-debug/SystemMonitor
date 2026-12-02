# System Monitor for iPhone

A SwiftUI app that shows your iPhone's live health:

- **Processor:** total load, a 60-second history chart, and load per core
- **Memory:** used and free RAM, including compressed memory
- **Storage:** free space, with a warning when it's nearly full
- **Battery:** level, charging state and Low Power Mode
- **Temperature:** iOS's thermal state (Normal, Warm, Hot, Very hot)
- **Network:** live download and upload speed
- **Optimise:** tips based on what it measures, plus a button that opens Settings
- **This iPhone:** model, iOS version, time since the last restart

The (i) button explains why iOS doesn't let any app list other apps or close them.

## What you need

- A Mac with **Xcode 16 or newer** (free from the Mac App Store)
- An iPhone running **iOS 17 or newer**, and a USB cable
- An Apple ID. A free one is enough to run the app on your own phone.

## Run it on your iPhone

1. Unzip the folder and double-click `SystemMonitor.xcodeproj` to open it in Xcode.
2. In the left sidebar, click the blue **SystemMonitor** project. Then select the **SystemMonitor** target and open the **Signing & Capabilities** tab.
3. Under **Team**, choose your Apple ID. If it's not listed, pick *Add an Account…* and sign in.
4. Change **Bundle Identifier** from `com.example.SystemMonitor` to something unique, such as `com.yourname.SystemMonitor`.
5. Plug in your iPhone and unlock it. Tap **Trust** if your phone asks.
6. At the top of Xcode, pick your iPhone as the run destination, then press **▶ Run** (⌘R).
7. The first time only:
   - **Turn on Developer Mode.** On the iPhone, go to Settings › Privacy & Security › Developer Mode, turn it on, and restart the phone.
   - **Trust your developer certificate.** On the iPhone, go to Settings › General › VPN & Device Management, tap your Apple ID, then tap **Trust**.
   - Press Run in Xcode again.

With a free Apple ID, the app stops opening after 7 days. Press Run again to reinstall it.

To see it without a phone, choose any iPhone simulator as the destination. In the simulator, the battery shows as unavailable.

## Putting it on the App Store

You'll need the Apple Developer Program ($99 a year). Then:

1. Choose **Product › Archive** in Xcode.
2. Upload the build through **Distribute App**.
3. Fill in the app's listing in App Store Connect.

Keep the app's description honest. Apple rejects apps that claim to "boost", "clean" or "speed up" an iPhone, or to close other apps.

## Files

| File | What it does |
|---|---|
| `SystemReader.swift` | Low-level reads of CPU, memory, storage and network counters |
| `Monitor.swift` | Polls every second while the app is open, keeps history, works out status and tips |
| `ContentView.swift` | All the screens and cards |
| `Components.swift` | Reusable ring, bar, chart and card views |
