# decant-rules — Decant rule database (public)

The rule data + its normative contract. Authoring sources are human-reviewed and compiled
into one signed bundle that `decant-core` loads. Data repo: the only code is the build, check,
signing and verify tools in `tools/`.

## Structure

```
SCHEMA.md                   the normative contract — read first
schema/rule.schema.json     JSON Schema for one rule
schema/bundle.schema.json   JSON Schema for the delivery bundle
rules/*.json                authoring source, per category (human-reviewed)
dist/rules.bundle.json      compiled delivery bundle (built locally, committed)
dist/*.sig                  its Ed25519 and ML-DSA-87 signatures (SCHEMA.md §5.1; signed locally)
keys/                       the pinned public keys; private keys never enter the repo
fixtures/url-fidelity.json  acceptance corpus engines must pass (surgical-splice fidelity)
fixtures/semantic-safety.json  functional parameters the rules must never strip
tools/build-bundle.sh       rules/*.json -> dist (--bump to rebuild, --check to verify)
tools/check-generation.sh   CI gate: any change under dist/ needs exactly base generation + 1
tools/sign-bundle.swift     local signer (both signatures); the maintainer runs it, never an agent or CI
tools/generate-mldsa87-key.swift  one-time ML-DSA-87 key generation; the maintainer runs it, never an agent
tools/verify-bundle/        CI check: verifies dist/ through decant-core's RuleBundleLoader
tools/test/                 tests for the tools above, with throwaway keys only
```

## Commands

- Add/edit a rule: edit `rules/<category>.json` per `SCHEMA.md`; validate against `schema/rule.schema.json`.
- Rebuild dist: `tools/build-bundle.sh --bump`; check it: `tools/build-bundle.sh --check`.
- Verify signatures (macOS 26+, a `decant-core` checkout at `CORE_REF`):
  `DECANT_CORE_PATH=<checkout> swift run --package-path tools/verify-bundle verify-bundle .`
- Test the tools: `DECANT_CORE_PATH=<checkout> tools/test/test-signing.sh`.
- CI (`validate`): generation +1, schema, rules-vs-dist consistency, Ed25519 signature against
  `keys/managed_public.key` with OpenSSL (`keys/dev_public.key` signs nothing current).
  CI (`fixtures`, macOS): at `decant-core` `CORE_REF`, the fixture suites against this bundle,
  both signatures through `RuleBundleLoader(requiredSignatures:)`, and the tool tests. Until
  `keys/managed_mldsa87_public.key` is committed, the loader check requires Ed25519 only and
  prints a warning; once that key or the ML-DSA-87 signature exists, both are required.

## Publishing

Merging to `main` publishes: apps fetch `dist/` from GitHub raw (~5-minute cache). A rules PR:
edit `rules/` + fixtures → `tools/build-bundle.sh --bump` → the maintainer signs locally → CI →
merge. Every change to `dist/` is exactly +1 generation, a signature alone included; fixes roll
forward, never back. Agents prepare everything except signing and key generation, and never read,
generate or print a private key or seed, except throwaway keys made by `tools/test/` outside the
repo.

Before opening a rules PR, run `tools/check-core-ref.sh`. If it warns that `CORE_REF` is behind the
latest `decant-core` tag, say so in the PR description and tell the maintainer; do not bump
`CORE_REF` unasked. CI runs the same check as a warning. `CORE_REF` may lead the app's version
when the bundle's signature checks need a newer verifier; the maintainer decides that too.

## Conventions

- **Three formats, one contract:** authoring (`rules/*.json`) → delivery (signed bundle) → runtime (compiled, in `decant-core` only). Keep them distinct.
- Rule `id` is a stable namespaced merge key (e.g. `social.twitter`), not a UUID.
- `hostRegex` matchers must be anchored `^…$` (enforced by `decant-core`'s `RuleValidator`, not the schema).

## Contracts

- Rule data format → **canonical here**: `SCHEMA.md` + `schema/*.json` (versioned by `schemaVersion` + monotonic `generation`). Consumed by `decant-core`.

## Pointers
- Consumed by `decant-core` (loads the signed bundle).

<!-- Update on: schema change, new rule category, changed bundle/signature scheme, new fixture format. -->
