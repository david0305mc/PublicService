import AuthenticationServices
import CryptoKit
import Flutter
import UIKit
import UniformTypeIdentifiers

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let apple = AppleLogin()
  private let papers = HannDocuments()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "kr.smartgichul.app/hann", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler(papers.handle)
    let login = FlutterMethodChannel(name: "app.david.smartstudy/apple",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    login.setMethodCallHandler(apple.handle)
    apple.observeRevocation(login)
  }
}

private final class HannDocuments: NSObject, UIDocumentPickerDelegate {
  private let worker = DispatchQueue(label: "kr.smartgichul.app.hann.pdf", qos: .userInitiated)
  private var pending: (URL, Int, FlutterResult, Bool, [String: Int]?)?

  private func directory() throws -> URL {
    let files = FileManager.default
    var dir = try files.url(for: .applicationSupportDirectory, in: .userDomainMask,
                            appropriateFor: nil, create: true).appendingPathComponent("hann")
    try files.createDirectory(at: dir, withIntermediateDirectories: true)
    var flags = URLResourceValues()
    flags.isExcludedFromBackup = true
    try dir.setResourceValues(flags)
    return dir
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    do {
      let dir = try directory()
      if call.method == "directory" { result(dir.path); return }
      guard let args = call.arguments as? [String: Any], let sha = args["sha"] as? String,
            sha.utf8.count == 64, sha.allSatisfy({ $0.isHexDigit }) else {
        throw CocoaError(.fileReadInvalidFileName)
      }
      switch call.method {
      case "verify":
        let file = dir.appendingPathComponent(sha + ".pdf")
        worker.async {
          let matches = autoreleasepool { () -> Bool in
            guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return false }
            return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() == sha
          }
          DispatchQueue.main.async { result(matches) }
        }
      case "render":
        guard let region = args["region"] as? [Int] else { throw CocoaError(.fileReadCorruptFile) }
        let file = dir.appendingPathComponent(sha + ".pdf")
        let images = args["appleRendering"] as? [[Int]] ?? []
        worker.async {
          let data = autoreleasepool { Self.render(file, region, images) }
          DispatchQueue.main.async {
            if let bytes = data { result(FlutterStandardTypedData(bytes: bytes)) }
            else { result(FlutterError(code: "pdf", message: "Cannot read paper", details: nil)) }
          }
        }
      case "pick", "pickImages", "pickPdfs":
        let images = call.method == "pickImages"
        guard pending == nil, let size = args["bytes"] as? Int, (1...64000000).contains(size),
              let scene = UIApplication.shared.connectedScenes.first(where: {
                $0.activationState == .foregroundActive
              }) as? UIWindowScene,
              var presenter = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController
        else { throw CocoaError(.fileReadUnknown) }
        while let next = presenter.presentedViewController { presenter = next }
        var batch: [String: Int]?
        if call.method == "pickPdfs" {
          guard let papers = args["papers"] as? [String: Int], (1...37).contains(papers.count),
                papers.values.max() == size else { throw CocoaError(.fileReadCorruptFile) }
          batch = papers
        }
        pending = (dir.appendingPathComponent(sha + ".part"), size, result, images, batch)
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: images ? [.jpeg] : [.pdf], asCopy: false)
        picker.delegate = self
        picker.allowsMultipleSelection = images || batch != nil
        presenter.present(picker, animated: true)
      default:
        result(FlutterMethodNotImplemented)
      }
    } catch {
      result(FlutterError(code: "pdf", message: "Cannot open documents", details: nil))
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    pending?.2(false)
    pending = nil
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let (dest, size, reply, images, batch) = pending else { return }
    pending = nil
    guard let source = urls.first else { reply(false); return }
    worker.async {
      if let expected = batch {
        guard urls.count <= 37 else {
          DispatchQueue.main.async {
            reply(FlutterError(code: "picker", message: "Too many documents", details: nil))
          }
          return
        }
        var accepted = Set<String>()
        let results = urls.map { url in
          autoreleasepool {
            (try? stagePdf(url, dest.deletingLastPathComponent(), expected, &accepted)) ?? ""
          }
        }
        DispatchQueue.main.async { reply(results) }
        return
      }
      if images {
        do {
          guard (1...50).contains(urls.count), size <= 5_000_000 else { throw CocoaError(.fileReadCorruptFile) }
          var remaining = 5_000_000
          let chunks = try urls.map { url -> FlutterStandardTypedData in
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let input = try FileHandle(forReadingFrom: url)
            defer { try? input.close() }
            var data = Data()
            while let part = try input.read(upToCount: 65536), !part.isEmpty {
              remaining -= part.count
              guard remaining >= 0 else { throw CocoaError(.fileReadTooLarge) }
              data.append(part)
            }
            return FlutterStandardTypedData(bytes: data)
          }
          DispatchQueue.main.async { reply(chunks) }
        } catch {
          DispatchQueue.main.async {
            reply(FlutterError(code: "picker", message: "Cannot read images", details: nil))
          }
        }
        return
      }
      let scoped = source.startAccessingSecurityScopedResource()
      defer { if scoped { source.stopAccessingSecurityScopedResource() } }
      do {
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        try Data().write(to: dest)
        let output = try FileHandle(forWritingTo: dest)
        defer { try? output.close() }
        var total = 0
        while let chunk = try input.read(upToCount: 65536), !chunk.isEmpty {
          total += chunk.count
          guard total <= size else { throw CocoaError(.fileReadTooLarge) }
          try output.write(contentsOf: chunk)
        }
        DispatchQueue.main.async { reply(true) }
      } catch {
        DispatchQueue.main.async {
          reply(FlutterError(code: "picker", message: "Cannot read file", details: nil))
        }
      }
    }
  }

  private static func render(_ url: URL, _ region: [Int], _ images: [[Int]]) -> Data? {
    guard region.count == 5, let doc = HistoryImageReader.read(url, images),
          let page = doc.page(at: region[0]) else { return nil }
    let r = region.map { CGFloat($0) }
    guard r[1] >= 0, r[2] >= 0, r[3] > r[1], r[4] > r[2], r[3] <= 1456, r[4] <= 2064 else {
      return nil
    }
    let width: CGFloat = 1152
    let height = min(3600, (width * (r[4] - r[2]) / (r[3] - r[1])).rounded())
    let sx = width / (r[3] - r[1])
    let sy = height / (r[4] - r[2])
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    let size = CGSize(width: width, height: height)
    return UIGraphicsImageRenderer(size: size, format: format).pngData { renderer in
      let context = renderer.cgContext
      context.setFillColor(UIColor.white.cgColor)
      context.fill(CGRect(origin: .zero, size: size))
      context.translateBy(x: -r[1] * sx, y: (2064 - r[2]) * sy)
      let box = page.getBoxRect(.cropBox)
      context.scaleBy(x: sx * 1456 / box.width, y: -sy * 2064 / box.height)
      context.translateBy(x: -box.minX, y: -box.minY)
      context.drawPDFPage(page)
    }
  }
}

