import Flutter
import UIKit

/// Forwards `sonelix://` OAuth redirects to Dart over a method channel.
final class OAuthLinkBridge {
  static let shared = OAuthLinkBridge()
  private var channel: FlutterMethodChannel?
  private var pending: String?

  private init() {}

  func configure(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "dev.ytmrs/oauth_links",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "getInitialLink" else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(self?.pending)
      self?.pending = nil
    }
    self.channel = channel
  }

  @discardableResult
  func handle(url: URL) -> Bool {
    guard url.scheme == "sonelix" else { return false }
    if let channel = channel {
      channel.invokeMethod("onLink", arguments: url.absoluteString)
    } else {
      pending = url.absoluteString
    }
    return true
  }
}

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let url = launchOptions?[.url] as? URL {
      OAuthLinkBridge.shared.handle(url: url)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "OAuthLinkBridge") {
      OAuthLinkBridge.shared.configure(messenger: registrar.messenger())
    }
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    if OAuthLinkBridge.shared.handle(url: url) {
      return true
    }
    return super.application(app, open: url, options: options)
  }
}
