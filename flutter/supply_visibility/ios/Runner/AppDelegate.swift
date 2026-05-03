import Flutter
import GoogleMaps
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let plistKey = Bundle.main.object(forInfoDictionaryKey: "GOOGLE_MAPS_API_KEY") as? String
    if let key = plistKey, !key.isEmpty {
      GMSServices.provideAPIKey(key)
    }
    GeneratedPluginRegistrant.register(with: self)
    let ok = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    if let controller = window?.rootViewController as? FlutterViewController {
      Self.registerConfigChannel(controller: controller, plistKey: plistKey)
    } else {
      DispatchQueue.main.async { [weak self] in
        guard let self = self,
              let controller = self.window?.rootViewController as? FlutterViewController else { return }
        Self.registerConfigChannel(controller: controller, plistKey: plistKey)
      }
    }
    return ok
  }

  private static func registerConfigChannel(controller: FlutterViewController, plistKey: String?) {
    let channel = FlutterMethodChannel(
      name: "com.e404.replio/config",
      binaryMessenger: controller.binaryMessenger
    )
    channel.setMethodCallHandler { call, result in
      if call.method == "getGoogleMapsApiKey" {
        result(plistKey ?? "")
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
