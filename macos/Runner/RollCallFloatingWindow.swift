import Cocoa

/// A small always-on-top square window that acts only as a rollcall shortcut.
///
/// Clicking it brings the main window forward and asks Dart to open the
/// rollcall page; the shortcut itself stays visible. It mirrors the Windows
/// native floating window: non-activating, draggable, rounded corners,
/// theme-colored and remembering its position across launches.
final class RollCallFloatingWindow: NSObject {
  typealias Callback = () -> Void

  private weak var mainWindow: NSWindow?
  private var panel: FloatingPanel?
  private var contentView: FloatingShortcutView?
  private var size: CGFloat = 64
  private var color: UInt32 = 0xFF66CCFF
  private var openedCallback: Callback?
  private var screenObserver: NSObjectProtocol?
  private var mainWindowObserver: NSObjectProtocol?

  private let positionXKey = "FloatX"
  private let positionYKey = "FloatY"

  init(mainWindow: NSWindow) {
    self.mainWindow = mainWindow
    super.init()

    screenObserver = NotificationCenter.default.addObserver(
      forName: NSApplication.didChangeScreenParametersNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.ensureOnScreen()
    }

    // The app exits when the main window closes. Destroy the shortcut along
    // with it so the panel can never keep the process alive on its own.
    mainWindowObserver = NotificationCenter.default.addObserver(
      forName: NSWindow.willCloseNotification,
      object: mainWindow,
      queue: .main
    ) { [weak self] _ in
      self?.destroy()
    }
  }

  deinit {
    if let observer = screenObserver {
      NotificationCenter.default.removeObserver(observer)
    }
    if let observer = mainWindowObserver {
      NotificationCenter.default.removeObserver(observer)
    }
  }

  func setAppearance(size: Int, color: UInt32) {
    self.size = max(1, CGFloat(size))
    self.color = color
    guard let panel = panel, let view = contentView else { return }

    let frame = panel.frame
    let resized = NSRect(
      x: frame.origin.x,
      y: frame.maxY - self.size,
      width: self.size,
      height: self.size
    )
    panel.setFrame(resized, display: true)
    view.frame = NSRect(origin: .zero, size: resized.size)
    view.update(size: self.size, color: self.color)
  }

  func show() -> Bool {
    if panel == nil && !createPanel() {
      return false
    }
    guard let panel = panel else { return false }
    ensureOnScreen()
    panel.level = .statusBar
    panel.orderFrontRegardless()
    return true
  }

  func hide() {
    panel?.orderOut(nil)
  }

  func destroy() {
    panel?.orderOut(nil)
    panel?.close()
    panel = nil
    contentView = nil
  }

  func setOpenedCallback(_ callback: @escaping Callback) {
    openedCallback = callback
  }

  private func createPanel() -> Bool {
    let panel = FloatingPanel(
      contentRect: NSRect(x: 0, y: 0, width: size, height: size),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    panel.isFloatingPanel = true
    panel.level = .statusBar
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.isMovable = false
    panel.ignoresMouseEvents = false
    panel.worksWhenModal = true
    panel.becomesKeyOnlyIfNeeded = true
    panel.collectionBehavior = [
      .canJoinAllSpaces,
      .fullScreenAuxiliary,
      .stationary,
      .ignoresCycle,
    ]
    panel.title = "点名"

    let frame = initialFrame()
    panel.setFrame(frame, display: false)

    let view = FloatingShortcutView(
      frame: NSRect(origin: .zero, size: frame.size),
      size: size,
      color: color
    )
    view.autoresizingMask = [.width, .height]
    view.onClick = { [weak self] in
      self?.handleClick()
    }
    view.onDragEnd = { [weak self] in
      self?.savePosition()
    }
    panel.contentView = view
    view.wantsLayer = true
    view.layer?.backgroundColor = NSColor.clear.cgColor

    self.panel = panel
    self.contentView = view
    return true
  }

  private func initialFrame() -> NSRect {
    if let saved = loadPosition(), isUsablePoint(x: saved.x, y: saved.y) {
      return NSRect(x: saved.x, y: saved.y, width: size, height: size)
    }

    // Default position mirrors Windows: top-right of the main window.
    if let mainWindow = mainWindow {
      let mainFrame = mainWindow.frame
      let preferred = NSRect(
        x: mainFrame.maxX - size - 24,
        y: mainFrame.maxY - size - 24,
        width: size,
        height: size
      )
      if isUsablePoint(x: preferred.origin.x, y: preferred.origin.y) {
        return preferred
      }
    }

    if let screen = NSScreen.main ?? NSScreen.screens.first {
      let visible = screen.visibleFrame
      return NSRect(
        x: visible.maxX - size - 24,
        y: visible.maxY - size - 24,
        width: size,
        height: size
      )
    }
    return NSRect(x: 0, y: 0, width: size, height: size)
  }

  private func isUsablePoint(x: CGFloat, y: CGFloat) -> Bool {
    let rect = NSRect(x: x, y: y, width: size, height: size)
    let required = min(64, size)
    for screen in NSScreen.screens {
      let overlap = screen.visibleFrame.intersection(rect)
      if !overlap.isNull && overlap.width >= required && overlap.height >= required {
        return true
      }
    }
    return false
  }

  private func ensureOnScreen() {
    guard let panel = panel else { return }
    if isUsablePoint(x: panel.frame.origin.x, y: panel.frame.origin.y) {
      return
    }
    guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
    let visible = screen.visibleFrame
    let origin = NSPoint(x: visible.minX + 8, y: visible.maxY - size - 8)
    panel.setFrameOrigin(origin)
  }

  private func loadPosition() -> NSPoint? {
    let defaults = UserDefaults.standard
    guard defaults.object(forKey: positionXKey) != nil,
          defaults.object(forKey: positionYKey) != nil else {
      return nil
    }
    return NSPoint(
      x: defaults.double(forKey: positionXKey),
      y: defaults.double(forKey: positionYKey)
    )
  }

  private func savePosition() {
    guard let panel = panel else { return }
    let defaults = UserDefaults.standard
    let origin = panel.frame.origin
    defaults.set(Double(origin.x), forKey: positionXKey)
    defaults.set(Double(origin.y), forKey: positionYKey)
  }

  private func handleClick() {
    activateMainWindow()
    if let callback = openedCallback {
      callback()
    }
  }

  private func activateMainWindow() {
    guard let mainWindow = mainWindow else { return }
    if mainWindow.isMiniaturized {
      mainWindow.deminiaturize(nil)
    }
    mainWindow.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }
}

private final class FloatingPanel: NSPanel {
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
}

private final class FloatingShortcutView: NSView {
  private var shortcutSize: CGFloat
  private var shortcutColor: UInt32
  private var pressScreenLocation: NSPoint = .zero
  private var windowOrigin: NSPoint = .zero
  private var dragging = false
  private var moved = false
  private let dragThreshold: CGFloat = 4

