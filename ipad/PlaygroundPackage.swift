// swift-tools-version: 5.9
import AppleProductTypes
import PackageDescription

let package = Package(
    name: "PianoPad",
    platforms: [.iOS("18.0")],
    products: [
        .iOSApplication(
            name: "琴间",
            targets: ["PianoPad"],
            bundleIdentifier: "com.zhangkeyou.PianoPad",
            displayVersion: "1.0",
            bundleVersion: "1",
            appIcon: nil,
            supportedDeviceFamilies: [.pad],
            supportedInterfaceOrientations: [.portrait, .portraitUpsideDown, .landscapeLeft, .landscapeRight],
            capabilities: [
                .microphone(purposeString: "使用 iPad 麦克风辨识钢琴单音并判断跟弹是否正确。")
            ]
        )
    ],
    targets: [
        .executableTarget(
            name: "PianoPad",
            path: "Sources",
            resources: [.copy("Resources/Studio")]
        )
    ]
)
