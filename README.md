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
| iOS 4–7 | 需要旧版 UIKit 输入模式适配器 | iOS 6.1.3 优先，尚无可装包 |
| iPhone OS 2–3 | 需要更早的键盘接口和 ARMv6 构建链 | 待实现 |

iOS 8 才提供键盘扩展 API。iOS 7 及以前的目标是让每个键盘都可独立加入系统列表。普通应用提供的 `inputView` 只能替换该应用文本框的键盘，无法完成这里所需的系统注册。 [Apple 自定义键盘扩展文档](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/CustomKeyboard.html) · [iKeyEx 的旧系统开发记录](https://networkpx.blogspot.com/search/label/iKeyEx)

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

## License / 授权

Source code is GPL-3.0. The bundled CC-CEDICT snapshot and derived SQLite indexes are separately licensed under CC BY-SA 4.0. The indexes keep simplified and traditional headwords and transform their readings into Shuangpin keys. [CC-CEDICT](https://cc-cedict.org/editor/editor.php?handler=Download) · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)

CC-CEDICT is maintained by its contributors and published by MDBG, with work based on CEDICT by Paul Andrew Denisowski (1997–1998). Snapshot SHA-256: `83327a1bdaab1e5a797cf849144d8ffb9bd348ffcce327de564e9aa3cca9a27a`. [MDBG data download](https://www.mdbg.net/chinese/dictionary?page=cc-cedict)

## English summary

An offline Shuangpin keyboard project for legacy iOS. Microsoft, Flypy, Ziranma and Sogou each offer separate Simplified and Traditional keyboards. iOS 8–10 uses system keyboard extensions, with a rootful Debian packaging tool for signed legacy builds. Earlier OS adapters and on-device verification are pending. Run `make prepare` and `make test` to generate the project and validate the dictionaries and package format.
