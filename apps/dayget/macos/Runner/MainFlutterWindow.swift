import AVFoundation
import Cocoa
import FlutterMacOS
import Security

class MainFlutterWindow: NSWindow, AVSpeechSynthesizerDelegate {
  private var documentChannel: FlutterMethodChannel?
  private var secureChannel: FlutterMethodChannel?
  private var ttsChannel: FlutterMethodChannel?
  private var synthesizer: AVSpeechSynthesizer?
  private var pendingSpeech: FlutterResult?
  private var activeUtterance: AVSpeechUtterance?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    RegisterGeneratedPlugins(registry: flutterViewController)
    registerDayGetChannels(messenger: flutterViewController.engine.binaryMessenger)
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

  /// 与 iOS/Android 同名的两个通道：文件导入 + API Key 安全存储。
  private func registerDayGetChannels(messenger: FlutterBinaryMessenger) {
    let document = FlutterMethodChannel(name: "dayget/document", binaryMessenger: messenger)
    document.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(FlutterError(code: "unavailable", message: nil, details: nil))
        return
      }
      if call.method == "pickDocument" {
        self.pickDocument(result: result)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    documentChannel = document

    // AI API Key 安全存储：macOS Keychain，按服务商分槽（与 iOS 同口径）。
    let secure = FlutterMethodChannel(name: "dayget/secure_store", binaryMessenger: messenger)
    secure.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(FlutterError(code: "unavailable", message: nil, details: nil))
        return
      }
      let args = call.arguments as? [String: Any]
      let slot = args?["slot"] as? String ?? ""
      switch call.method {
      case "readKey":
        result(self.keychainRead(slot: slot))
      case "writeKey":
        let value = args?["value"] as? String ?? ""
        if value.isEmpty {
          result(FlutterError(code: "empty_key", message: nil, details: nil))
        } else {
          self.keychainWrite(value, slot: slot, result: result)
        }
      case "clearKey":
        self.keychainClear(slot: slot, result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    secureChannel = secure

    // 系统朗读（底座 kit/tts 通道）：AVSpeechSynthesizer 播完或被打断后完成挂起的 result。
    let tts = FlutterMethodChannel(name: "kit/tts", binaryMessenger: messenger)
    tts.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(FlutterError(code: "unavailable", message: nil, details: nil))
        return
      }
      switch call.method {
      case "speak":
        let args = call.arguments as? [String: Any]
        let text = args?["text"] as? String ?? ""
        let language = args?["language"] as? String
        self.speakTts(text: text, language: language, result: result)
      case "stop":
        self.stopTts()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    ttsChannel = tts
  }

  // MARK: - 系统朗读（kit/tts：AVSpeechSynthesizer）

  private func speakTts(text: String, language: String?, result: @escaping FlutterResult) {
    if text.isEmpty {
      result(nil)
      return
    }
    let synth = synthesizer ?? {
      let s = AVSpeechSynthesizer()
      s.delegate = self
      synthesizer = s
      return s
    }()
    activeUtterance = nil
    finishPendingSpeech()
    if synth.isSpeaking {
      synth.stopSpeaking(at: .immediate)
    }
    let utterance = AVSpeechUtterance(string: text)
    if let language = language, !language.isEmpty,
       let voice = AVSpeechSynthesisVoice(language: language) {
      utterance.voice = voice
    }
    utterance.rate = AVSpeechUtteranceDefaultSpeechRate
    activeUtterance = utterance
    pendingSpeech = result
    synth.speak(utterance)
  }

  private func stopTts() {
    activeUtterance = nil
    synthesizer?.stopSpeaking(at: .immediate)
    finishPendingSpeech()
  }

  private func finishPendingSpeech() {
    if let pending = pendingSpeech {
      pendingSpeech = nil
      pending(nil)
    }
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    guard utterance === activeUtterance else { return }
    activeUtterance = nil
    finishPendingSpeech()
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
    guard utterance === activeUtterance else { return }
    activeUtterance = nil
    finishPendingSpeech()
  }

  // 文件选择（NSOpenPanel；沙盒下靠 user-selected.read-only 权限）。
  private func pickDocument(result: @escaping FlutterResult) {
    let panel = NSOpenPanel()
    panel.canChooseFiles = true
    panel.canChooseDirectories = false
    panel.allowsMultipleSelection = false
    panel.beginSheetModal(for: self) { response in
      guard response == .OK, let url = panel.url else {
        result(nil)
        return
      }
      do {
        let data = try Data(contentsOf: url)
        result([
          "name": url.lastPathComponent,
          "bytes": FlutterStandardTypedData(bytes: data),
        ])
      } catch {
        result(FlutterError(code: "read_failed", message: error.localizedDescription, details: nil))
      }
    }
  }

  private let keychainService = Bundle.main.bundleIdentifier ?? "com.awesomeintelligence.dayget"

  private func keychainAccount(slot: String) -> String {
    slot.isEmpty ? "ai_api_key" : "ai_api_key.\(slot)"
  }

  private func keychainBaseQuery(slot: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: keychainService,
      kSecAttrAccount as String: keychainAccount(slot: slot),
    ]
  }

  private func keychainRead(slot: String) -> String? {
    var query = keychainBaseQuery(slot: slot)
    query[kSecReturnData as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitOne
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let data = item as? Data else { return nil }
    return String(data: data, encoding: .utf8)
  }

  private func keychainWrite(_ value: String, slot: String, result: @escaping FlutterResult) {
    guard let data = value.data(using: .utf8) else {
      result(FlutterError(code: "encode_failed", message: nil, details: nil))
      return
    }
    let query = keychainBaseQuery(slot: slot)
    let updateAttrs: [String: Any] = [kSecValueData as String: data]
    let updateStatus = SecItemUpdate(query as CFDictionary, updateAttrs as CFDictionary)
    if updateStatus == errSecSuccess {
      result(nil)
      return
    }
    if updateStatus == errSecItemNotFound {
      var addQuery = query
      addQuery[kSecValueData as String] = data
      addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
      let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
      if addStatus == errSecSuccess {
        result(nil)
      } else {
        result(FlutterError(code: "keychain_write_failed", message: "OSStatus \(addStatus)", details: nil))
      }
      return
    }
    result(FlutterError(code: "keychain_write_failed", message: "OSStatus \(updateStatus)", details: nil))
  }

  private func keychainClear(slot: String, result: @escaping FlutterResult) {
    let status = SecItemDelete(keychainBaseQuery(slot: slot) as CFDictionary)
    if status == errSecSuccess || status == errSecItemNotFound {
      result(nil)
    } else {
      result(FlutterError(code: "keychain_clear_failed", message: "OSStatus \(status)", details: nil))
    }
  }

}
