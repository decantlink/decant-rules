#!/usr/bin/env swift
import AppKit
import CryptoKit
import Foundation

// Run by the maintainer in their own terminal, never through an agent session, so the keys never
// land in a transcript. Run from the repo root, on macOS 26 or later. Input: the Ed25519 key, then
// the ML-DSA-87 seed, each as 64 hex characters, on one line separated by a space at the hidden
// prompt (stdin also accepts a newline). Writes both signatures only after both verify.

let bundleURL = URL(fileURLWithPath: "dist/rules.bundle.json")
let ed25519SignatureURL = URL(fileURLWithPath: "dist/rules.bundle.json.sig")
let ed25519PublicKeyURL = URL(fileURLWithPath: "keys/managed_public.key")
let mldsaSignatureURL = URL(fileURLWithPath: "dist/rules.bundle.json.mldsa87.sig")
let mldsaPublicKeyURL = URL(fileURLWithPath: "keys/managed_mldsa87_public.key")

func fail(_ message: String) -> Never {
  FileHandle.standardError.write(Data("error: \(message)\n".utf8))
  exit(1)
}

// Until the ML-DSA-87 public key is committed, the bundle is signed with Ed25519 alone.
let signsMLDSA = FileManager.default.fileExists(atPath: mldsaPublicKeyURL.path)
let expectedKeyCount = signsMLDSA ? 2 : 1

func readKeys() -> [String] {
  guard isatty(STDIN_FILENO) != 0 else {
    let text = String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self)
    return text.split(whereSeparator: \.isWhitespace).map(String.init)
  }
  var keys: [String] = []
  var buffer = [CChar](repeating: 0, count: 512)
  defer { buffer.withUnsafeMutableBufferPointer { _ = memset_s($0.baseAddress, $0.count, 0, $0.count) } }
  // readpassphrase can drop a pasted line after the first, so a missing seed gets its own prompt.
  while keys.count < expectedKeyCount {
    let prompt =
      keys.isEmpty
      ? (signsMLDSA ? "Ed25519 key and ML-DSA-87 seed (hidden): " : "Ed25519 key (hidden): ")
      : "ML-DSA-87 seed (hidden): "
    guard readpassphrase(prompt, &buffer, buffer.count, RPP_REQUIRE_TTY) != nil else {
      fail("could not read the keys from the terminal")
    }
    let line = String(cString: buffer).split(whereSeparator: \.isWhitespace).map(String.init)
    guard !line.isEmpty else {
      fail("no key entered")
    }
    keys += line
  }
  // Anything pasted after the keys must not reach the shell once this exits.
  tcflush(STDIN_FILENO, TCIFLUSH)
  return keys
}

let keys = readKeys()

// Copying the keys from the password manager leaves them on the clipboard (and Universal Clipboard).
let pasteboard = NSPasteboard.general
if let clipboard = pasteboard.string(forType: .string), keys.contains(where: { clipboard.contains($0) }) {
  pasteboard.clearContents()
  print("cleared the clipboard")
}

guard keys.count == expectedKeyCount else {
  fail(
    signsMLDSA
      ? "expected the Ed25519 key and then the ML-DSA-87 seed, 64 hex characters each"
      : "expected only the Ed25519 key: \(mldsaPublicKeyURL.path) is not committed yet")
}

func bytes(fromHex text: String) -> [UInt8]? {
  let hex = Array(text.utf8)
  guard hex.count == 64, text.allSatisfy(\.isHexDigit) else { return nil }
  return stride(from: 0, to: 64, by: 2).compactMap { UInt8(String(decoding: hex[$0..<$0 + 2], as: UTF8.self), radix: 16) }
}

func pinnedKey(at url: URL) -> Data {
  guard let key = try? Data(contentsOf: url) else {
    fail("missing \(url.path)")
  }
  return key
}

guard let bundleBytes = try? Data(contentsOf: bundleURL) else {
  fail("missing \(bundleURL.path)")
}

guard let ed25519Bytes = bytes(fromHex: keys[0]),
  let ed25519Key = try? Curve25519.Signing.PrivateKey(rawRepresentation: ed25519Bytes)
else {
  fail("the first key is not 64 hex characters")
}
let ed25519Pinned = pinnedKey(at: ed25519PublicKeyURL)
guard ed25519Key.publicKey.rawRepresentation == ed25519Pinned else {
  fail("the first key does not match \(ed25519PublicKeyURL.path); the Ed25519 key comes first")
}
guard let ed25519Signature = try? ed25519Key.signature(for: bundleBytes),
  let ed25519Verifier = try? Curve25519.Signing.PublicKey(rawRepresentation: ed25519Pinned),
  ed25519Verifier.isValidSignature(ed25519Signature, for: bundleBytes)
else {
  fail("Ed25519 signing failed or the signature does not verify against \(ed25519PublicKeyURL.path)")
}
var signatures = [(ed25519SignatureURL, ed25519Signature)]

if signsMLDSA {
  guard let mldsaVerifier = try? MLDSA87.PublicKey(rawRepresentation: pinnedKey(at: mldsaPublicKeyURL)) else {
    fail("\(mldsaPublicKeyURL.path) is not an ML-DSA-87 public key")
  }
  guard let seed = bytes(fromHex: keys[1]) else {
    fail("the second key is not 64 hex characters")
  }
  // Passing the pinned public key makes CryptoKit check that the seed derives it.
  guard let mldsaKey = try? MLDSA87.PrivateKey(seedRepresentation: seed, publicKey: mldsaVerifier) else {
    fail("the second key does not match \(mldsaPublicKeyURL.path); the ML-DSA-87 seed comes second")
  }
  // No context: decant-core verifies with the empty context.
  guard let mldsaSignature = try? mldsaKey.signature(for: bundleBytes),
    mldsaVerifier.isValidSignature(mldsaSignature, for: bundleBytes)
  else {
    fail("ML-DSA-87 signing failed or the signature does not verify against \(mldsaPublicKeyURL.path)")
  }
  signatures.append((mldsaSignatureURL, mldsaSignature))
} else {
  print("warning: \(mldsaPublicKeyURL.path) is not committed yet; signing with Ed25519 only")
}

for (url, signature) in signatures {
  do {
    try signature.write(to: url, options: .atomic)
  } catch {
    fail("could not write \(url.path): \(error)")
  }
}
let written = signatures.map { "\($0.0.path) (\($0.1.count)B)" }.joined(separator: ", ")
print("signed \(bundleBytes.count)B bundle -> \(written), each verified against its key in keys/")
