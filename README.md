# RetroShuangpin · 旧版 iOS 双拼

为旧版 iPhone 和 iPad 做的离线双拼键盘。微软、小鹤、自然码、搜狗各自提供独立的简体和繁体键盘，可以在系统设置里单独启用，再用地球键切换。词库随扩展安装，无需开启「完全访问」。

| 布局 | `ing` | 「明」 | 「双拼／雙拼」 |
| --- | --- | --- | --- |
| 微软 | `;` | `m;` | `udpn` |
| 小鹤 | `k` | `mk` | `ulpb` |
| 自然码 | `y` | `my` | `udpn` |
| 搜狗 | `;` | `m;` | `udpn` |

微软和搜狗的分号用作韵母键。小鹤和自然码保留各自的标准键位，分号用于输入标点。词库按词条匹配，候选条横向滚动，空格选首项。共用的键盘视图在 iOS 6 及以前选用拟物键帽，在 iOS 7 起选用扁平键帽。拟物视图需要旧系统适配器接入后才能在设备上显示。 [Rime 双拼方案](https://github.com/rime/rime-double-pinyin) · [搜狗双拼说明](https://shouji.sogou.com/bangzhu.php?cid=99&pid=5)

## 兼容状态

| 系统 | 接入方式 | 验证状态 |
| --- | --- | --- |
| iOS 8–10 | 八个系统键盘扩展，可打包为 rootful `.deb` | 已用现代 SDK 构建宿主和全部扩展，已校验词库与 Debian 包结构。旧版链接、安装与真机注册待验证 |
| iOS 4–7、iPad OS 3.2 | 需要单独的 UIKit 输入模式适配器 | 已核对 iOS 6.1 的接口，尚无可装包 |
| iPhone OS 3.0–3.1.3 | iKeyEx 3 数据包，八个独立模式 | `.deb` 已生成。已用移植到 Mac 的原始转换器校验八套词表，尚未真机安装 |
| iPhone OS 2.x | 早期 iKeyEx 使用另一套接口 | 待实现 |

iOS 8 才提供键盘扩展 API。iPhone OS 3 的适配沿用 iKeyEx 的输入模式注册。iOS 6.1 的 UIKit 已经有 `UIKeyboardInputModeController` 和 `UIKeyboardImpl` 的输入模式管理接口，仍需验证模式注册、系统显示名称和活跃键盘切换。 [Apple 自定义键盘扩展文档](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/CustomKeyboard.html) · [iOS 6.1 UIKit 头文件](https://github.com/MP0w/iOS-Headers/tree/master/iOS6.1/Frameworks/UIKit)

## 构建和验证

准备 Python 3、XcodeGen 和 Xcode。源码已包含 CC-CEDICT 的原始压缩快照，生成词库无需联网。

```sh
make prepare
make test
```

用 `RetroShuangpin.xcodeproj` 构建宿主 App，`RetroShuangpin` scheme 会嵌入全部键盘扩展。当前 Xcode 可通过覆盖到较新的部署版本完成构建检查。要制作 iOS 8–10 安装包，需要支持 iOS 8.0 部署及 `armv7`、`arm64` 的旧工具链，并使用适用于目标设备的签名。若旧 Xcode 无法打开生成的工程格式，可以沿用源码、生成的 plist 和词库，在旧 Xcode 中建立同样的宿主和扩展目标。 [Theos 的 32 位构建说明](https://theos.dev/docs/32-bit-deployment)

### 已越狱的 iOS 8–10

把已经构建并签名的旧版设备 App 打包为 Cydia 可读取的 `.deb`。

```sh
python3 tools/package_rootful.py /path/to/RetroShuangpin.app RetroShuangpin.deb
```

脚本校验八个扩展的注册项、词库、签名和部署版本，然后把 App 打包到 `/Applications/RetroShuangpin.app`。软件包限制安装在 iOS 8–10，并在安装或卸载后尝试刷新应用缓存。安装后到「设置 → 通用 → 键盘 → 键盘」添加需要的条目。欢迎反馈设备型号、系统版本和键盘能否出现、能否通过地球键切换。

### 已越狱的 iPhone OS 3.0–3.1.3

在已装有 iKeyEx 3 0.2b 或更高版本的设备上，可以测试 `make ikeyex` 生成的 `build/retroshuangpin-ikeyex_0.3.0_iphoneos-arm.deb`。生成只需要 Python 3 和 `make`，包里是键盘布局、`.cin` 词表和 iKeyEx 注册脚本。安装后到「设置 → iKeyEx → 键盘」启用需要的简体、繁体模式，然后用地球键切换。卸载只注销本项目的模式及相应缓存。

字母区有实体 `;` 键。微软和搜狗把它作为 `ing` 编码键，小鹤和自然码保留各自的标准韵母键。iKeyEx 使用旧系统的拟物键盘外观和候选栏。词表最长保留四个音节，适配 iKeyEx 每条编码最多九个字符的限制。 `.pat` 和 `.kns` 索引由设备自身的 iKeyEx 生成。 [networkpx 原始文档及仓颉安装示例](https://code.google.com/archive/p/networkpx/source) · [iKeyEx 发布记录](https://networkpx.blogspot.com/search/label/iKeyEx)

## License / 授权

Source code is GPL-3.0. The bundled CC-CEDICT snapshot, derived SQLite indexes and CIN tables are separately licensed under CC BY-SA 4.0. The derived data keep simplified and traditional headwords and transform their readings into Shuangpin keys. [CC-CEDICT](https://cc-cedict.org/editor/editor.php?handler=Download) · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)

CC-CEDICT is maintained by its contributors and published by MDBG, with work based on CEDICT by Paul Andrew Denisowski (1997–1998). Snapshot SHA-256: `83327a1bdaab1e5a797cf849144d8ffb9bd348ffcce327de564e9aa3cca9a27a`. [MDBG data download](https://www.mdbg.net/chinese/dictionary?page=cc-cedict)

## English summary

An offline Shuangpin keyboard project for legacy iOS. Microsoft, Flypy, Ziranma and Sogou each offer separate Simplified and Traditional keyboards. iOS 8–10 uses system keyboard extensions, with rootful Debian packaging for signed builds. `make ikeyex` builds a data package for iKeyEx 3 on iPhone OS 3.0–3.1.3. Devices running iPhone OS 2.x, iPad OS 3.2 or iOS 4–7 still need adapters. Neither packaging route has been verified on a device. Run `make prepare` and `make test` to validate the project and packages.
