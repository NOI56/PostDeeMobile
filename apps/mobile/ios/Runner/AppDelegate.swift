import AudioToolbox
import AuthenticationServices
import CryptoKit
import Flutter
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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SocialConnectAuthSession") {
      SocialConnectAuthSession.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ResultSounds") {
      ResultSounds.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ScreenAwake") {
      ScreenAwake.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "FileDigest") {
      FileDigest.register(with: registrar)
    }
  }
}

/// Keeps the screen on while long on-device work runs
/// (lib/core/platform/postdee_screen_awake.dart): clip splitting, preparing
/// and uploading a post, waiting for an AI caption. Android does the same with
/// FLAG_KEEP_SCREEN_ON in MainActivity.kt.
///
/// iOS only applies the setting while PostDee is in the foreground, so a
/// forgotten "on" cannot keep the phone awake after the seller leaves the app.
/// Method calls arrive on the main thread, where UIApplication must be used.
final class ScreenAwake: NSObject, FlutterPlugin {
  private static let channelName = "com.postdee.postdee_mobile/screen_awake"

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(ScreenAwake(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "setKeepScreenOn" else {
      result(FlutterMethodNotImplemented)
      return
    }
    let arguments = call.arguments as? [String: Any]
    UIApplication.shared.isIdleTimerDisabled = (arguments?["enabled"] as? Bool) == true
    result(nil)
  }
}

/// SHA-256 of a whole file with CryptoKit, which uses the CPU's SHA
/// instructions and runs far faster than the Dart implementation on large
/// videos (lib/features/uploader/publish_media_identity.dart). Flutter checks
/// the answer's form and falls back to Dart on any error, so the digest must
/// be byte-for-byte the same SHA-256 as Android's FileDigest.kt.
final class FileDigest: NSObject, FlutterPlugin {
  private static let channelName = "com.postdee.postdee_mobile/file_digest"
  private static let bufferBytes = 1 << 20

  // One file at a time: hashing is disk-bound, and parallel reads of several
  // large videos only slow each other down.
  private let queue = DispatchQueue(
    label: "com.postdee.postdee_mobile.file_digest", qos: .userInitiated)

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(FileDigest(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "sha256" else {
      result(FlutterMethodNotImplemented)
      return
    }
    let arguments = call.arguments as? [String: Any]
    var isDirectory: ObjCBool = false
    guard let path = arguments?["path"] as? String, path.hasPrefix("/"),
      FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory),
      !isDirectory.boolValue
    else {
      result(
        FlutterError(
          code: "bad_args", message: "path must be an existing absolute file", details: nil))
      return
    }
    queue.async {
      let hex = Self.sha256Hex(path: path)
      // Flutter results are answered on the main thread.
      DispatchQueue.main.async {
        if let hex = hex {
          result(hex)
        } else {
          result(
            FlutterError(code: "digest_failed", message: "The file could not be read", details: nil))
        }
      }
    }
  }

  /// Lowercase hex SHA-256 of the file at `path`, or nil when it cannot be read.
  private static func sha256Hex(path: String) -> String? {
    guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
    defer { try? handle.close() }
    var hasher = SHA256()
    var finished = false
    var failed = false
    while !finished && !failed {
      // Each chunk is released before the next is read, so a large video
      // never sits in memory as a whole.
      autoreleasepool {
        do {
          let data = try handle.read(upToCount: bufferBytes) ?? Data()
          if data.isEmpty {
            finished = true
          } else {
            hasher.update(data: data)
          }
        } catch {
          failed = true
        }
      }
    }
    if failed { return nil }
    return hasher.finalize().map { String(format: "%02x", $0) }.joined()
  }
}

/// Short result sounds (lib/features/shared/postdee_sounds.dart): one ting
/// for success, one low tone when something needs attention.
///
/// System Sound Services plays them, not AVAudioPlayer. A system sound is
/// always silenced by the Ring/Silent switch, mixes with other apps' music
/// and plays at the ringer and alerts volume, whatever the app's shared audio
/// session is. video_player sets that session to `.playback` (audible in
/// silent mode) for the video preview, so a session-based player would ring
/// through silent mode or, by changing the category, change the preview's
/// sound. Nothing here reads or changes the audio session.
///
/// A sound must never crash or block the app, so every failure answers false
/// instead of throwing. Method calls arrive on the main thread, and the sound
/// IDs are only used there.
final class ResultSounds: NSObject, FlutterPlugin {
  private static let channelName = "com.postdee.postdee_mobile/result_sounds"

