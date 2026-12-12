// swift-tools-version: 5.9

// Swift Playgrounds (iPad) ve Xcode ile açılabilen uygulama paketi.
// Swift Playgrounds bu dosyayı uygulama ayarlarını değiştirdiğinde yeniden yazabilir.

import PackageDescription
import AppleProductTypes

let package = Package(
    name: "KisiselEnflasyon",
    platforms: [
        .iOS("17.0")
    ],
    products: [
        .iOSApplication(
            name: "KisiselEnflasyon",
            targets: ["AppModule"],
            bundleIdentifier: "com.hsnkhvc.kisiselenflasyon",
            teamIdentifier: "",
            displayVersion: "1.0",
            bundleVersion: "1",
            appIcon: .placeholder(icon: .calculator),
            accentColor: .presetColor(.indigo),
            supportedDeviceFamilies: [
                .pad,
                .phone
            ],
            supportedInterfaceOrientations: [
                .portrait,
                .landscapeRight,
                .landscapeLeft,
                .portraitUpsideDown(.when(deviceFamilies: [.pad]))
            ],
            capabilities: [
                .camera(purposeString: "Market fişlerini taramak için kamerayı kullanıyoruz. Fotoğraflar yalnızca telefonunda işlenir.")
            ],
            appCategory: .finance,
            additionalInfoPlistContentFilePath: "AdditionalInfo.plist"
        )
    ],
    targets: [
        .executableTarget(
            name: "AppModule",
            path: "Sources"
        )
    ]
)
