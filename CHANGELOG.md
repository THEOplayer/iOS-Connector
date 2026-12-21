# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## Unreleased

### Added

- Conviva
  - Added reporting of the `LIVE_LATENCY` and `IS_AT_LIVE_EDGE` playback metrics for live streams.

### Changed

- Conviva
  - Bumped the Conviva SDK dependency to 4.4.1.

### Fixed

- Conviva
  - Fixed an issue where failed OptiView Ads ad breaks were reported to Conviva without an ad position.
  - Fixed an issue where the Conviva connector reported `unknown` as the stream URL for THEOlive sources.
- SideloadedSubtitle
  - Fixed an issue where sideloaded subtitles were not loaded when their URL contained percent-escaped characters, for example `%20` for a space or `%2B` in a signed token.
  - Fixed an issue where the connector requested each playlist a second time, so sideloaded subtitles were missing when the playlist URL could be used only once.
  - Fixed an issue where playlist lines that needed no change were rewritten, which could change the order of attributes, segment titles, signed URLs that contain `URI=`, and line endings.
  - Fixed an issue where a segment title that contained digits could cut the variant playlist short or give the subtitle track a wrong duration.
  - Fixed an issue where playlist URLs that mixed raw spaces and percent-escaped characters were escaped a second time.
  - Fixed an issue where relative `SERVER-URI`, `X-ASSET-URI` and `X-ASSET-LIST` URLs were not made absolute, including when they contain HLS variables.
  - Fixed an issue where a sideloaded subtitle was not loaded when its URL contained a fragment (`#`) or an IPv6 address.
  - Fixed an issue where percent-escapes in subtitle text, for example `100%25`, were decoded for SRT subtitles and for subtitles with a timestamp or automatic synchronization.

## [11.0.8] - 2026-11-19

### Changed

