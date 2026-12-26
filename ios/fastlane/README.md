fastlane documentation
----

# Installation

Make sure you have the latest version of the Xcode command line tools installed:

```sh
xcode-select --install
```

For _fastlane_ installation instructions, see [Installing _fastlane_](https://docs.fastlane.tools/#installing-fastlane)

# Available Actions

## iOS

### ios seed_db

```sh
[bundle exec] fastlane ios seed_db
```

Rebuild the offline aib_seed.sqlite database bundled in AIBCore

### ios register_app

```sh
[bundle exec] fastlane ios register_app
```

Register org.aibproject.ios (Axiom Interpretive Bible) in Apple Developer Portal and App Store Connect

### ios beta

```sh
[bundle exec] fastlane ios beta
```

Build and upload a signed TestFlight beta build

### ios release

```sh
[bundle exec] fastlane ios release
```

Build and upload a signed App Store Connect release candidate without submitting for review

### ios test

```sh
[bundle exec] fastlane ios test
```

Run AIBCore Swift package tests

----

This README.md is auto-generated and will be re-generated every time [_fastlane_](https://fastlane.tools) is run.

More information about _fastlane_ can be found on [fastlane.tools](https://fastlane.tools).

The documentation of _fastlane_ can be found on [docs.fastlane.tools](https://docs.fastlane.tools).
