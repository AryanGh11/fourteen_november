import UIKit
import Flutter
import UserNotifications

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
    let channel = FlutterMethodChannel(
      name: "fourteen_november/habit_reminders",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "replace", let args = call.arguments as? [String: Any],
            let items = args["items"] as? [[String: Any]] else {
        result(FlutterMethodNotImplemented)
        return
      }
      Task { @MainActor in
        let center = UNUserNotificationCenter.current()
        do {
          if args["request"] as? Bool == true {
            _ = try await center.requestAuthorization(options: [.alert, .sound])
          }
          let settings = await center.notificationSettings()
          let pending = await center.pendingNotificationRequests()
          center.removePendingNotificationRequests(
            withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix("habit.") }
          )
          guard items.isEmpty || settings.authorizationStatus == .authorized ||
                  settings.authorizationStatus == .provisional else {
            result(false)
            return
          }
          for (index, item) in items.enumerated() {
            let content = UNMutableNotificationContent()
            content.title = "14 November 💕"
            content.body = item["title"] as? String ?? ""
            content.sound = .default
            let date = DateComponents(
              calendar: Calendar(identifier: .gregorian),
              year: item["year"] as? Int, month: item["month"] as? Int,
              day: item["day"] as? Int, hour: item["hour"] as? Int,
              minute: item["minute"] as? Int
            )
            let trigger = UNCalendarNotificationTrigger(dateMatching: date, repeats: false)
            try await center.add(UNNotificationRequest(
              identifier: "habit.\(index)", content: content, trigger: trigger
            ))
          }
          result(true)
        } catch {
          result(false)
        }
      }
    }
  }
}
