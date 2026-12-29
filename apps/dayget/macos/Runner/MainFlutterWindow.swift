import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    RegisterGeneratedPlugins(registry: flutterViewController)
    super.awakeFromNib()

    // 桌面默认窗口：宽于底座宽屏断点（840），侧边栏常驻展示。
    // 等 nib / 启动流程把窗口 frame 定下来后再设一次。
    NotificationCenter.default.addObserver(
      forName: NSApplication.didFinishLaunchingNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.setContentSize(NSSize(width: 1200, height: 800))
      self?.center()
    }
  }
}
