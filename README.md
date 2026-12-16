# IHOR MUSIC

A native iOS music player built with SwiftUI, AVFoundation, MediaPlayer, and SwiftData.

## Project
- Bundle ID: com.ihor.music
- Minimum iOS: iOS 17.0
- Language: Swift 5.9
- Project generation: XcodeGen

## Current experience
- Discover, Search, Library, Player and Settings screens
- Perspective 3D album-cover wall and local audio import
- Queue, next/previous, automatic advance and background playback
- Apple iTunes catalog search and preview fallback
- LRCLIB lyric matching and synchronized LRC display
- Direct-device Netease login, liked songs, playlists, paginated playlist tracks, stream URLs and lyrics

## Netease direct-device integration
- Implements a provider-neutral \`MusicSource\` contract and a \`NeteaseSource\` adapter.
- API paths are centralized in \`NeteaseAPIEndpoints\`.
- QR login uses the endpoint paths configured there. Cookie data is stored only in iOS Keychain; the HTTP session disables shared cookie storage and automatic cookie persistence.
- The app does not send account cookies or credentials to any third-party server.
- This uses unofficial endpoints for personal use only. Endpoint availability, QR login, stream URLs, account verification, regional restrictions and copyright entitlements are controlled by the provider and may change. No DRM or access controls are bypassed.
- Stream links may expire. On AVPlayer failure, the app requests a fresh link once, then skips the failed track. If an online stream cannot be used, matching local audio or an Apple iTunes preview is used when available.
- Adjustable quality options: standard, higher, exhigh, lossless and hires. Playlist page size: 100. QR polling interval: 2.5 seconds.

## Build
Install XcodeGen, then run:
\`\`\`sh
xcodegen generate
xcodebuild -project IHORMusic.xcodeproj -scheme IHORMusic -destination 'generic/platform=iOS' build
\`\`\`

GitHub Actions builds an unsigned IPA on pushes to main and publishes it as a workflow artifact and GitHub Release asset. Sign the IPA with your own certificate and provisioning profile before installing.
