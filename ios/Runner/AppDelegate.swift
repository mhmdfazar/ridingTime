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

    // Penyimpanan permanen native iOS berbasis UserDefaults (setara SharedPreferences Android)
    // untuk riwayat perjalanan, profil pengendara, dan tema aplikasi ridingTime.
    let storageChannel = FlutterMethodChannel(
      name: "riding_time/storage",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    let keyPrefix = "riding_time_prefs."

    storageChannel.setMethodCallHandler { call, result in
      let defaults = UserDefaults.standard
      let args = call.arguments as? [String: Any]
      switch call.method {
      case "read":
        if let key = args?["key"] as? String {
          result(defaults.string(forKey: keyPrefix + key))
        } else {
          result(nil)
        }
      case "write":
        if let key = args?["key"] as? String, let value = args?["value"] as? String {
          defaults.set(value, forKey: keyPrefix + key)
          defaults.synchronize()
        }
        result(true)
      case "delete":
        if let key = args?["key"] as? String {
          defaults.removeObject(forKey: keyPrefix + key)
          defaults.synchronize()
        }
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
