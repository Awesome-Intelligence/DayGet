import Flutter
import Security
import UIKit
import UniformTypeIdentifiers

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var documentChannel: FlutterMethodChannel?
  private var pickResult: FlutterResult?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()
    // 文件导入：系统文档选择器读出文件名与原始字节，格式/解析判断留给 Dart 层。
    let channel = FlutterMethodChannel(name: "dayget/document", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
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
    documentChannel = channel
    // AI API Key 安全存储：iOS Keychain（ThisDeviceOnly，不进 iCloud 备份迁移）。
    let secureChannel = FlutterMethodChannel(name: "dayget/secure_store", binaryMessenger: messenger)
    secureChannel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(FlutterError(code: "unavailable", message: nil, details: nil))
        return
      }
      let args = call.arguments as? [String: Any]
      // 按服务商分槽：slot 为空是旧版单槽（迁移用），其余为 ai_api_key.<slot>。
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
      addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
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

  private func topViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let windows = scenes.flatMap { $0.windows }
    guard let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first else {
      return nil
    }
    var top = window.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }

  private func pickDocument(result: @escaping FlutterResult) {
    guard let presenter = topViewController() else {
      result(nil)
      return
    }
    pickResult = result
    let picker = UIDocumentPickerViewController(
      forOpeningContentTypes: [UTType.item],
      asCopy: true
    )
    picker.delegate = self
    presenter.present(picker, animated: true)
  }
}

extension AppDelegate: UIDocumentPickerDelegate {
  func documentPicker(
    _ controller: UIDocumentPickerViewController,
    didPickDocumentsAt urls: [URL]
  ) {
    guard let result = pickResult else { return }
    pickResult = nil
    guard let url = urls.first else {
      result(nil)
      return
    }
    let scoped = url.startAccessingSecurityScopedResource()
    defer {
      if scoped { url.stopAccessingSecurityScopedResource() }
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

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    pickResult?(nil)
    pickResult = nil
  }
}
