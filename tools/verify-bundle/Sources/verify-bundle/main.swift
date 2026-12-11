import DecantCore
import DecantCoreFoundation
import Foundation

// Usage: verify-bundle [repo root]. Loads dist/ through decant-core's own loader, the path the app
// takes, so a pass here means clients accept these exact bytes and signatures.

let ed25519Name = "rules.bundle.json.sig"
let mldsaName = "rules.bundle.json.mldsa87.sig"
let mldsaKeyPath = "keys/managed_mldsa87_public.key"

let root = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? ".")

func read(_ path: String) -> Data? {
  try? Data(contentsOf: root.appending(path: path))
}

func fail(_ message: String) -> Never {
  FileHandle.standardError.write(Data("error: \(message)\n".utf8))
  exit(1)
}

func warn(_ message: String) {
  print(ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true" ? "::warning::\(message)" : "warning: \(message)")
}

guard let bundle = read("dist/rules.bundle.json") else {
  fail("missing dist/rules.bundle.json")
}
guard let ed25519Key = read("keys/managed_public.key"),
  let ed25519Verifier = try? Ed25519SignatureVerifier(rawPublicKey: ed25519Key)
else {
  fail("keys/managed_public.key is missing or not a 32-byte Ed25519 public key")
}
var verifiers: [String: any SignatureVerifier] = [ed25519Name: ed25519Verifier]

// Until the maintainer commits the ML-DSA-87 public key, Ed25519 alone is required. Once the key
// or its signature exists, both signatures are required.
switch (read(mldsaKeyPath), read("dist/\(mldsaName)")) {
case (let key?, _):
  guard let verifier = try? MLDSA87SignatureVerifier(rawPublicKey: key) else {
    fail("\(mldsaKeyPath) is not a 2,592-byte ML-DSA-87 public key")
  }
  verifiers[mldsaName] = verifier
case (nil, _?):
  fail("dist/\(mldsaName) is published but \(mldsaKeyPath) is missing")
case (nil, nil):
  warn("\(mldsaKeyPath) is not committed yet; only the Ed25519 signature is required")
}

var signatures: [String: Data] = [:]
for name in [ed25519Name, mldsaName] {
  signatures[name] = read("dist/\(name)")
}

do {
  let loaded = try RuleBundleLoader(requiredSignatures: verifiers)
    .load(bundleBytes: bundle, signatures: signatures, cachedGeneration: nil)
  print("generation \(loaded.generation): \(verifiers.keys.sorted().joined(separator: " and ")) verified by decant-core's loader")
} catch {
  // The loader reports every signature failure as one case; name the files for the log.
  let failing = verifiers.keys.sorted().filter { name in
    guard let signature = signatures[name], let verifier = verifiers[name] else { return true }
    return !verifier.verify(signature, of: bundle)
  }
  fail("decant-core's loader rejected dist/ (\(error)); failing: \(failing.isEmpty ? "no signature" : failing.joined(separator: ", "))")
}
