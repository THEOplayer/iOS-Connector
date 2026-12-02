// swift-tools-version:5.5
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "THEOplayer-Connector",
    platforms: [ .iOS(.v15), .tvOS(.v15) ],
    products: [
        // Products define the executables and libraries a package produces, and make them visible to other packages.
        .library(name: "THEOplayerConnectorConviva", targets: ["THEOplayerConnectorConviva"]),
        
        .library(name: "THEOplayerConnectorNielsen", targets: ["THEOplayerConnectorNielsen"]),
        
        .library(name: "THEOplayerConnectorUtilities", targets: ["THEOplayerConnectorUtilities"]),

        .library(name: "THEOplayerConnectorSideloadedSubtitle", targets: ["THEOplayerConnectorSideloadedSubtitle"]),

        .library(name: "THEOplayerConnectorYospace", targets: ["THEOplayerConnectorYospace"]),

        .library(name: "THEOplayerConnectorUplynk", targets: ["THEOplayerConnectorUplynk"]),

        .library(name: "THEOplayerConnectorComscore", targets: ["THEOplayerConnectorComscore"]),

        .library(name: "THEOplayerConnectorLens", targets: ["THEOplayerConnectorLens"]),
    ],
    dependencies: [
        .package(name: "ConvivaSDK", url: "https://github.com/Conviva/conviva-ios-sdk-spm", "4.3.1"..<"4.4.0"),
        .package(name: "THEOplayerSDK", url: "https://github.com/THEOplayer/theoplayer-sdk-apple", "11.16.0"..<"12.0.0"),
        .package(name: "NielsenAppApi", url: "https://github.com/NielsenDigitalSDK/nielsenappsdk-ios-dynamic-spm-global", "10.0.0"..<"11.0.0"),
        .package(name: "Swifter", url: "https://github.com/httpswift/swifter.git", .exactItem("1.5.0")),
        .package(name: "SwiftSubtitles", url: "https://github.com/dagronf/SwiftSubtitles.git", .exactItem("0.9.1")),
        .package(name: "ComScore", url: "https://github.com/comScore/Comscore-Swift-Package-Manager", "6.10.0"..<"6.11.0"),
        .package(name: "GoogleInteractiveMediaAds", url: "https://github.com/googleads/swift-package-manager-google-interactive-media-ads-ios", "3.18.0"..<"4.0.0"),
        .package(url: "https://github.com/Dolby-OptiView/optiview-lens-sdk-swift", "0.7.0"..<"0.8.0"),
    ],
    targets: [
        .target(
            name: "THEOplayerConnectorConviva",
            dependencies: [
                "THEOplayerSDK",
                "ConvivaSDK",
                .target(name: "THEOplayerConnectorUtilities")
            ],
            path: "Code/Conviva/Source"
        ),
        .testTarget(
            name: "THEOplayerConnectorConvivaTests",
            dependencies: [
                "THEOplayerConnectorConviva",
                .product(name: "THEOplayerTHEOliveIntegration", package: "THEOplayerSDK"),
                .product(name: "THEOplayerTHEOadsIntegration", package: "THEOplayerSDK"),
                .product(name: "GoogleInteractiveMediaAds", package: "GoogleInteractiveMediaAds", condition: .when(platforms: [.iOS])),
            ],
            path: "Code/Conviva/Tests/THEOplayerConnectorConvivaTests"
        ),

        .target(
            name: "THEOplayerConnectorNielsen",
            dependencies: [
                "THEOplayerSDK",
                "NielsenAppApi",
                .target(name: "THEOplayerConnectorUtilities")
            ],
            path: "Code/Nielsen/Source"
        ),
        
        .target(
            name: "THEOplayerConnectorUtilities",
            dependencies: ["THEOplayerSDK"],
            path: "Code/Utilities/Source"
        ),

        .target(
            name: "THEOplayerConnectorSideloadedSubtitle",
            dependencies: [
                "THEOplayerSDK",
                "Swifter",
                "SwiftSubtitles",
            ],
            path: "Code/Sideloaded-TextTracks/Sources/THEOplayerConnectorSideloadedSubtitle" 
        ),
        .testTarget(
            name: "THEOplayerConnectorSideloadedSubtitleTests",
            dependencies: [
                "THEOplayerConnectorSideloadedSubtitle",
                "THEOplayerSDK",
                "Swifter",
            ],
            path: "Code/Sideloaded-TextTracks/Tests/THEOplayerConnectorSideloadedSubtitleTests"
        ),

        .target(
            name: "THEOplayerConnectorYospace",
            dependencies: [
                "THEOplayerSDK",
            ],
            path: "Code/Yospace/Source"
        ),
        
        .target(
            name: "THEOplayerConnectorUplynk",
            dependencies: [
                "THEOplayerSDK"
            ],
            path: "Code/Uplynk/Source"
        ),
        .testTarget(
            name: "THEOplayerConnectorUplynkTests",
            dependencies: [
                "THEOplayerConnectorUplynk"
            ],
            path: "Code/Uplynk/Tests"
        ),

        .target(
            name: "THEOplayerConnectorComscore",
            dependencies: [
                "THEOplayerSDK",
                "ComScore"
            ],
            path: "Code/Comscore/Source"
        ),

        .target(
            name: "THEOplayerConnectorLens",
            dependencies: [
                "THEOplayerSDK",
                .product(name: "LensSDK", package: "optiview-lens-sdk-swift"),
                .target(name: "THEOplayerConnectorUtilities")
            ],
            path: "Code/Lens/Source"
        ),
        .testTarget(
            name: "THEOplayerConnectorLensTests",
            dependencies: [
                "THEOplayerConnectorLens",
                "THEOplayerSDK",
                .product(name: "LensSDK", package: "optiview-lens-sdk-swift"),
            ],
            path: "Code/Lens/Tests"
        )
    ]
)
