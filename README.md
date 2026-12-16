# IHOR MUSIC

A native iOS music player built with SwiftUI, AVFoundation, MediaPlayer, and SwiftData.

## Project
- Bundle ID: com.ihor.music
- Minimum iOS: 17.0
- Language: Swift 5.9
- Project generation: XcodeGen

## Current experience
- Dark four-tab interface: Discover, Library, Player, Settings
- Perspective 3D horizontal album-cover wall with procedural artwork
- Local audio import with title, artist, album, duration, and embedded artwork metadata
- Direct HTTP(S) audio stream entries
- Queue, next/previous, automatic advance, and Lock Screen / Control Center controls
- Manual LRC lyric import and synchronized lyric highlighting
- Dynamic player background preference
- In-app language selection: follow system, English, or Simplified Chinese
- Background audio session configured for uninterrupted playback
- Music, artwork, and lyric files stored locally

## Online sources
Direct HTTP(S) streams are supported. A provider protocol is included for third-party catalog API adapters; an actual provider requires a selected service endpoint and authentication configuration.

## Build
Install XcodeGen, then run:
xcodegen generate
xcodebuild -project IHORMusic.xcodeproj -scheme IHORMusic -destination 'generic/platform=iOS' build

GitHub Actions builds an unsigned IPA on pushes to main and publishes it as a workflow artifact and GitHub Release asset. Sign the IPA with your own certificate and provisioning profile before installing.