  // The Runner bundles Android's res/raw files (see project.pbxproj), so
  // both platforms play the same bytes from tool/make_result_sounds.mjs.
  private static let resourceNames = [
    "success": "post_result_success",
    "failure": "post_result_failure",
  ]

  // kAudioServicesNoError.
  private static let noError: OSStatus = 0

  // Sound name to its system sound, created on its first play.
  private var soundIds: [String: SystemSoundID] = [:]

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(ResultSounds(), channel: channel)
  }

  deinit {
    for soundId in soundIds.values {
      AudioServicesDisposeSystemSoundID(soundId)
    }
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "play" else {
      result(FlutterMethodNotImplemented)
      return
    }
    let arguments = call.arguments as? [String: Any]
    result(play(arguments?["sound"] as? String))
  }

  /// True when the sound was handed to the system. It plays asynchronously,
  /// and silent mode mutes it without telling the app.
  private func play(_ sound: String?) -> Bool {
    guard let sound = sound, let soundId = soundId(for: sound) else { return false }
    AudioServicesPlaySystemSoundWithCompletion(soundId, nil)
    return true
  }

  private func soundId(for sound: String) -> SystemSoundID? {
    if let soundId = soundIds[sound] { return soundId }
    guard let name = Self.resourceNames[sound],
      let url = Bundle.main.url(forResource: name, withExtension: "wav")
    else {
      return nil
    }
    var soundId: SystemSoundID = 0
    // A failure is not remembered: the next play simply tries again.
    guard AudioServicesCreateSystemSoundID(url as CFURL, &soundId) == Self.noError else {
      return nil
    }
    soundIds[sound] = soundId
    return soundId
  }
}

