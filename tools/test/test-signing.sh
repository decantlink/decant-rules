#!/bin/sh
# Tests the signing tools and the CI verify step with throwaway keys in a temporary directory
# outside the repo. Needs macOS 26 or later and DECANT_CORE_PATH (see tools/verify-bundle).
# Run from the repo root.
set -eu

: "${DECANT_CORE_PATH:?set DECANT_CORE_PATH to a decant-core checkout}"
repo=$(pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

swift build --package-path tools/verify-bundle >/dev/null
verify="$(swift build --package-path tools/verify-bundle --show-bin-path)/verify-bundle"

mkdir "$work/dist" "$work/keys"
cp dist/rules.bundle.json "$work/dist/"
cd "$work"
ed=dist/rules.bundle.json.sig
ml=dist/rules.bundle.json.mldsa87.sig
mlkey=keys/managed_mldsa87_public.key

# expect <ok|fail> <label> <command...>: runs the command and prints its last line as evidence.
expect() {
  want=$1 label=$2
  shift 2
  if "$@" >out.log 2>&1; then got=ok; else got=fail; fi
  if [ "$got" != "$want" ]; then
    echo "FAIL: $label: expected $want, got $got" >&2
    cat out.log >&2
    exit 1
  fi
  echo "ok   $label -> $got: $(tail -n 1 out.log)"
}

sign() { printf '%s\n' "$1" | swift "$repo/tools/sign-bundle.swift"; }
restore() { cp good.ed "$ed"; cp good.ml "$ml"; cp good.mlkey "$mlkey"; }

# shellcheck disable=SC2046 # two hex words, split on purpose
set -- $(swift "$repo/tools/test/make-test-keys.swift" "$work")
keys="$1 $2"
cp "$mlkey" good.mlkey

echo "signer"
expect ok "signs with both keys on one line" sign "$keys"
[ "$(wc -c < "$ed")" -eq 64 ] && [ "$(wc -c < "$ml")" -eq 4627 ] || { echo "FAIL: signature sizes" >&2; exit 1; }
cp "$ed" good.ed
cp "$ml" good.ml
expect ok "signs with the keys on two lines" sign "$1
$2"
expect fail "rejects the keys in the wrong order" sign "$2 $1"
expect fail "rejects an ML-DSA-87 seed for another key" sign "$1 $(openssl rand -hex 32)"
expect fail "rejects a missing ML-DSA-87 seed" sign "$1"
restore
before=$(cat "$ed" "$ml" | shasum)
sign "$1 $(openssl rand -hex 32)" >/dev/null 2>&1 || true
[ "$(cat "$ed" "$ml" | shasum)" = "$before" ] || { echo "FAIL: a failed run changed dist/" >&2; exit 1; }
echo "ok   a failed run leaves both signatures untouched"
rm "$mlkey" "$ml"
expect ok "signs with Ed25519 alone while the ML-DSA-87 key is absent" sign "$1"
[ ! -e "$ml" ] || { echo "FAIL: wrote an ML-DSA-87 signature without its key" >&2; exit 1; }
restore

echo "CI verify step (decant-core loader)"
expect ok "accepts both valid signatures" "$verify" .
perl -0777 -pe 'substr($_, 100, 1) ^= "\x01"' good.ml > "$ml"
expect fail "rejects a bit-flipped ML-DSA-87 signature" "$verify" .
head -c 4626 good.ml > "$ml"
expect fail "rejects a truncated ML-DSA-87 signature" "$verify" .
cp wrong-context.sig "$ml"
expect fail "rejects an ML-DSA-87 signature made with a context" "$verify" .
cp good.ml "$ed"
cp good.ed "$ml"
expect fail "rejects swapped signatures" "$verify" .
restore
perl -0777 -pe 'substr($_, 50, 1) ^= "\x01"' good.ed > "$ed"
expect fail "rejects a bit-flipped Ed25519 signature" "$verify" .
restore
rm "$ml"
expect fail "rejects a missing ML-DSA-87 signature once its key exists" "$verify" .
restore
rm "$mlkey"
expect fail "rejects an ML-DSA-87 signature without its key" "$verify" .
rm "$ml"
expect ok "accepts Ed25519 alone while neither ML-DSA-87 file exists" "$verify" .
restore
printf ' ' >> dist/rules.bundle.json
expect fail "rejects a bundle changed after signing" "$verify" .

echo "key generator"
expect fail "refuses to run outside a terminal" swift "$repo/tools/generate-mldsa87-key.swift" gen.key
[ ! -e gen.key ] || { echo "FAIL: wrote a key outside a terminal" >&2; exit 1; }
# script(1) gives it a terminal; its output, the throwaway seed included, goes nowhere.
printf '\n' | script -q /dev/null swift "$repo/tools/generate-mldsa87-key.swift" gen.key >/dev/null
[ "$(wc -c < gen.key)" -eq 2592 ] || { echo "FAIL: generated public key size" >&2; exit 1; }
echo "ok   writes a 2,592-byte public key"
printf '\n' | script -q /dev/null swift "$repo/tools/generate-mldsa87-key.swift" gen.key >gen.log 2>&1 || true
grep -q 'must not exist yet' gen.log || { echo "FAIL: overwrote an existing key" >&2; exit 1; }
echo "ok   refuses to overwrite an existing key"

echo "all signing tests passed"
