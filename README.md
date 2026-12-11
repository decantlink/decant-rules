# decant-rules

The open tracker-parameter rule database for [Decant](https://decant.link). Plain data, MIT.

`decant-core` (and any future port) consumes these rules to strip tracking parameters from
URLs on-device. Rules are **data, not code** — updated here, delivered out-of-band, never
requiring an app release.

## Layout

```
SCHEMA.md                  the normative contract — read this first
schema/rule.schema.json    JSON Schema for one rule
schema/bundle.schema.json  JSON Schema for the delivery bundle
rules/*.json               authoring source — per-category, human-reviewed
dist/rules.bundle.json     compiled delivery bundle + its two .sig files (built and signed locally, committed)
keys/                      pinned public keys
fixtures/url-fidelity.json acceptance corpus for engines (surgical-splice fidelity)
fixtures/semantic-safety.json  functional parameters the rules must never strip
tools/                     bundle build, generation check, signing, signature verify
```

## Contributing a rule

1. Add or edit the relevant `rules/<category>.json` entry. One rule = one reviewable diff.
2. Host-scope by enumerating domains as a `suffix` list (e.g. all Amazon ccTLDs) — see
   SCHEMA.md §3. Reach for `hostRegex` only when a list cannot express the match.
3. Strip only **tracking** params. When unsure a param is safe to remove, don't — a false
   positive silently breaks a link, which is worse than a missed tracker.
4. Don't copy another project's rule file wholesale (SCHEMA.md §8). Curate; attribute derivations.

## Delivery & integrity

`rules/*.json` are compiled into `dist/rules.bundle.json` with a monotonic `generation`, and
the exact bytes are signed twice, with Ed25519 (`rules.bundle.json.sig`) and with the
post-quantum ML-DSA-87 (`rules.bundle.json.mldsa87.sig`), locally by the maintainer; CI only
verifies. Clients verify the signatures over the served bytes before parsing: builds that pin
both keys require both, and older builds verify the Ed25519 file alone. They refuse a bundle
whose `generation` isn't higher than the one they hold. See SCHEMA.md §5.

## Publishing

Merging to `main` publishes. Apps download `dist/rules.bundle.json` and its signatures from
`https://raw.githubusercontent.com/decantlink/decant-rules/main/dist/`, which GitHub caches
for about 5 minutes, so devices see a merge within minutes of their next check.

1. Open a PR with the `rules/*.json` change and any fixture updates.
2. Rebuild the bundle: `tools/build-bundle.sh --bump` (generation + 1, `generatedAt` = now).
3. The maintainer signs in their own terminal, on macOS 26 or later, with
   `swift tools/sign-bundle.swift`. At the hidden prompt (or on stdin) they enter the Ed25519 key
   and then the ML-DSA-87 seed, 64 hex characters each, separated by a space. The signer writes
   both `.sig` files only after both verify, and the maintainer commits both.
4. CI checks the schema, rules-vs-bundle consistency, both signatures, the +1 generation rule,
   and runs the fixtures against the real engine.
5. Merge = publish. If `main` gained a publish meanwhile, take its `dist/`, bump and sign again.
   A bad publish is fixed by another +1 publish, never by lowering `generation`.

The ML-DSA-87 key is created once, by the maintainer in their own terminal:
`swift tools/generate-mldsa87-key.swift` writes `keys/managed_mldsa87_public.key` and prints the
seed once for the password manager. Until that public key is committed, the signer and CI use
Ed25519 alone.
