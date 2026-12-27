import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var quickEntryChannel: FlutterMethodChannel?
  private var floatingWindow: RollCallFloatingWindow?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let channel = FlutterMethodChannel(
      name: "secrandom_lite/quick_entry",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    let floating = RollCallFloatingWindow(mainWindow: self)
    floating.setOpenedCallback {
      channel.invokeMethod("openRollCall", arguments: nil)
    }
    channel.setMethodCallHandler { [weak floating] call, result in
      guard let floating = floating else {
        result(FlutterError(
          code: "window_creation_failed",
          message: "Floating window is unavailable",
          details: nil
        ))
        return
      }
      switch call.method {
      case "setFloatingAppearance":
        guard let arguments = call.arguments as? [String: Any],
              let size = (arguments["size"] as? NSNumber)?.intValue,
              let color = (arguments["color"] as? NSNumber)?.uint32Value else {
          result(FlutterError(
            code: "invalid_arguments",
            message: "Expected appearance map",
            details: nil
          ))
          return
        }
        floating.setAppearance(size: size, color: color)
        result(nil)
      case "showFloatingWindow":
        if floating.show() {
          result(nil)
        } else {
          result(FlutterError(
            code: "window_creation_failed",
            message: "Unable to create floating window",
            details: nil
          ))
        }
      case "hideFloatingWindow":
        floating.hide()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    quickEntryChannel = channel
    floatingWindow = floating

    super.awakeFromNib()
  }

  override func close() {
    floatingWindow?.destroy()
    floatingWindow = nil
    quickEntryChannel = nil
    super.close()
  }
}
