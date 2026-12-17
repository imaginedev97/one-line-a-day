import Flutter
import LocalAuthentication
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate {
  private let stateKey = "one_line_a_day_biometric_domain_state"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    UNUserNotificationCenter.current().delegate = self

    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: "one_line_a_day/biometric_guard",
        binaryMessenger: controller.binaryMessenger)
      channel.setMethodCallHandler { [weak self] call, result in
        guard let self = self else { return }
        // iOS changes this value whenever a fingerprint or face is added or removed.
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error),
          let state = context.evaluatedPolicyDomainState
        else {
          result("unsupported")
          return
        }
        switch call.method {
        case "enroll":
          UserDefaults.standard.set(state, forKey: self.stateKey)
          result("ok")
        case "status":
          guard let saved = UserDefaults.standard.data(forKey: self.stateKey) else {
            result("missing")
            return
          }
          result(saved == state ? "ok" : "changed")
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
