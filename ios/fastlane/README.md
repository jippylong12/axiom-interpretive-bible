# Axiom Interpretive Bible — Fastlane

Run commands from `ios/` (set `ASC_KEY_PATH` if your App Store Connect API key JSON is not at `~/Clients/_self/apple/asc-key.json`).

- `cd ios && fastlane register_app` — Register `org.aibproject.ios` ("Axiom Interpretive Bible") in Apple Developer Portal & App Store Connect.
- `cd ios && fastlane beta` — Rebuild `aib_seed.sqlite`, increment build number, archive a signed App Store IPA, and upload to TestFlight.
- `cd ios && fastlane release` — Rebuild `aib_seed.sqlite`, archive a signed App Store IPA, and upload metadata/binary to App Store Connect (without submitting for review).
- `cd ios && fastlane seed_db` — Rebuild `ios/Packages/AIBCore/Sources/AIBCore/Resources/aib_seed.sqlite`.
- `cd ios && fastlane test` — Run `swift test --package-path Packages/AIBCore`.