  var onClick: (() -> Void)?
  var onDragEnd: (() -> Void)?

  init(frame: NSRect, size: CGFloat, color: UInt32) {
    self.shortcutSize = size
    self.shortcutColor = color
    super.init(frame: frame)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override var isOpaque: Bool { false }

  func update(size: CGFloat, color: UInt32) {
    shortcutSize = size
    shortcutColor = color
    frame = NSRect(origin: .zero, size: NSSize(width: size, height: size))
    needsDisplay = true
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
    return true
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    context.clear(bounds)

    let red = CGFloat((shortcutColor >> 16) & 0xFF) / 255.0
    let green = CGFloat((shortcutColor >> 8) & 0xFF) / 255.0
    let blue = CGFloat(shortcutColor & 0xFF) / 255.0

    let radius = bounds.width * 24.0 / 100.0
    let path = NSBezierPath(
      roundedRect: bounds,
      xRadius: radius,
      yRadius: radius
    )
    NSColor(calibratedRed: red, green: green, blue: blue, alpha: 1.0).setFill()
    path.fill()

    func linear(_ value: CGFloat) -> CGFloat {
      return value <= 0.03928
        ? value / 12.92
        : pow((value + 0.055) / 1.055, 2.4)
    }
    let luminance =
      0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    let textColor: NSColor = luminance > 0.4
      ? NSColor(calibratedWhite: 35.0 / 255.0, alpha: 1.0)
      : NSColor.white
    let font = NSFont.systemFont(ofSize: bounds.width / 3.0, weight: .medium)
    let attributes: [NSAttributedString.Key: Any] = [
      .font: font,
      .foregroundColor: textColor,
    ]
    let label = "点名" as NSString
    let textSize = label.size(withAttributes: attributes)
    let textRect = NSRect(
      x: (bounds.width - textSize.width) / 2.0,
      y: (bounds.height - textSize.height) / 2.0,
      width: textSize.width,
      height: textSize.height
    )
    label.draw(in: textRect, withAttributes: attributes)
  }

  override func mouseDown(with event: NSEvent) {
    guard let window = window else { return }
    pressScreenLocation = NSEvent.mouseLocation
    windowOrigin = window.frame.origin
    dragging = true
    moved = false
  }

  override func mouseDragged(with event: NSEvent) {
    guard dragging, let window = window else { return }
    let current = NSEvent.mouseLocation
    let dx = current.x - pressScreenLocation.x
    let dy = current.y - pressScreenLocation.y
    if !moved {
      if abs(dx) <= dragThreshold && abs(dy) <= dragThreshold {
        return
      }
      moved = true
    }
    window.setFrameOrigin(
      NSPoint(x: windowOrigin.x + dx, y: windowOrigin.y + dy)
    )
  }

  override func mouseUp(with event: NSEvent) {
    guard dragging else { return }
    dragging = false
    if moved {
      onDragEnd?()
    } else {
      onClick?()
    }
  }
}
