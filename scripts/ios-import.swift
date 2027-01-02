// Import the encrypted PKCS#12 directly from the step environment, never argv.
import Foundation
import Security

let env = ProcessInfo.processInfo.environment
guard let encoded = env["IOS_CERTIFICATE_BASE64"],
      let data = Data(base64Encoded: encoded.components(separatedBy: .whitespacesAndNewlines).joined()),
      let password = env["IOS_CERTIFICATE_PASSWORD"], !password.isEmpty,
      let path = env["SIGNING_KEYCHAIN"] else {
    fatalError("Missing or invalid iOS signing inputs")
}
var chain: SecKeychain?
guard SecKeychainOpen(path, &chain) == errSecSuccess, let keychain = chain else {
    fatalError("Temporary keychain unavailable")
}
// Authorize the system signer explicitly. The runner cannot answer Keychain prompts.
var signer: SecTrustedApplication?
var acl: SecAccess?
guard SecTrustedApplicationCreateFromPath("/usr/bin/codesign", &signer) == errSecSuccess,
      let trustedSigner = signer,
      SecAccessCreate("Runner distribution" as CFString, [trustedSigner] as CFArray, &acl) == errSecSuccess,
      let signingAccess = acl else {
    fatalError("Cannot configure signing access")
}
let options: [String: Any] = [
    kSecImportExportAccess as String: signingAccess,
    kSecImportExportPassphrase as String: password,
    kSecImportExportKeychain as String: keychain
]
var items: CFArray?
guard SecPKCS12Import(data as CFData, options as CFDictionary, &items) == errSecSuccess else {
    fatalError("Cannot import iOS signing identity. Check P12 and password.")
}
