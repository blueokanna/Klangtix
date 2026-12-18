import Flutter
import Network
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
    let channel = FlutterMethodChannel(
      name: "io.klangtix.app/ktix", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler { call, result in
      guard call.method == "readLink" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let monitor = NWPathMonitor(requiredInterfaceType: .wifi)
      monitor.pathUpdateHandler = { path in
        guard monitor.pathUpdateHandler != nil else { return }
        monitor.pathUpdateHandler = nil
        monitor.cancel()
        var link = [String: Any]()
        if path.status == .satisfied && path.usesInterfaceType(.wifi) {
          link["wifi"] = true
          for case let .hostPort(.ipv4(address), _) in path.gateways {
            guard let first = address.rawValue.first, first > 0, first != 127, first < 224 else {
              continue
            }
            link["gateway"] = address.rawValue.map { String($0) }.joined(separator: ".")
            break
          }
        }
        result(link)
      }
      monitor.start(queue: .main)
    }
  }
}
