#!/usr/bin/env swift
import CryptoKit
import Foundation

// Run once by the maintainer in their own terminal, never through an agent session, from the repo
// root on macOS 26 or later. Creates a fresh ML-DSA-87 seed, writes only the public key, and
// prints the seed once for the password manager. Usage: [output path], by default
// keys/managed_mldsa87_public.key. An existing file is never overwritten.

let outputURL = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "keys/managed_mldsa87_public.key")

func fail(_ message: String) -> Never {
  FileHandle.standardError.write(Data("error: \(message)\n".utf8))
  exit(1)
}

guard isatty(STDIN_FILENO) != 0, isatty(STDOUT_FILENO) != 0 else {
  fail("run this in your own terminal: it prints the seed there, once")
}

let probe = Data("decant-rules key check".utf8)
guard let key = try? MLDSA87.PrivateKey(),
  let rederived = try? MLDSA87.PrivateKey(seedRepresentation: key.seedRepresentation, publicKey: key.publicKey),
  let signature = try? rederived.signature(for: probe),
  key.publicKey.isValidSignature(signature, for: probe)
else {
  fail("the new key failed its self-check; nothing was written")
}

// Written before the seed is shown, so a failed write never leaves a seed without its public key.
do {
  try key.publicKey.rawRepresentation.write(to: outputURL, options: .withoutOverwriting)
} catch {
  fail("could not write \(outputURL.path) (it must not exist yet): \(error.localizedDescription)")
}

let seedHex = key.seedRepresentation.map { String(format: "%02x", $0) }.joined()
print("""
  wrote the \(key.publicKey.rawRepresentation.count)B public key to \(outputURL.path)

  ML-DSA-87 seed. It exists nowhere else. Add it to the signing entry in your password manager,
  after the Ed25519 key and separated by a space:

  \(seedHex)

  Press Return once it is stored; the screen and scrollback are then cleared.
  """)
_ = readLine()
print("\u{1B}[3J\u{1B}[2J\u{1B}[H", terminator: "")