// Certain original papers use a single-channel JPEG 2000 index plane.
// Apple may skip the picture when its JP2 header also declares a CMYK
// palette. Let the PDF's own Indexed colour space supply that palette.
// Keep the encoded samples, stream lengths and PDF offsets unchanged.
private enum HistoryImageReader {
  static func read(_ url: URL, _ images: [[Int]]) -> CGPDFDocument? {
    if !images.isEmpty, images.count <= 32,
       var data = try? Data(contentsOf: url, options: .mappedIfSafe),
       adapt(&data, images), let source = CGDataProvider(data: data as CFData),
       let document = CGPDFDocument(source) {
      return document
    }
    return CGPDFDocument(url as CFURL)
  }

  static func adapt(_ data: inout Data, _ images: [[Int]]) -> Bool {
    let signature: [UInt8] = [0,0,0,12,106,80,32,32,13,10,135,10]
    for entry in images {
      // Luminosity masks use a white backdrop. On these CMYK pages
      // Core Graphics interprets four unit components as solid ink.
      if entry.count == 1 {
        let original = "[1.0 1.0 1.0 1.0]".utf8
        let offset = entry[0]
        guard offset >= 0, offset <= data.count - original.count else { return false }
        let range = offset..<(offset + original.count)
        guard data[range].elementsEqual(original) else { return false }
        data.replaceSubrange(range, with: "[0.0 0.0 0.0 0.0]".utf8)
        continue
      }
      guard entry.count == 2 else { return false }
      let offset = entry[0], length = entry[1]
      guard (150...4096).contains(length), offset >= 0,
            offset <= data.count - length - 10 else { return false }
      let end = offset + length
      guard data[offset..<(offset+12)].elementsEqual(signature),
            data[(end+4)..<(end+8)].elementsEqual("jp2c".utf8),
            data[end+8] == 255, data[end+9] == 79,
            let header = data.range(of: Data("ihdr".utf8), in: offset..<end),
            data.range(of: Data("pclr".utf8), in: offset..<end) != nil else { return false }
      let start = header.upperBound
      guard start + 14 <= end,
            data[(start+8)..<(start+14)].elementsEqual([0,1,7,7,1,0]) else { return false }

      var result = Data()
      func box(_ name: String, _ payload: Data) {
        var size = UInt32(payload.count + 8).bigEndian
        withUnsafeBytes(of: &size) { result.append(contentsOf: $0) }
        result.append(contentsOf: name.utf8)
        result.append(payload)
      }
      box("ihdr", Data(data[start..<(start+12)]) + Data([0,0]))
      box("colr", Data([1,0,0,0,0,0,17]))
      let plane = result
      result = Data(signature)
      box("ftyp", Data("jp2 ".utf8) + Data(count: 4) + Data("jp2 ".utf8))
      box("jp2h", plane)
      box("free", Data(count: length - result.count - 8))
      data.replaceSubrange(offset..<end, with: result)
    }
    return true
  }
}

