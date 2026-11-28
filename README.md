# LockMac

用 Apple Watch 的控制中心，或点开已经配对的 iPhone 上的 LockMac，在你站在 Mac mini 旁边时锁屏。

![手表、Mac mini、锁屏怎么连在一起](docs/flow.png)

它只做锁屏，和苹果菜单里的「锁屏」是同一件事（旧系统里这句叫「锁定屏幕」）。不能解开，也不要你的开机密码。

源码在公开仓库 [ZhangJP-wh/LockMac](https://github.com/ZhangJP-wh/LockMac)。屏幕上的名字是 LockMac。工程文件夹、`LockMini.xcodeproj` 和 Xcode 里的目标名仍然叫 LockMini，用来和原来的工程兼容。

## 给谁用

- Mac mini。这套工具认 Mac mini，不在 MacBook 上锁屏。写的时候按这台机器来：名字「Ping的Mac mini」，型号 Mac14,3，系统 macOS 27.2.1。换成别的名字也没关系，只要它是 Mac mini。
- Apple Watch，系统 watchOS 26 或更新（这只手表是 watchOS 26.6.1，名字「i的Apple Watch」）。
- 和这只手表配对的 iPhone。手表上的 App 是跟着 iPhone 一起装上去的。iPhone 自己也可以锁屏，见下面「点开 iPhone 图标」。

## 它不会做的事

- 不绕过锁屏，不保存密码，也不会替你输入密码。
- 不改密码、自动锁定时间、文件保险箱（FileVault）、iCloud，或其他安全设置。
- 不改 VPN。家里这台 Mac mini 开着 Shadowrocket 或 Tailscale 也可以继续开着。
- Mac 睡眠、关机，或根本找不到时，什么都不做，也不去唤醒它。

## 先看这四步

1. 在 Mac mini 上打开「LockMac」，允许蓝牙和辅助功能，生成一个 6 位配对码。
2. 人站在 Mac 旁边，用 iPhone 或手表输入这个配对码。
3. 打开一次手表上的「LockMac」，看到「已配对」。
4. 按手表侧边按钮，滑到最下面，点「编辑」，添加「锁定 Mac」。

之后人在旁边时，点手表上的这个按钮，或者再点开已经配对的 iPhone App，Mac mini 就会锁屏。离得远就不会锁。

## 点开 iPhone 图标

还没配对时，打开 iPhone 上的「LockMac」只显示原来的配对界面，不会锁屏。

已经配对之后，一点图标就会用蓝牙去锁那一台已配对的 Mac mini。远近规则和手表一样：人在旁边才锁，太远不锁。Mac 上仍然只认 Mac mini，锁屏方式也还是苹果菜单里的那条「锁屏」。一部手机只保存一台 Mac 的配对。

屏幕上会用简体中文写出这次的结果，例如：

- 已锁定 Mac mini
- Mac mini 本来就是锁屏
- 离得太远，没有锁定
- 找不到（菜单栏工具没开、Mac 在睡眠或关机）
- 这台电脑不是 Mac mini，没有锁定
- 蓝牙没开，或还没允许蓝牙

下面有一个大的「锁定屏幕」按钮，可以再试一次。状态一直留在屏幕上。不想再用这部手机锁这台 Mac，点「忘掉这台 Mac」。

这条路不走 Apple ID、iCloud 或网络，也不要开机密码。不会改文件保险箱、自动锁定时间或 VPN。

## 怎么装

这些步骤要在 **Mac mini 自己** 上做。这台写代码的电脑是 Linux，没有 Xcode，所以这里没有替你签名，也没有装到手表上。

1. 在 Mac mini 上打开 App Store，安装 **Xcode**。装完打开一次，等它把额外组件下完。需要带 watchOS 26 的 Xcode（Xcode 26 或更新）。
2. 把这个文件夹拷到 Mac mini，双击 `LockMini.xcodeproj`。
3. 菜单栏点 Xcode → 设置（Settings）→ 账户（Accounts）→ 加号，登录你的 Apple ID。没有付费开发者账号也可以，用免费的 Apple ID 就能装到自己的设备上。
4. 左边点蓝色的工程图标。上面有四个目标，都要把「签名与功能」（Signing & Capabilities）里的团队（Team）选成你的 Apple ID：
   - `LockMiniMac`（装在 Mac mini 上）
   - `LockMini`（装在 iPhone 上，会带上手表）
   - `LockMiniWatch`
   - `LockMiniWatchWidget`
5. 如果提示标识符被人占用了，把 Bundle Identifier 末尾加上你自己的几个字母。四个都要改，并且手表那两个要保持这样的关系：iPhone 是 `….lockmini`，手表是 `….lockmini.watchkitapp`，控制按钮是 `….lockmini.watchkitapp.widgets`。`LockMiniWatch` 的 Info.plist 里，`WKCompanionAppBundleIdentifier` 要和 iPhone 的 Bundle Identifier 一样。
6. 窗口顶部方案选 **LockMiniMac**，设备选这台 Mac mini，按运行（三角形）。
7. 弹出蓝牙时选允许。再到「系统设置 → 隐私与安全性 → 辅助功能」，把「LockMac」打开。没有这一步，按钮点了也不会锁屏。装好之后，主屏幕和辅助功能里看到的名字是 LockMac。Xcode 的目标仍是 `LockMiniMac`、`LockMini`、`LockMiniWatch`、`LockMiniWatchWidget`。
8. 用数据线把 iPhone 接到 Mac mini。方案改成 **LockMini**，设备选你的 iPhone，按运行。手表戴在手上并解锁。第一次会问要不要装到手表上，选安装。
9. 如果签名报错里有 App Groups：点 `LockMiniWatch`，再点「+ Capability」，选 App Groups，加上 `group.wh.zhangjp.lockmini`。`LockMiniWatchWidget` 也做一遍，组名要一模一样。

免费 Apple ID 装上的 App，大约 7 天后会打不开。到时候用 Xcode 再运行一次就好。这是苹果的规定。

想以后不打开 Xcode 也能用 Mac 上的工具：Xcode 菜单「产品（Product）→ 在访达中显示构建文件夹」，把里面的 `LockMac.app` 拖到「应用程序」。菜单栏会出现锁屏图标。窗口里可以勾上「登录后自动打开」。

## 第一次配对

1. 点菜单栏的锁屏图标，或打开 App，点「生成配对码」。码只在屏幕上，10 分钟内有效，用过就作废。
2. 人站在 Mac 旁边。iPhone 上打开「LockMac」，输入这 6 个数。手表上也能直接输入。
3. 如果是在 iPhone 上配对的，再打开一次手表 App，等到显示「已配对」。
4. 回到手表控制中心，按上面的第 4 步把按钮加上。它在你自己的 App 那一组，不在「来自 iPhone」里。

配对码只用来确认是你的手机或手表。它不是开机密码。令牌丢了，别人最多只能在蓝牙范围内帮你锁屏，不能解锁。不想再用了，在 Mac 上点「解除配对」，或在 iPhone 上点「忘掉这台 Mac」。

在 iPhone 上配对成功之后，下一次再点开这个 App，人在旁边就会锁屏，并把结果写在屏幕上。这一次刚配对完，可以点「锁定屏幕」马上试。

可以先在 Mac 窗口里点「在这台 Mac 上试一次锁定」。屏幕锁上了，说明辅助功能已经配对好。

## 距离

手表和 iPhone 都用蓝牙信号估计你离 Mac 近不近，规则一样。这不是苹果「用 Apple Watch 自动解锁」的私有接口，范围不一定一样。

在 Mac 的窗口里可以选：

| 选项 | 大概意思 |
| --- | --- |
| 很近 | 大约一臂之内 |
| 旁边 | 大约同一张桌子、一两米。这是默认 |
| 稍远 | 大约同一个小房间 |

墙、金属和别的蓝牙设备都会影响。手机或手表觉得太远，或者根本量不到距离，就不会发出锁屏指令。

Mac 这一侧还会再看一次报上来的信号。这挡不住有人故意谎报一个很强的信号；那样最多也只是把屏幕锁上。

## 网络和 VPN

锁屏指令走 **蓝牙**，不走 Wi-Fi，也不走 Shadowrocket、Tailscale 或其他 VPN。所以平时开着 VPN，一般也不影响。不要为了这个工具去改 VPN。

蓝牙关掉、Mac 睡眠或关机时，手表或 iPhone 会说找不到，然后停下来。工具不会改电源设置，也不会把 Mac 唤醒。

## 图标

控制中心按钮、菜单栏和窗口里的图标，用的是苹果 SF Symbols 里的 **`lock.display`**：一台显示器，前面一把锁。

这个符号从 macOS 14 / watchOS 10 起就在系统里。系统设置侧边栏的「锁屏」（macOS 26 及更早叫「锁定屏幕」）用的就是这类显示器加锁的图案。程序只按名字调用系统符号，没有从系统里复制苹果的图片文件。

App 图标是按同一个意思另外画的，方便你在主屏幕上认出它。如果以后系统换了符号，改 `App/Shared/LockSymbol.swift` 里的名字即可。

![App 图标：显示器前面一把锁](docs/icon-ios.png)

装好之后可以看一眼：系统设置 → 锁屏。左边的图标应该也是显示器加一把锁。

## 常见问题

**点了没反应。**  
先看手表或 iPhone 上的字。常见的是：还没配对、离得太远、Mac 上的工具没开、Mac 在睡眠或关机，或辅助功能没允许。

**一点 iPhone 图标会怎样？**  
还没配对：只出现配对界面，不锁屏。已经配对：立刻试着锁定旁边那一台 Mac mini，并把结果写出来。可以再点「锁定屏幕」，也可以点「忘掉这台 Mac」。离得远不会锁。

**控制中心里找不到「锁定 Mac」。**  
确认手表是 watchOS 26 或更新。先打开一次手表上的 App。编辑控制中心时，在你的 App 那一组里找，不要去「来自 iPhone」。那个分组会在 iPhone 上执行，距离就不是手表到 Mac 的距离了。这个按钮只做在手表里。

**屏幕没锁上，但手表说已经锁定。**  
回到 Mac，看辅助功能里有没有「LockMac」。也可以点「在这台 Mac 上试一次锁定」。

**提示这不是 Mac mini。**  
本工具看到 MacBook、iMac、Mac Studio、Mac Pro 会直接停掉，不会在那些电脑上等待手表。认不出来的新型号也不会擅自锁屏。Mac14,3 以及系统自己报名为 Mac mini 的机器可以。

**开着 VPN 还能用吗？**  
可以。这条指令不走网络。蓝牙本身要开着。

## 给想看代码的人

| 部分 | 在哪 | 做什么 |
| --- | --- | --- |
| Mac 菜单栏工具 | `App/Mac` | 蓝牙等待、检查是不是 Mac mini、调用系统锁屏 |
| iPhone | `App/Phone` | 还没配对时只显示配对；已经配对时，打开 App 就锁屏，并把结果写在屏幕上 |
| 手表 App | `App/Watch` | 配对，以及一个大的锁屏按钮 |
| 控制中心按钮 | `App/WatchWidget` | watchOS 26 的 `ControlWidget` |
| 远近和机型判断 | `Core/Sources/LockMiniCore` | 不依赖界面，可以单独测 |

锁屏用的是苹果写在支持文档里的快捷键：按住 Control 和 Command，再按 Q。程序用公开的 `CGEvent` 发出这个组合键，所以需要辅助功能权限。没有用私有的解锁接口。

手表和控制按钮之间用 App Group `group.wh.zhangjp.lockmini` 共享配对令牌。令牌只能用来锁屏。

在有 Swift 的电脑上，可以只跑核心规则：

```bash
cd Core && swift test
```

没有 Xcode 时，仓库里有一份对照检查：

```bash
python3 scripts/check_core_rules.py
```

习惯用命令行编译的人，在 Mac 上可以：

```bash
xcodebuild -project LockMini.xcodeproj -scheme LockMiniMac -destination 'platform=macOS' build
xcodebuild -project LockMini.xcodeproj -scheme LockMini -destination 'generic/platform=iOS' build
```

图标和示意图可以用 `python3 scripts/render_assets.py` 重新画。工程文件可以用 `python3 scripts/generate_xcodeproj.py` 重新生成。

## 许可

MIT。见 `LICENSE`。
