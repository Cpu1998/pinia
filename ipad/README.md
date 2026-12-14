# 琴间 iPad

琴间支持 iPadOS 18.0 及以上。在自动指法工作台导入 MusicXML、XML 或 MXL 乐谱，可计算左右手指法、试听、分手练习，并通过 iPad 分享菜单导出带指法的乐谱。默认钢琴音色和指法模型随应用打包。

在「自由练琴」打开乐谱，选好起始位置并点「真琴跟弹」，然后允许麦克风访问。应用辨识单音，在弹对时推进谱面。遇到和弦时，依次弹出该步的各个音。

工作台源码来自 [Cpu1998/auto-fingering](https://github.com/Cpu1998/auto-fingering) 的 `f7d86a5`。许可和模型来源见 [LICENSE](auto-fingering/LICENSE) 和 [NOTICE](auto-fingering/NOTICE)。

## GitHub Actions 打包

推送 iPad 相关变更到 `main` 会自动触发 **Build PianoPad**，也可以在 GitHub Actions 手动运行。macOS 运行器先构建工作台，再用 Xcode 编译 iPadOS 真机版。运行成功后，在 Artifacts 下载 **PianoPad-unsigned**。其中的 `PianoPad-unsigned.ipa` 需要有效的 Apple 签名和描述文件才能装到 iPad。

## 在 Mac 上构建并运行

从项目根目录运行以下命令构建工作台资源。

```sh
npm --prefix ipad/auto-fingering ci
npm --prefix ipad/auto-fingering run build
```

用 Xcode 16 或更新版本打开 `ipad/PianoPad.xcodeproj`。在 Signing & Capabilities 中选择开发者 Team，然后选择连接的 iPad，运行 `PianoPad` scheme。

## 生成 Swift Playgrounds 源码包

构建工作台资源后，从项目根目录运行 `python tools/package-ipad-playground.py`。在 iPad 的「文件」中解压 `ipad/build/PianoPad-Playgrounds.zip`，然后用 Swift Playgrounds 打开 `PianoPad.swiftpm`。