// Hash and bound each user-selected file independently before staging it.
private func stagePdf(_ url: URL, _ directory: URL, _ expected: [String: Int],
                      _ accepted: inout Set<String>) throws -> String {
  guard let limit = expected.values.max() else { return "" }
  let scoped = url.startAccessingSecurityScopedResource()
  defer { if scoped { url.stopAccessingSecurityScopedResource() } }
  let input = try FileHandle(forReadingFrom: url)
  defer { try? input.close() }
  let temp = directory.appendingPathComponent("selecting.part")
  let fm = FileManager.default
  defer { try? fm.removeItem(at: temp) }
  try Data().write(to: temp)
  var digest = SHA256()
  var size = 0
  do {
    let output = try FileHandle(forWritingTo: temp)
    defer { try? output.close() }
    while let chunk = try input.read(upToCount: 65536), !chunk.isEmpty {
      size += chunk.count
      guard size <= limit else { return "" }
      digest.update(data: chunk)
      try output.write(contentsOf: chunk)
    }
  }
  let sha = digest.finalize().map { String(format: "%02x", $0) }.joined()
  guard expected[sha] == size, !accepted.contains(sha) else { return "" }
  let destination = directory.appendingPathComponent(sha + ".batch")
  if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
  try fm.moveItem(at: temp, to: destination)
  accepted.insert(sha)
  return sha
}

// AuthenticationServices provides the credential. The API verifies its signature
// and audience before any study records are opened.
private final class AppleLogin: NSObject, ASAuthorizationControllerDelegate,
    ASAuthorizationControllerPresentationContextProviding {
  private var observer: NSObjectProtocol?

  func observeRevocation(_ channel: FlutterMethodChannel) {
    if let observer = observer { NotificationCenter.default.removeObserver(observer) }
    observer = NotificationCenter.default.addObserver(
      forName: ASAuthorizationAppleIDProvider.credentialRevokedNotification,
      object: nil, queue: .main
    ) { _ in channel.invokeMethod("credentialChanged", arguments: nil) }
  }

  deinit {
    if let observer = observer { NotificationCenter.default.removeObserver(observer) }
  }

  private var reply: FlutterResult?
  private var window: UIWindow?
  private var state = ""
  private var controller: ASAuthorizationController?

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let provider = ASAuthorizationAppleIDProvider()
    if call.method == "authorized", let user = call.arguments as? String {
      provider.getCredentialState(forUserID: user) { status, error in
        DispatchQueue.main.async {
          if error != nil { result(nil); return }
          result(status == .authorized)
        }
      }
      return
    }
    guard call.method == "signIn" else { result(FlutterMethodNotImplemented); return }
    guard reply == nil, let anchor = UIApplication.shared.connectedScenes
      .compactMap({ $0 as? UIWindowScene })
      .first(where: { $0.activationState == .foregroundActive })?.windows
      .first(where: { $0.isKeyWindow }) else {
      result(FlutterError(code: "unavailable", message: nil, details: nil)); return
    }
    let request = provider.createRequest()
    // No name or email scopes. Only the opaque Apple subject is needed.
    state = UUID().uuidString
    request.state = state
    request.nonce = call.arguments as? String
    let auth = ASAuthorizationController(authorizationRequests: [request])
    auth.delegate = self
    auth.presentationContextProvider = self
    window = anchor
    reply = result
    controller = auth
    auth.performRequests()
  }

  func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
    return window!
  }

  private func finish(_ value: Any) {
    let result = reply
    reply = nil
    controller = nil
    window = nil
    state = ""
    result?(value)
  }

  func authorizationController(controller: ASAuthorizationController,
                               didCompleteWithAuthorization authorization: ASAuthorization) {
    guard controller === self.controller else { return }
    guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
          credential.state == state, let data = credential.identityToken,
          let token = String(data: data, encoding: .utf8) else {
      finish(FlutterError(code: "invalid", message: nil, details: nil)); return
    }
    finish(["user": credential.user, "token": token])
  }

  func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
    guard controller === self.controller else { return }
    let canceled = (error as? ASAuthorizationError)?.code == .canceled
    finish(FlutterError(code: canceled ? "canceled" : "failed", message: nil, details: nil))
  }
}
