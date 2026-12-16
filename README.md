# IHOR MUSIC

A native iOS music player built with SwiftUI, AVFoundation, MediaPlayer, and SwiftData.

## Project

- **Bundle ID:** `com.ihor.music`
- **Minimum iOS:** 17.0
- **Language:** Swift 5.9
- **Project generation:** XcodeGen

## Build

Install XcodeGen, then run:

```sh
xcodegen generate
xcodebuild -project IHORMusic.xcodeproj -scheme IHORMusic -destination 'generic/platform=iOS' build
```

GitHub Actions builds an unsigned IPA on pushes to `main` and publishes it as a workflow artifact and GitHub Release asset. Sign the IPA with your own certificate and provisioning profile before installing.

## Initial features

- Native tab-based interface
- Local audio file import and persistent library
- AVPlayer playback
- Mini player and full-screen now-playing view
- Lock Screen / Control Center remote playback commands
- Dark visual foundation
