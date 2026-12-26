import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var statusItem: NSStatusItem?
  private var channel: FlutterMethodChannel?

  override func awakeFromNib() {
    let project = FlutterDartProject()
    // Pass launch arguments (e.g. a folder path) through to Dart's main().
    project.dartEntrypointArguments = Array(CommandLine.arguments.dropFirst())
    let flutterViewController = FlutterViewController(project: project)
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    setUpMenuBar(flutterViewController)
    OpenRequests.shared.attach(flutterViewController.engine.binaryMessenger)
    registerForDraggedTypes([.fileURL])

    super.awakeFromNib()
  }

  /// Closing the window quits, so ask first: Dart may have unsaved changes.
  @objc func windowShouldClose(_ sender: NSWindow) -> Bool {
    NSApp.terminate(nil)
    return false
  }

  // Files and folders dropped on the window.

  @objc func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    return droppedURLs(sender).isEmpty ? [] : .copy
  }

  @objc func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    let urls = droppedURLs(sender)
    if urls.isEmpty { return false }
    NSApp.activate(ignoringOtherApps: true)
    OpenRequests.shared.open(urls)
    return true
  }

  private func droppedURLs(_ info: NSDraggingInfo) -> [URL] {
    let found = info.draggingPasteboard.readObjects(
      forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
    return found as? [URL] ?? []
  }

  private func setUpMenuBar(_ flutterViewController: FlutterViewController) {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    item.button?.title = "ma"
    item.button?.font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)

    let menu = NSMenu()
    let toggle = NSMenuItem(
      title: "Start / Pause", action: #selector(toggleTimer), keyEquivalent: "")
    toggle.target = self
    menu.addItem(toggle)
    let show = NSMenuItem(title: "Show Chanoma", action: #selector(showWindow), keyEquivalent: "")
    show.target = self
    menu.addItem(show)
    menu.addItem(NSMenuItem.separator())
    let quit = NSMenuItem(title: "Quit Chanoma", action: #selector(quitApp), keyEquivalent: "")
    quit.target = self
    menu.addItem(quit)
    item.menu = menu
    statusItem = item

    let channel = FlutterMethodChannel(
      name: "dev.ikeyu.ma/menubar",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      if call.method == "setTitle", let title = call.arguments as? String {
        DispatchQueue.main.async {
          self?.statusItem?.button?.title = title
          result(nil)
        }
      } else if call.method == "closeWindow" {
        DispatchQueue.main.async {
          self?.performClose(nil)
          result(nil)
        }
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    self.channel = channel
  }

  @objc private func toggleTimer() {
    channel?.invokeMethod("toggleTimer", arguments: nil)
  }

  @objc private func showWindow() {
    NSApp.activate(ignoringOtherApps: true)
    self.makeKeyAndOrderFront(nil)
  }

  @objc private func quitApp() {
    NSApp.terminate(nil)
  }
}
