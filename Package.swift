// swift-tools-version: 5.10
import PackageDescription

// libtorrent and OpenSSL, built for macOS 14 by scripts/build_deps.sh and linked into the app.
let deps = Context.packageDirectory + "/.deps"

let package = Package(
    name: "Grove",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Grove", targets: ["Grove"])
    ],
    targets: [
        .target(
            name: "GroveBridge",
            path: "Sources/GroveBridge",
            publicHeadersPath: "include",
            cxxSettings: [
                .unsafeFlags([
                    "-std=c++17",
                    "-fexceptions",
                    "-I\(deps)/include",
                    "-I/opt/homebrew/opt/boost/include",
                    "-DBOOST_ASIO_NO_DEPRECATED",
                    "-DBOOST_SYSTEM_USE_UTF8",
                    "-DTORRENT_ABI_VERSION=2",
                    "-DTORRENT_USE_RTC=0",
                    "-DTORRENT_USE_OPENSSL",
                    "-DTORRENT_USE_LIBCRYPTO",
                    "-DTORRENT_SSL_PEERS",
                    "-DOPENSSL_NO_SSL2",
                    "-DOPENSSL_NO_SSL3",
                    "-DOPENSSL_NO_TLS1",
                    "-DOPENSSL_NO_TLS1_1",
                    "-DOPENSSL_NO_DTLS1"
                ])
            ],
            linkerSettings: [
                .unsafeFlags(["-L\(deps)/lib"]),
                .linkedLibrary("torrent-rasterbar"),
                .linkedLibrary("ssl"),
                .linkedLibrary("crypto"),
                .linkedLibrary("c++"),
                .linkedFramework("CoreFoundation"),
                .linkedFramework("SystemConfiguration"),
                .linkedFramework("Security")
            ]
        ),
        .executableTarget(
            name: "Grove",
            dependencies: ["GroveBridge"],
            path: "Sources/Grove"
        ),
        .testTarget(
            name: "GroveTests",
            dependencies: ["Grove"],
            path: "Tests/GroveTests"
        )
    ],
    cxxLanguageStandard: .cxx17
)
