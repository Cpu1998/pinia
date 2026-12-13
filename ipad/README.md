# 琴间 iPad

SwiftUI 原生 iPad 钢琴练习应用，最低支持 iPadOS 18.0。

iPad 全屏练习界面从上到下显示五线谱、音符瀑布流和双八度触屏钢琴。点工具栏里的「真琴跟弹」并允许使用麦克风，即可用真实钢琴逐音练习。弹对后，谱面、瀑布流和琴键提示同步推进。内置示范音和五种右手姿势与 Android 版共用，可离线使用。

## 在 Mac 上构建

1. 用 Xcode 16 或更新版本打开 `PianoPad.xcodeproj`。
2. 在 Signing & Capabilities 选择个人的 Apple 开发者 Team。
3. 连接 iPad 并选择 iPadOS 18 设备。
4. 运行 `PianoPad` scheme。若要安装到自己的 iPad，也可在 Xcode 的 Product 菜单选择 Archive 后，使用设备专用的签名方式导出。

## 从 Windows 发起构建

推送相关变更到 GitHub 仓库的 `main` 分支会触发 Build PianoPad，也可以在 Actions 中手动运行。macOS 运行器使用 Xcode 编译最低支持 iPadOS 18 的真机版本。构建成功后，从运行页面的 Artifacts 下载 `PianoPad-unsigned`。

该产物中的 `PianoPad-unsigned.ipa` 需要有效签名和描述文件才能安装到 iPad。直接调试可按上面的 Xcode 步骤选择自己的 Team 和设备。

## 在 iPad 上编译和运行

在项目根目录运行 `python tools/package-ipad-playground.py`，将生成的 `ipad/build/PianoPad-Playgrounds.zip` 传到 iPad。在「文件」中解压，再用 Swift Playgrounds 打开 `PianoPad.swiftpm` 并点「运行」。

资源使用现有 Android 项目内的音频和手部图片文件，Xcode 项目通过相对路径引用：

- `../app/src/main/res/raw/piano_60.wav` 到 `piano_83.wav`
- `../app/src/main/res/drawable-nodpi/hand_finger_1.png` 到 `hand_finger_5.png`

## 功能

- 《小星星》《欢乐颂》和《玛丽有只小羊羔》
- 五线谱、当前音符、建议指法和琴键位置共用一份曲谱数据
- 示范播放可调速，瀑布流按曲谱节拍向对应琴键落下
- 在曲目菜单点「导入 MIDI 琴谱」，从「文件」选择 4 MB 以内的标准 MIDI（.mid 或 .midi，0 型或 1 型）。导入曲目保存在本机曲目列表。多轨文件使用音符起点最多的旋律轨，同一时刻取最高音，超出 C4–B5 的音按八度调整，供单音跟弹练习。谱面和示范使用文件的初始速度和拍号。
- 屏幕键盘可试听 C4 至 B5 两个八度
- 真实钢琴单音检测、麦克风音量条、明确的输入音量与音高状态提示
- 五组实体手型插图和谱面点击跳转
- 可选择跟弹或指法模式，可切换乐谱自动翻页

