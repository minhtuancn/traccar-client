import CoreLocation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let diagnostics = FlutterMethodChannel(
      name: "zalgps/device_info",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    diagnostics.setMethodCallHandler { call, result in
      guard call.method == "diagnostics" else {
        result(FlutterMethodNotImplemented)
        return
      }
      // Read current authorization only. Never request permission or a fix.
      let manager = CLLocationManager()
      let status = manager.authorizationStatus
      var snapshot: [String: Any] = [
        "locationPermission": status == .authorizedAlways || status == .authorizedWhenInUse,
        "backgroundPermission": status == .authorizedAlways,
        "powerSaving": ProcessInfo.processInfo.isLowPowerModeEnabled,
      ]
      // Monitoring is app-local; restore its previous state. A simulator
      // or unavailable battery reading must remain unknown.
      let device = UIDevice.current
      let wasMonitoring = device.isBatteryMonitoringEnabled
      if !wasMonitoring { device.isBatteryMonitoringEnabled = true }
      let level = device.batteryLevel
      if !wasMonitoring { device.isBatteryMonitoringEnabled = false }
      if level.isFinite && level >= 0 && level <= 1 {
        snapshot["batteryPercent"] = Int((level * 100).rounded())
      }
      // This Core Location system query may block. Avoid the UI thread.
      // No network probing or location coordinates are collected.
      let observations = snapshot
      DispatchQueue.global(qos: .utility).async {
        let enabled = CLLocationManager.locationServicesEnabled()
        DispatchQueue.main.async {
          var response = observations
          response["locationEnabled"] = enabled
          result(response)
        }
      }
    }
  }
}