/// Opens a channel's connection page in the system's in-app sign-in sheet
/// (ASWebAuthenticationSession), never an embedded web view, and tells
/// Flutter when the sheet has closed
/// (lib/features/platforms/social_connect_auth_session.dart).
///
/// The sheet closes by itself when the page reaches PostDee's app return link
/// (postdee://social-connect/return or postdee-staging://social-connect/return,
/// sent by the API for an `ios` or `ios-staging` return target), or when the
/// seller cancels it. Neither the return link nor the error is read: it is
/// only the signal to check the connection through the authenticated API.
final class SocialConnectAuthSession: NSObject, FlutterPlugin, FlutterSceneLifeCycleDelegate,
  ASWebAuthenticationPresentationContextProviding
{
  private static let channelName = "com.postdee.postdee_mobile/social_connect_auth_session"

  // The app return schemes the API may send back to. Keep in step with
  // postPeerReturnUriByTarget in the API.
  private static let returnSchemes: Set<String> = ["postdee", "postdee-staging"]

  // Keep in step with connections_screen.dart and MainActivity.kt. Each entry
  // matches itself and its subdomains only, never a look-alike such as
  // postproxy.dev.evil.com or evilpostproxy.dev. postpeer.dev stays for
  // rollback to the previous publishing provider.
  private static let trustedDomains = [
    "tiktok.com", "accounts.google.com", "instagram.com",
    "facebook.com", "postproxy.dev", "postpeer.dev",
  ]

  private let channel: FlutterMethodChannel
  private weak var registrar: FlutterPluginRegistrar?
  private var session: ASWebAuthenticationSession?

  private init(channel: FlutterMethodChannel, registrar: FlutterPluginRegistrar) {
    self.channel = channel
    self.registrar = registrar
    super.init()
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: registrar.messenger())
    let instance = SocialConnectAuthSession(channel: channel, registrar: registrar)
    registrar.addMethodCallDelegate(instance, channel: channel)
    // Keeps an app return opened from another app (for example Safari after
    // a platform's own app) away from Flutter navigation.
    registrar.addSceneDelegate(instance)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "launch" else {
      result(FlutterMethodNotImplemented)
      return
    }
    let arguments = call.arguments as? [String: Any]
    result(
      launch(
        rawUrl: arguments?["url"] as? String,
        callbackScheme: arguments?["callbackScheme"] as? String))
  }

  private func launch(rawUrl: String?, callbackScheme: String?) -> Bool {
    // One sheet at a time; Flutter falls back to the browser otherwise.
    guard session == nil,
      let callbackScheme = callbackScheme,
      Self.returnSchemes.contains(callbackScheme),
      let url = Self.readConnectUrl(rawUrl)
    else {
      return false
    }
    let authSession = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) {
      [weak self] _, _ in
      DispatchQueue.main.async { self?.finish() }
    }
    authSession.presentationContextProvider = self
    // Share Safari's sign-ins, so a seller already signed in to the platform
    // there does not sign in again.
    authSession.prefersEphemeralWebBrowserSession = false
    session = authSession
    guard authSession.start() else {
      session = nil
      return false
    }
    return true
  }

  private func finish() {
    guard session != nil else { return }
    session = nil
    channel.invokeMethod("ended", arguments: nil)
  }

  /// An https URL without user info whose host is a trusted domain or one of
  /// its subdomains.
  private static func readConnectUrl(_ rawUrl: String?) -> URL? {
    guard let rawUrl = rawUrl, !rawUrl.isEmpty, !rawUrl.contains("\\"),
      let components = URLComponents(string: rawUrl),
      components.scheme?.lowercased() == "https",
      components.user == nil, components.password == nil,
      let host = components.host?.lowercased(), !host.isEmpty,
      trustedDomains.contains(where: { host == $0 || host.hasSuffix("." + $0) })
    else {
      return nil
    }
    return components.url
  }

  /// postdee://social-connect/return or postdee-staging://social-connect/return
  /// exactly, with any query ignored.
  private static func isAppReturn(_ url: URL) -> Bool {
    guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
      let scheme = components.scheme, returnSchemes.contains(scheme)
    else {
      return false
    }
    return components.percentEncodedHost == "social-connect"
      && components.percentEncodedPath == "/return"
      && components.user == nil && components.password == nil && components.port == nil
  }

  private static func onlyAppReturns(_ contexts: Set<UIOpenURLContext>) -> Bool {
    !contexts.isEmpty && contexts.allSatisfy { isAppReturn($0.url) }
  }

  // MARK: FlutterSceneLifeCycleDelegate

  /// PostDee opened by an app return link: handled, so Flutter does not try
  /// to open it as a screen. The connection screen checks the API when the
  /// app comes back to the foreground.
  @objc(scene:openURLContexts:)
  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
    Self.onlyAppReturns(URLContexts)
  }

  /// The same for PostDee started by an app return link.
  @objc(scene:willConnectToSession:options:)
  func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    guard let connectionOptions = connectionOptions else { return false }
    return Self.onlyAppReturns(connectionOptions.urlContexts)
      && connectionOptions.userActivities.isEmpty
      && connectionOptions.shortcutItem == nil
  }

  // MARK: ASWebAuthenticationPresentationContextProviding

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    if let window = registrar?.viewController?.view.window {
      return window
    }
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
    return windows.first(where: { $0.isKeyWindow }) ?? windows.first ?? ASPresentationAnchor()
  }
}
