# THEOplayer Connector for OptiView Lens

THEOplayer-Connector-Lens reports a THEOplayer to the [OptiView Lens SDK](https://github.com/Dolby-OptiView/optiview-lens-sdk-swift). It implements the Lens SDK's `LensPlayerAdapter` on top of the THEOplayer public API, so that Lens can run the viewing sessions of the player and report its playback on its own: playback states, errors, mute and rate changes, presentation mode changes, and the player keys Lens derives from the playhead, the buffer, the tracks, the throughput and the dropped frames.

## Installation

This connector is distributed with Swift Package Manager and CocoaPods. It requires the THEOplayer iOS SDK 11.16.0 or later, the Lens SDK 1.0 or later, and Xcode 26.2 or later.

### Swift Package Manager

In Xcode, go to **File > Add Package Dependencies...** and add:

```
https://github.com/THEOplayer/iOS-Connector
```

Then select the `THEOplayerConnectorLens` product. To call the Lens SDK from your app, for example to configure it or to report events of your own, also add `https://github.com/Dolby-OptiView/optiview-lens-sdk-swift` and select its `LensSDK` product. The Lens SDK is a prebuilt dynamic framework: the connector links it, and your app embeds it once, which Xcode does for an app target, so every Lens-based SDK in the app shares that copy.

### CocoaPods

The Lens SDK pod, `OptiViewLensSDK`, is published in the [OptiView spec repository](https://github.com/Dolby-OptiView/cocoapods-specs). Add it as a source next to the OptiView Player one:

```ruby
source 'https://github.com/THEOplayer/cocoapods-specs.git'
source 'https://github.com/Dolby-OptiView/cocoapods-specs.git'
source 'https://cdn.cocoapods.org/'

target 'MyApp' do
  pod 'THEOplayer-Connector-Lens'
end
```

The pod brings `OptiViewLensSDK`, whose module is `LensSDK`.

## Usage

Create one connector per player, on the main queue, before setting a source, and keep it for the player's lifetime.
Lens keeps a session open after `ended` until the next source or the player's destroy, so a connector created and
destroyed for each playback misses the session's last report:

```swift
import THEOplayerConnectorLens

let lensConnector = try LensConnector(player: player)
```

Lens decides a session when a source is set, starts reporting it at the first play request, and ends it when the source is replaced or removed. Lens keeps the player alive while the connector is joined: destroy the connector before you release the player (see Destroying).

The connector also links the CMCD data THEOplayer sends itself to the Lens session: while the connector is joined, that data carries the current Lens session ID as `lsid`.

Lens reports to the OptiView ingest by default. The configuration takes the options of `Lens.join`, except the namespace and the player, for example to add destinations of your own:

```swift
import LensSDK

let lensConnector = try LensConnector(
    player: player,
    configuration: LensConfiguration(destinations: [LensDestination(url: "https://collector.example.com/lens", format: .json)])
)
```

To report only to your own destinations, call `Lens.configure(LensConfigureOptions(backend: .disabled))` before creating the connector.

The playback reports are sent in Lens's `lens` namespace, and the connector's heartbeats in the `theoplayer` namespace. A destination that filters on namespaces must list them to receive them.

### Content ID

Lens derives the content ID (`cid`) from the source URL. A Google DAI source is reported by its asset key, or by its content source ID and video ID, instead of by the stream URL it resolves to. To report your own content ID, return it from `contentId`:

```swift
let lensConnector = try LensConnector(
    player: player,
    configuration: LensConfiguration(contentId: { source in source.metadata?.title })
)
```

### Your own events

To report events of your own, join Lens in your own registered namespace with the player itself. Lens keys the session on the player, so your events and the player's playback share that session. Another SDK that reports this player to Lens joins with the player the same way, without needing the connector or its adapter.

```swift
import LensSDK

let lens = try Lens.join(LensJoinOptions(namespace: "my_namespace", player: player))
lens.emitCustom("chapterStart", payload: LensPayload(custom: ["chapter": 3]))
```

`lensConnector.handle` is the Lens handle the connector joined with. Use it to set consent or to flush.

### Destroying

Lens holds on to the player while a handle on it exists, so a THEOplayer, which is destroyed when it is released, stays alive until you destroy the connector and release it. When you are done with the player, end the session and stop reporting it first:

```swift
lensConnector.destroy()
lensConnector = nil
```

Do the same with any handle of your own on the player: `lens.dispose()`, then release it.

## Limitations

- THEOplayer exposes the quality being played, not the one being loaded. Lens therefore reports the top and lowest bitrates (`tb`/`lb`, or `tab`/`lab` for HLS), and the playhead bitrate (`pb`) outside HLS, but not the encoded bitrate (`br`) or bitrate changes (`bc`).
- A THEOplayer quality only exposes its bandwidth, and its size for video. A rendition is identified by its bandwidth, and Lens receives no codecs or frame rate.
- The visibility of the player's own view is not reported: Lens follows the app moving to the background and back.
- Only fatal errors are reported.
- Ads are not reported as such: Lens sees what the content player does during an ad break.

## Example

See the [example app](../Lens-Examples).
