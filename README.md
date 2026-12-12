# 琴间 · 原生 Android 钢琴入门

一款无需联网的 Android 钢琴学习原型，使用 Java 原生界面。

## 当前功能

- 屏幕钢琴涵盖 C4 至 B5，可同时用多指按键，按键播放随应用安装的 24 枚钢琴示范音。
- 提供《小星星》《欢乐颂》和《玛丽有只小羊羔》的单手练习乐谱。
- 五线谱高亮当前音符，谱上的五线、谱号、音符、中央 C 下加线、键名和右手 1–5 指共用同一份乐谱数据。
- 跟弹模式在用户按对后进入下一音，提示错音。点击谱面音符可以查看对应琴键及指法。
- 使用手机麦克风检测真实钢琴演奏的单音。录音仅在启动检测后进行，离开应用或切歌时自动停止。
- 可开关双小节自动翻谱，可单曲重练并切换曲目。
- 提供五个具有明确关节与指尖的右手示意姿势，并突出当前建议使用的手指。

## 构建安装包

需要 Windows PowerShell、JDK 17 或以上版本以及安装了 Android 平台 API 36 和 Build Tools 36.0.0 的 Android SDK。

在项目目录运行：

```powershell
powershell -ExecutionPolicy Bypass -File tools/build-apk.ps1
```

生成并使用随机器 Android 开发调试密钥签名：

```text
app/build/outputs/apk/debug/piano-room-debug.apk
```

使用已连接的 Android 手机安装：

```powershell
adb install -r app/build/outputs/apk/debug/piano-room-debug.apk
```

也可通过 Gradle Android 项目使用 Android Studio 打开项目并运行 `:app:assembleDebug`。项目构建配置位于 `app/build.gradle`。

重新生成预置钢琴示范音或五个 3D 风格手势素材：

```powershell
python tools/make_piano_samples.py
python tools/make_hand.py
```

## 项目结构

- `app/src/main/java/com/qinjian/piano` 保存原生界面、乐谱模型、琴键、手部姿势和音高识别。
- `app/src/main/res/raw` 保存按 MIDI 音高编号的钢琴示范音。
- `app/src/main/res/drawable-nodpi` 保存合成的右手关节姿势图。
- `tools/build-apk.ps1` 使用本机 Android SDK 构建、对齐并签名 APK。
- `tools/make_piano_samples.py` 和 `tools/make_hand.py` 可离线重新生成应用自带素材。

音高检测使用基频自相关，逐个判断单音。启动真琴检测时会显示麦克风输入音量。若音量条没有变化，说明手机尚未收到明显声音。若音量条有变化但无法识别音高，请靠近钢琴并单独慢弹一个键。真琴检测需要麦克风录音权限。

## iPad 版

已新增适配 iPadOS 18 的原生 SwiftUI 项目，使用横屏曲目侧栏与双栏练习界面。打开 [iPad 项目说明](ipad/README.md) 查看 Xcode 构建步骤。iOS 应用需要在 Mac 上使用 Xcode 签名构建。
