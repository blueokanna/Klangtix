import Cocoa
import CoreWLAN
import FlutterMacOS
import Network

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    let channel = FlutterMethodChannel(
      name: "io.klangtix.app/ktix", binaryMessenger: flutterViewController.engine.binaryMessenger)
    let queue = DispatchQueue(label: "io.klangtix.app.ktix", qos: .utility)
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
          let interfaces = path.availableInterfaces.filter { $0.type == .wifi }
          if interfaces.count == 1,
            let interface = CWWiFiClient.shared().interface(withName: interfaces[0].name) {
            let rate = interface.transmitRate()
            if rate.isFinite && rate > 0 { link["txMbps"] = rate }
          }
          for case let .hostPort(.ipv4(address), _) in path.gateways {
            guard let first = address.rawValue.first, first > 0, first != 127, first < 224 else {
              continue
            }
            link["gateway"] = address.rawValue.map { String($0) }.joined(separator: ".")
            break
          }
        }
        DispatchQueue.main.async { [link] in result(link) }
      }
      monitor.start(queue: queue)
    }

    super.awakeFromNib()
  }
}
