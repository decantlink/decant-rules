#!/usr/bin/env swift
import CryptoKit
import Foundation

// Test only: makes throwaway keys in <dir>, which must not be the repo. Writes both public keys to
// <dir>/keys/, an ML-DSA-87 signature over <dir>/dist/rules.bundle.json made with a non-empty
// context to <dir>/wrong-context.sig, and prints "<Ed25519 key hex> <ML-DSA-87 seed hex>".

let dir = URL(fileURLWithPath: CommandLine.arguments[1])
let ed25519 = Curve25519.Signing.PrivateKey()
let mldsa = try MLDSA87.PrivateKey()
let bundle = try Data(contentsOf: dir.appending(path: "dist/rules.bundle.json"))

try ed25519.publicKey.rawRepresentation.write(to: dir.appending(path: "keys/managed_public.key"))
try mldsa.publicKey.rawRepresentation.write(to: dir.appending(path: "keys/managed_mldsa87_public.key"))
try mldsa.signature(for: bundle, context: Data("x".utf8)).write(to: dir.appending(path: "wrong-context.sig"))

func hex(_ bytes: Data) -> String { bytes.map { String(format: "%02x", $0) }.joined() }
print(hex(ed25519.rawRepresentation), hex(mldsa.seedRepresentation))
