import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  /// Finder's "Open With", a drop on the Dock icon, `open -a Chanoma file`.
  override func application(_ application: NSApplication, open urls: [URL]) {
    OpenRequests.shared.open(urls)
  }
}

/// Passes files and folders opened from outside on to Dart. Those that come
/// before Dart is listening (the app was launched by them) wait here.
class OpenRequests {
  static let shared = OpenRequests()

  private var pending: [String] = []
  private var ready = false
  private var channel: FlutterMethodChannel?

  func attach(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "dev.ikeyu.ma/open", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self, call.method == "ready" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self.ready = true
      result(self.pending)
      self.pending = []
    }
    self.channel = channel
  }

  func open(_ urls: [URL]) {
    let paths = urls.filter { $0.isFileURL }.map { $0.path }
    if paths.isEmpty { return }
    if ready {
      channel?.invokeMethod("open", arguments: paths)
    } else {
      pending += paths
    }
  }
}
