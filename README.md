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
- Apple iTunes Search API provides music catalog metadata and store links; preview clips are not treated as full-track streams.
- LRCLIB provides automatic synced/plain lyric matching, with manual LRC import retained as a fallback.
- MusicBrainz is available as an auxiliary recording metadata lookup.
- The optional Netease gateway is in `server/netease-gateway`; it adapts a separately operated NeteaseCloudMusicApi Enhanced instance. See its README for Docker deployment and security configuration.
- Gateway stream availability depends on upstream rights, region, account entitlements and service stability. No DRM or access controls are bypassed.

## Build
Install XcodeGen, then run:
xcodegen generate
xcodebuild -project IHORMusic.xcodeproj -scheme IHORMusic -destination 'generic/platform=iOS' build

GitHub Actions builds an unsigned IPA on pushes to main and publishes it as a workflow artifact and GitHub Release asset. Sign the IPA with your own certificate and provisioning profile before installing.
