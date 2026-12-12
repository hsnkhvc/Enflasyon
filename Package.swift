// swift-tools-version: 5.9
// Bu paket yalnızca uygulamanın platformdan bağımsız çekirdeğini (fiş okuma, eşleştirme,
// enflasyon hesabı) Linux/macOS üzerinde test etmek içindir. Uygulamanın kendisi
// KisiselEnflasyon.swiftpm klasöründedir ve Swift Playgrounds veya Xcode ile açılır.
import PackageDescription

let package = Package(
    name: "EnflasyonCore",
    platforms: [.macOS(.v13), .iOS(.v17)],
    products: [
        .library(name: "EnflasyonCore", targets: ["EnflasyonCore"]),
    ],
    targets: [
        .target(
            name: "EnflasyonCore",
            path: "KisiselEnflasyon.swiftpm/Sources/Core"
        ),
        .testTarget(
            name: "EnflasyonCoreTests",
            dependencies: ["EnflasyonCore"],
            path: "Tests/EnflasyonCoreTests"
        ),
    ]
)