- New CocoaPods connector releases are now published exclusively to the [OptiView Player specs repository](https://github.com/THEOplayer/cocoapods-specs). Add `source 'https://github.com/THEOplayer/cocoapods-specs.git'` before `source 'https://cdn.cocoapods.org/'` in your Podfile to receive new releases. Keep the public source for third-party dependencies.

### Fixed

- Conviva
  - Fixed an issue where the Paused player state was reported to Conviva after the session had ended.
- SideloadedSubtitle
  - Fixed an issue where variant playlists failed to load when the master playlist listed them as relative URIs with a query string, because the query string was percent-encoded into the path.
  - Fixed an issue where percent-escaped characters in playlist URIs (for example `%2B`, `%2F` or `%3D` in a signed token) were decoded, which could break segment, key or variant requests.

## [11.0.7] - 2026-11-05

### Fixed

- SideloadedSubtitle
  - Fixed an issue where subtitles failed to load after the app returned from the background, because the system had closed the connector's local server.
  - Fixed an issue where the connector's local server kept running after its source was replaced or the player was destroyed.

## [11.0.6] - 2026-09-14

### Fixed

- SideloadedSubtitle
  - Fixed an issue where partial playlist responses could cause playback to fail.

## [11.0.5] - 2026-08-28

### Fixed

- Conviva
  - Fixed an issue where a THEOads ad break that failed before any ad was available, for example on an empty VAST response, was not reported as an ad attempt.

## [11.0.4] - 2026-05-29

### Changed

- Conviva
  - Bumped the Conviva SDK dependency to 4.3.1.

## [11.0.3] - 2026-05-19

### Fixed

- SideloadedSubtitle
  - Fixed an issue where internal network requests would cause a user agent mismatch.

## [11.0.1] - 2026-04-21

### Fixed

- SideloadedSubtitle
  - Fixed an issue where switching between sideloaded subtitle tracks would get stuck after the first switch due to cached subtitle responses.

## [11.0.0] - 2026-04-16

### Added

- The connectors will now be additionally published to a [THEOplayer hosted Cocoapods spec repo](https://github.com/THEOplayer/cocoapods-specs). We will continue publishing to the main trunk until EOL. For more info, please check [the SDK changelog](https://optiview.dolby.com/docs/theoplayer/changelog/#-1100-20260416).

### Removed

- Dropped support for iOS/tvOS 13 & 14.

## [10.14.0] - 2026-04-09

### Added

- Uplynk
  - Added `orderedPreplayParameters` to `UplynkSSAIConfiguration`, which can be used to maintain the order of preplay parameters when making a request.

### Fixed

- Uplynk
  - Improved URL encoding for characters such as `%`, `&`, `=`, `+` and `,` to preserve pre-encoded values and prevent server-side double decoding issues.

### Changed

- Uplynk
  - When ping feature is not configured, the player will now send an empty string instead of `"&ad.pingc=0"` to prevent unsigned parameters that could break signature validation.
  - Deprecated the old `preplayParameters` in favor of the new `orderedPreplayParameters`

## [10.8.0.1] - 2026-01-20

### Fixed

- SideloadedSubtitle
  - Fixed an issue where a bad http response code for subtitle sources would cause playback issues.

## [10.8.0] - 2026-01-15

### Added

- SideloadedSubtitle
  - Added support for simultaneous multi-source caching with sideloaded subtitles. Previously there was a limitation of caching only a single task at a time.
  - Added support to make a sideloaded subtitle selected for caching by default. Use the `isDefault` property in `SSTextTrackDescription` or `TextTrackDescription`. Only one default track can be added.

### Fixed

- Conviva
  - Fixed an issue where the initial metadata passed to the convivaConnector was not persistent across Conviva sessions.
  - Fixed an issue where the session's assetName was not configurable by setContentInfo, which has higher precedence than source.metadata.title.
  - Fixed an issue with the encodingType, where sometimes the encodingType of the previous session was reported

## [10.7.0] - 2025-12-18

### Changed

- Conviva
  - Bumped the Conviva SDK dependency to 4.2.4.

### Fixed

- SideloadedSubtitle
  - Fixed an issue where the stream would not play if an invalid subtitle source is passed and activated.

## [10.4.0] - 2025-11-05

### Fixed

- Conviva
  - Fixed an issue where the session was automatically started with a stopAndStartNewSession request, even when the player was in a paused state.

### Changed

- Conviva
  - Report droppedFrames and renderedFramerates from player metrics, making the AVPlayer accesslog usage obsolete.
- Nielsen
  - Bumped minimum Nielsen SDK Dependency to 10.0.0

### Added

- Conviva
  - Report average bitrate from activeQualityChange event.
  - Report streamActivityMonitorId from theoads AdDescription and GoogleDAIConfiguration.

## [10.2.0] - 2025-10-09

### Added

- Conviva
  - Pass podTechnology as custom field in reportAdBreakStarted.
  - Report DRM events.
  - Report intentToFallback event to Conviva as custom event.
  - Report encoding_type (HLS or HESP) to conviva
  - Report cdn for THEOlive sources to conviva

### Fixed

- SideloadedSubtitle
  - Fixed an issue where enabling a `TextTrack` on the `ADD_TRACK` event would cause an error.

## [10.0.0] - 2025-09-12

### Removed

- Conviva
  - Removed the `setErrorCallback`. The same behaviour can be achieved in THEOplayer 10 by calling `addEventListener` on THEOplayer with a type of `PlayerEventTypes.ERROR`

## [9.6.1] - 2025-06-23

### Fixed

- Conviva
  - Fixed an issue where the ad duration of a THEOad was not reported.

## [9.3.2] - 2025-05-13

### Fixed

- Conviva
  - Fixed a crash on tvOS, caused by a change to the player reference count.

## [9.1.1] - 2025-04-15

### Fixed

- Conviva
  - Fixed a memory leak on iOS, caused by a dangling bitrate change observer on the AppEventForwarder.

## [9.0.0] - 2025-04-03

### Added

- Conviva
  - Added average bitrate reporting

### Fixed

- Conviva
  - Improved the VPF detection for iOS and tvOS.

### Removed

- Conviva

  - Removed Objective-C API support.

- Yospace
  - Removed Objective-C API support.

## [8.13.0] - 2025-03-13

### Fixed

- Conviva
  - Fixed an issue where the bitrate change events were reported to the incorrect Conviva endpoint.

## [8.12.0] - 2025-02-26

### Changed

- Nielsen
  - Allow bumping minor and patch versions of the Nielsen SDK dependency.

## [8.11.1] - 2025-02-21

### Added

- Uplynk
  - Added Uplynk integration with THEOplayer to allow integrating Uplynk CMS into THEOplayer.

## [8.8.0] - 2025-01-02

### Added

- Comscore
  - Added `usagePropertiesAutoUpdateMode` and `usagePropertiesAutoUpdateInterval` to `ComScoreConfiguration`.
  - Exposed `notifyUxActive`, `notifyUxInactive`, `notifyEnterForeground` and `notifyExitForeground` methods.

## [8.7.0] - 2024-12-18

### Added

- Conviva
  - Added compatibility for reporting playback bitrate metrics with THEOlive sources.

### Fixed

- Conviva
  - Fixed an issue where the playback bitrate metrics were not reported.

## [8.0.1.1] - 2024-09-18

### Fixed

- Conviva
  - Fixed an issue where the vpfDetector was not firing a VPF due to a missing player reference.

## [7.10.0] - 2024-08-13

### Fixed

- Conviva
  - Fixed an issue where multiple fatal errors were reported to the Conviva backend, resulting in multiple sessions being created.
  - Fixed an issue where VPF was not detected for VOD when the player has enough buffered data to get passed the detection interval.

## [7.9.0] - 2024-08-01

### Fixed

- Comscore
  - Fixed an issue where converting `Double.infinity` values would crash on some analytics events.

## [7.8.0] - 2024-07-18

### Added

- Yospace
  - Added Yospace integration with THEOplayer to allow playback of server-side ad inserted streams.

## [7.5.0] - 2024-06-06

### Fixed

- SideloadedSubtitle
  - Fixed an issue that prevented `automaticTimestampSyncEnabled` to sync cues properly.

## [7.4.0] - 2024-05-23

### Fixed

- SideloadedSubtitle
  - Prevent using HTTP redirects on media requests.

## [7.3.0] - 2024-05-08

### Added

- SideloadedSubtitle
  - Added `automaticTimestampSyncEnabled` API on `SSTextTrackDescription`.

### Fixed

- Conviva
  - Fixed an issue where reported contentInfo was not cleaned up correctly when starting a new viewing session.
  - Fixed an issue where c3.ad.technology was reported as an integer value instead of a string.

## [7.2.0] - 2024-04-24

### Fixed

- SideloadedSubtitle
  - Fixed an issue where playlists that contain urls with percentEncoding got an extra percentEncoding pass resulting in erronneous urls.
  - Fixed an issue where variant playlists with additional tags between EXTINF and the segment url, where not properly processed.

## [7.0.0] - 2024-04-03

### Changed

- Conviva
  - Aligned the API to THEOplayer's Android and Web Conviva connectors.
  - Shield Conviva analytics endpoints. All data reporting now happens via the API.
  - Removed the 'report' methods for AssetName and ViewerID. These are replaced by using the setcontentInfo method (for viewerId) and by passing metadata to the sources (for AssetName).

### Added

- Conviva
  - VPF (Video Playback Failure) detection

## [6.8.1] - 2024-01-18

### Fixed

- Conviva
  - Updated deprecated name for access log notification to fix broken bitrate reporting.
- Comscore
  - Prevent Comscore connector crash when reporting ad info for a DAI stream

### Changed

- Conviva
  - Dropped the protocol dependency for the external event dispatcher.

## [6.1.1] - 2023-10-06

### Fixed

- SideloadedSubtitle
  - Add iOS 17 compatibility

## [6.0.1] - 2023-09-27

### Fixed

- SideloadedSubtitle
  - adjust content string encoder in transformer

## [6.0.0] - 2023-09-26

### Fixed

- SideloadedSubtitle
  - urlDecode the contentUrl string before downloading the track
  - resolve relative uri params in quality playlists

## [5.11.0] - 2023-09-14

### Fixed

- SideloadedSubtitle
  - Take into account playlist redirects

## [5.9.1] - 2023-08-24

### Added

- SideloadedSubtitle
  - Sideloaded subtitle connector now supports: SRT text tracks, specifying a time offset and caching for offline playback.

## [5.7.0] - 2023-07-28

### Added

- Conviva
  - Added additional Ad metadata properties

## [5.5.1] - 2023-06-29

### Fixed

- Conviva
  - Reset stored bitrate value on source changes

### Added

- Conviva
  - Send c3.csid and contentAssetName as adMetadata on AdBegin event

## [5.4.2] - 2023-06-21

### Fixed

- Conviva
  - Reporting bitrates after start and stop new session.

## [5.2.0] - 2023-05-31

### Added

- SideloadedSubtitle
  - Added new connector to sideload subtitles on tvOS and iOS

## [5.1.0] - 2023-05-15

### Fixed

- Conviva
  - Do not use ads API when there is no ad integration on the THEOplayer
  - Fix example with custom built framework

## [5.0.5] - 2023-04-27

### Added

- Conviva
  - Reporting bitrates for ads (0af67a3c)

### Fixed

- Comscore
  - Prevent crash that sometimes happened during playback (75e9eacb)
- Conviva
  - Fixed a bug that would cause the connector to not report bitrates when using manifest interception on the THEOplayer via the developer settings. (6ee5e519)

### Changed

- Conviva
  - Report bitrates from iOS in kbps to conviva (a231831a)
  - Do not report empty sessions (4257d803)

## [5.0.4] - 2023-04-21

### Changed

- Conviva
  - Report false as default for `CIS_SSDK_METADATA_IS_LIVE` (6bb45c17)

## [5.0.3] - 2023-04-17

### Added

- Conviva
  - Report ad resourceURI’s (a6b158d9)

## [5.0.2] - 2023-04-14

### Added

- Conviva
  - Report rendered framerate (c5e272d1)
  - Report ended when deinitialised (f49d2bb0)
  - Report network errors (02930576)

## [5.0.1] - 2023-04-13

### Changed

- Conviva
  - Do not report duration if no source is set (64db6846)

## [5.0.0] - 2023-04-07

### Fixed

- Comscore
  - Call notifyPlay when playback resumes after seek (9420ec5f)
  - Don't pause the player on background move (df92e0ff)

### Changed

- Comscore
  - Changed THEOplayer cocoapod dependency from `THEOplayerSDK-basic` to `THEOplayerSDK-core`
  - Changed minimum version requirement of ComScore from `6.7.1` to `6.10.0`
- Nielsen
  - Changed THEOplayer cocoapod dependency from `THEOplayerSDK-basic` to `THEOplayerSDK-core`
- Conviva
  - Changed THEOplayer cocoapod dependency from `THEOplayerSDK-basic` to `THEOplayerSDK-core`

## [4.6.0] - 2023-04-05

### Added

- Conviva
  - Report player framework info for ads (ececcab0)
  - Read duration of ads from THEOplayer instance (54a51109)

### Changed

- Conviva
  - Report a default value of `"NA"` for `CIS_SSDK_METADATA_ASSET_NAME` (6c4ba003)
- Nielsen
  - Only report ended if played to Nielsen (639c08c1)
  - Remove length metadata reporting (c53642b9)

### Removed

- Conviva
  - Removed backgrounding logs from stdout (ccb64d05)

## [4.5.1] - 2023-03-30

### Fixed

- Comscore
  - Fixed a crash that happened when removing the connector (36c30950)

### Removed

- Nielsen
  - removed the following DCR reports (cc14c08c):
    - playheadPosition
    - play
    - loadMetadata

## [4.5.0] - 2023-03-24

### Added

- Comscore
  - Added Comscore connector

## [4.4.0] - 2023-03-21

### Added

- Nielsen
  - Readme (62afa92c)

### Changed

- Nielsen
  - Use `NielsenAppSDK` and `NielsenTVOSAppSDK` dependencies for cocoapod instead of `NielsenAppSDK-XC` (ded687d0)

## [4.3.1] - 2023-03-17

### Added

- Nielsen
  - Report play, stop and end events (b737b336)
  - Report ID3 tags, metadata and duration changes (f4118e19)
  - Report Ad events (47ab93e6)
- Utilities
  - Shared package with utilities that can be reused for multiple connectors

## [4.3.0] - 2023-03-02

### Added

- Nielsen
  - Setup target for SPM (33b5ff6c)
- Conviva
  - Added tvOS platform to cocoapod (d4ea17dc)

### Changed

- Conviva
  - Round `CIS_SSDK_METADATA_DURATION` to closest integer (105ddf96)
  - Report metrics in milliseconds instead of seconds (105ddf96):
    - `CIS_SSDK_PLAYBACK_METRIC_PLAY_HEAD_TIME`
    - `CIS_SSDK_PLAYBACK_METRIC_SEEK_STARTED`
    - `CIS_SSDK_PLAYBACK_METRIC_SEEK_ENDED`
  - Only report non-linear ad types. (39edc330)
  - Report “NA” for `CIS_SSDK_METADATA_ASSET_NAME` when no title is provided. (90c86a4c)
  - Close session after fatal error (ce6bcd27)
  - Report `THEOplayer.version` instead of `.playerSuiteVersion` for Conviva's `CIS_SSDK_PLAYER_FRAMEWORK_VERSION` metric (9e1eb3c8)

### Removed

- Conviva
  - Removed unneeded playing report during ads (51670e42)

## [4.2.0] - 2023-02-21

### Added

- Conviva
  - Automatic reporting of `CIS_SSDK_METADATA_ASSET_NAME` from THEOplayer's `metadata.title` inside the current source's `SourceDescription` (f4c59570)

## [4.1.1] - 2022-10-19

### Added

- Conviva connector
- Conviva-VerizonMedia connector

[unreleased]: https://github.com/THEOplayer/iOS-Connector/compare/5.4.2...HEAD
[5.4.2]: https://github.com/THEOplayer/iOS-Connector/compare/5.2.0...5.4.2
[5.2.0]: https://github.com/THEOplayer/iOS-Connector/compare/5.1.0...5.2.0
[5.1.0]: https://github.com/THEOplayer/iOS-Connector/compare/5.0.5...5.1.0
[5.0.5]: https://github.com/THEOplayer/iOS-Connector/compare/5.0.4...5.0.5
[5.0.4]: https://github.com/THEOplayer/iOS-Connector/compare/5.0.3...5.0.4
[5.0.3]: https://github.com/THEOplayer/iOS-Connector/compare/5.0.2...5.0.3
[5.0.2]: https://github.com/THEOplayer/iOS-Connector/compare/5.0.1...5.0.2
[5.0.1]: https://github.com/THEOplayer/iOS-Connector/compare/5.0.0...5.0.1
[5.0.0]: https://github.com/THEOplayer/iOS-Connector/compare/4.6.0...5.0.0
[4.6.0]: https://github.com/THEOplayer/iOS-Connector/compare/4.5.1...4.6.0
[4.5.1]: https://github.com/THEOplayer/iOS-Connector/compare/4.5.0...4.5.1
[4.5.0]: https://github.com/THEOplayer/iOS-Connector/compare/4.4.0...4.5.0
[4.4.0]: https://github.com/THEOplayer/iOS-Connector/compare/4.3.1...4.4.0
[4.3.1]: https://github.com/THEOplayer/iOS-Connector/compare/4.3.0...4.3.1
[4.3.0]: https://github.com/THEOplayer/iOS-Connector/compare/4.2.0...4.3.0
[4.2.0]: https://github.com/THEOplayer/iOS-Connector/compare/4.1.1...4.2.0
[4.1.1]: https://github.com/THEOplayer/iOS-Connector/releases/tag/4.1.1
