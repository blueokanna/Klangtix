# Klangtix

[English](README.md) · 简体中文 · [PolyForm Shield 1.0.0](LICENSE)

Klangtix 用于测量设备到指定公网节点之间的 HTTPS 下载速率、上传速率、请求延迟和抖动。项目提供 Windows、macOS、Linux、Android、iOS 和 HarmonyOS 六个原生宿主。测速任务在独立 Dart isolate 内运行，直接使用系统套接字。项目不提供 Web 版本。

![Windows 原生窗口中的 Cloudflare 实测结果](docs/images/desktop-dark.png)

[浅色主题与英文窄屏布局](docs/images/compact-light.png) · 两张截图来自同一次 Windows 实测，窄屏视口为 390 × 650 逻辑像素。截图中的速率仅反映当次测试的网络路径。

## 开始测速

1. 先核对首页显示的流量上限。**默认采用标准模式和四路并发，单次测试的上下行有效载荷合计最多为 256 MiB。** 按流量计费的网络建议选择「节流」。
2. 选择「自动选择」比较附近节点，或进入「选择节点」固定目标。对比不同接入网络时，应保持节点、测试模式和连接数一致。
3. 点击「开始测速」。表盘指示当前采样区间的速率，下载和上传卡片分别显示该阶段截至当前的平均值。完成后，表盘保留下载均速。没有有效数据的指标显示为短横线。
4. 在「本次会话」中查看并复制完整结果。点击「停止测速」会终止工作 isolate。应用进入暂停或分离状态时也会停止测速。中止或失败的任务不会进入历史记录。

| 模式 | 单方向时限 | 单方向有效载荷上限 | 上下行合计上限 |
| --- | ---: | ---: | ---: |
| 节流 | 4 秒 | 16 MiB | 32 MiB |
| 标准 | 7 秒 | 128 MiB | 256 MiB |
| 深度 | 12 秒 | 512 MiB | 1 GiB |

先下载，后上传。各方向独立计时，在时长或流量任一达到上限时结束。节点发现、握手和延迟采样另计用时。所有并发连接共享当前方向的额度。界面统计已收到的下载字节和服务端已确认的上传字节。DNS、TLS、HTTP 头、重传以及已发出但未确认的流量都会使运营商计费值与界面读数存在差异。

## 节点选择

| 入口 | 查询与选址方式 |
| --- | --- |
| 自动选择 | 向 Speedtest.net 请求最多 8 个附近候选，将返回结果中的前 4 个与 Cloudflare 并行预热，再按第二次成功请求的耗时择优。目录超时后仍可探测 Cloudflare。 |
| 全球 | 通过 Speedtest.net 的 HTTPS 目录按城市、国家或运营商检索，每次最多请求 100 条。搜索框留空时查询附近节点。 |
| 中国大陆 | 内置 33 条候选记录，可按省市、运营商、域名或节点 ID 检索。 |
| 亚太 | 内置 132 条候选记录，覆盖中国香港、日本、新加坡和中国台湾。两个本地目录均支持以空格分隔关键词，结果须匹配所有关键词。 |
| Cloudflare | 直连 `speed.cloudflare.com`，由 Anycast 路由决定实际接入位置。 |
| 自定义 | 输入有权测试的公网域名，可附加端口。服务端需支持下文列出的 HTTPS 接口。 |

打开「全球」页会发起目录请求。输入停止 500 毫秒后发出新查询，已过期的结果不会覆盖当前列表。两个内置目录均在本地检索。手动指定节点后，本次测试固定使用该节点，避免混合不同网络路径的数据。

目录记录代表候选地址。服务端负载、运营商路由、端口策略、证书有效期和协议变化均会影响实际可用性。一次握手成功只能说明当时该请求可达，持续传输能力需要通过完整测速确认。

### 传输协议与校验

[传输层](lib/src/network/transport.dart)接受 ASCII 公网域名及 443 或 1024–65535 范围内的端口，省略端口时使用 443。输入中不得包含 URL 协议头、路径、账号口令、IP 字面量或本地域名。客户端过滤 DNS 解析结果，连接经过检查的地址，并按原域名执行 TLS 证书校验。测速连接关闭应用层代理、重定向和自动解压。响应必须为 HTTP 200，且未经压缩。

| 操作 | Speedtest 兼容节点 | Cloudflare |
| --- | --- | --- |
| 预热与延迟 | `GET /hello`，响应以 `hello` 开头 | `GET /__down?bytes=0`，响应体为空 |
| 下载 | `GET /download?size=N` | `GET /__down?bytes=N` |
| 上传 | `POST /upload`，响应为 `size=N` | `POST /__up`，响应头 `cf-meta-upload-bytes` 等于 `N` |

`N` 表示请求或发送的字节数。每次请求生成独立的 `nocache` UUID。访问兼容节点时，同一次测速的各阶段共用一个随机 UUID v4 作为 `guid`。下载开始前检查 `Content-Length` 和 `application/octet-stream`，再按实际收到的数据块计数。上传数据由本机生成，只有回执字节数与本次请求完全一致时才计入成绩。控制响应限制为 4 KiB，目录响应限制为 1 MiB。重定向、HTTP 拒绝或协议校验失败均会终止当前阶段。

### 测量方法

- **延迟与抖动**　预热后连续采样 5 次 HTTP 往返耗时。延迟取中位数，抖动取原始采样顺序中相邻两次耗时之差绝对值的平均数，单位均为毫秒。耗时包含应用层和服务端处理时间。该方法不测量 ICMP 延迟或丢包率。
- **速率**　将当前方向有效字节数乘以 8，再除以实际耗时的微秒数，得到十进制 Mbps。单调时钟覆盖阶段内的建连、传输和回执等待时间。表盘约每 200 毫秒采样一次，最终成绩按整个阶段的累计字节和总耗时计算。
- **并发与块大小**　可选择单连接或最多 4 路并发。各路先预留本次请求的额度再发送，下载从 64 KiB 起步，上传从 4 KiB 起步。传输较快时逐步扩大至最多 16 MiB 和 2 MiB，单次请求耗时过长则缩小下一块。上传阶段对同一节点重建连接池。
- **连接中断**　个别连接中断后，其他连接可在原额度内继续，已预留额度不会再次分配。界面提示部分中断，JSON 分方向记录掉线数。全部连接中断则本阶段失败。到达时限时，已经收到的下载数据仍参与计量，未获回执的上传块不计入。任一方向有效字节为零时，测试无法完成。

比较线路时宜暂停后台大流量任务。单连接便于观察单条连接的吞吐瓶颈，多连接更容易利用高延迟链路。无线信号、VPN、路由变化及服务端限速均会影响结果。测速值反映到当前节点的 HTTPS 吞吐能力，无法单独用于认定接入宽带的标称速率。

## 隐私与数据导出

应用在内存中保留本次进程最近 25 次完整测速，退出进程后清除。历史页支持手动清空。点击「复制 JSON 结果」会将选定记录写入系统剪贴板，系统剪贴板历史或跨设备同步可能保留副本。

| JSON 字段 | 含义 |
| --- | --- |
| `completedUtc`、`endpoint`、`directory`、`serverId` | UTC 完成时间、实际节点地址、目录来源和可用的服务端 ID |
| `profile`、`connections`、`downloadDropped`、`uploadDropped` | 测速模式、配置的最大连接数、下载与上传阶段中断的连接数 |
| `httpMedianMs`、`httpJitterMs` | HTTP 延迟中位数与抖动，单位为毫秒 |
| `downloadMbps`、`downloadBytes`、`downloadUs` | 下载均速、实际接收字节数和阶段耗时微秒数 |
| `uploadMbps`、`uploadBytes`、`uploadUs` | 上传均速、服务端确认字节数和阶段耗时微秒数 |

全球目录服务可见搜索词和请求出口 IP。参与探测及测速的节点可见来源 IP 和请求元数据。应用不申请 GPS 定位，不读取个人文件作为上传内容，不生成持久设备标识，也不会将成绩上报至分析服务。第三方服务各自适用其使用条款和数据保留政策。

**目录代理**　环境变量 `KLANGTIX_DIRECTORY_PROXY` 接受 `host:port` 格式的 HTTP 隧道代理，仅用于 HTTPS 目录查询。未指定时使用 Dart 环境代理规则。在没有显式代理或绕过环境设置时，Windows 宿主可为当前进程读取简单的系统手动代理配置，不执行 PAC 脚本。实际测速使用直连套接字，仍受操作系统路由和 VPN 影响。因此，能加载目录并不意味着能直连其中的所有端口。

## 从源码构建

[主工程清单](pubspec.yaml)要求 Dart 3.13 至 4.0 之前的版本，以及 Flutter 3.47 或更高版本。上游 Flutter 构建已在 Flutter 3.50.2、Dart 3.14.2 环境执行。先按[官方安装说明](https://docs.flutter.dev/get-started/install)配置目标平台的工具链，再从项目根目录运行以下命令。

```powershell
flutter doctor -v
flutter pub get
flutter devices
flutter run -d windows
```

可将 `windows` 替换为设备列表中的目标 ID。HarmonyOS 使用下文的专用构建流程。

| 平台 | 构建工具及命令 | 已验证范围 |
| --- | --- | --- |
| Windows x64 | Visual Studio C++ 桌面工作负载、Windows SDK，`flutter build windows --release` | 已构建 Release，并通过原生联网集成测试。 |
| Android | Android SDK、与 Flutter 工具链匹配的 JDK 和 Gradle，`flutter build apk --debug` | 已在 Windows 上生成 APK，未进行 Android 真机测试。 |
| macOS | macOS、Xcode，`flutter build macos --release` | 已配置宿主、图标及网络客户端权限，待原生编译。 |
| iOS | macOS、Xcode，`flutter build ios --release --no-codesign` | 已配置宿主与图标目录，待原生编译及签名。 |
| Linux | Linux、Clang、CMake、Ninja、pkg-config、GTK 3 开发包，`flutter build linux --release` | 已配置 GTK 宿主与图标安装，待原生编译。 |
| HarmonyOS | CPF-Flutter 3.47.x、DevEco、API 17 | 已在上游 Flutter 验证隔离构建中的 Dart 适配层，待 HAP 构建与真机测试。 |

**Windows 与 Linux**　Windows 部署时需保留 `build\windows\x64\runner\Release` 下的全部文件，包括 `flutter_windows.dll` 和 `data`。目标机器需安装相应版本的 Microsoft Visual C++ 运行库。Linux 需保留对应架构的完整 `release/bundle` 目录及其中的 `lib` 和 `data`。

**Android**　应用 ID 为 `io.klangtix.app`。[Gradle 构建配置](android/app/build.gradle.kts)在 `android/key.properties` 存在时读取 `storeFile`、`storePassword`、`keyAlias` 和 `keyPassword`。密钥库相对路径以 Android 工程根目录为基准。密钥库与口令不得纳入版本控制。完成私有签名配置后，执行 `flutter build apk --release` 或 `flutter build appbundle --release`。缺少发布密钥时，Release 产物未签名。调试 APK 使用 Android 调试密钥。

**Apple 平台**　部署目标为 iOS 15 和 macOS 12。在 Xcode 中配置签名团队及与 Bundle ID 匹配的描述文件。无签名构建只用于编译验证，设备安装与分发需使用已签名的归档。macOS 沙箱的调试和发布权限文件均已允许出站连接。

### HarmonyOS 与 Flutter 3.47

鸿蒙宿主以 [CPF-Flutter 3.47.7 预览版](https://gitcode.com/CPF-Flutter/flutter_flutter/tree/3.47.7+ohos-0.0.1-pre)为基准，构建脚本限定 CPF-Flutter 3.47.x。安装 DevEco Studio、HarmonyOS 5.0.5 SDK（API 17）、OHPM 和 Hvigor，确认 CPF 工具链能够定位这些组件。[构建脚本](tool/build_ohos.ps1)会核对 SDK 版本及 `build hap` 能力。

```powershell
$cpf = 'D:\flutter-ohos\bin\flutter.bat'
& $cpf doctor -v
.\tool\build_ohos.ps1 -Flutter $cpf -Mode release
```

脚本在临时工程内复制源码、启用[鸿蒙界面适配层](ohos/design.dart)、解析 SDK 本地化依赖并同步图标。CPF-Flutter 在平台枚举中增加了 `TargetPlatform.ohos`，部分上游 `material_ui` 的穷举分支无法处理该值。因此鸿蒙构建使用 CPF SDK 内置 Material，保留相同的表盘弹簧参数，按按钮状态切换形状，并使用 SDK 进度指示器。主工程的依赖清单和锁文件保持不变。

默认输出为 `ohos\build\hap\release\entry-default-unsigned.hap`。签名构建需通过 `-SigningProfile` 指定完整的私有 DevEco `build-profile.json5`，其中签名材料使用绝对路径，并与应用包名及 `default` 产品匹配。脚本将已签名产物保存为 `entry-default-signed.hap`，退出时清理临时工程。签名配置和凭据应存放在项目目录之外。

## 验证与排障

```powershell
flutter analyze --no-pub
flutter test --no-pub --concurrency=1 test
.\tool\build_ohos.ps1 -TestAdapter
```

回归测试使用本地数据和仅监听回环地址的 HTTP 服务，覆盖目录过滤、公网地址限制、流量额度、时限、单路或全部连接中断、回执校验、重定向、取消与重启、语言切换和窄屏布局。适配层测试会先解析临时工程的依赖，再运行相同的测试集，无需调用 Hvigor。不同目标的 Flutter 构建应在同一工作目录内依次执行，避免原生插件注册文件被另一项构建覆盖。

下列命令会访问真实服务。[协议探针](tool/probe.dart)每次请求下载 64 KiB、上传 4 KiB。`--nearby` 会额外查询全球目录。检查已有授权的兼容节点时，可将域名及可选端口作为唯一参数传入。[实网集成测试](integration_test/speed_test.dart)在 Windows 原生窗口内触发 Cloudflare 节流测速，检查工作 isolate、上下行计量及会话历史，合计最多传输 32 MiB 测速载荷。

```powershell
dart run tool\probe.dart
dart run tool\probe.dart --nearby
flutter test --no-pub -d windows integration_test\speed_test.dart
```

| 现象 | 排查路径 |
| --- | --- |
| 全球目录无法加载 | 检查 DNS 与目录代理，再尝试 Cloudflare 或内置目录。命令行探针不会调用 Windows 宿主的系统代理读取逻辑。 |
| 握手通过，持续传输中断 | 先改用单连接，核对目标端口，再选同地区的另一家运营商交叉验证。小流量探针无法验证长时间传输能力。 |
| 节点拒绝请求或协议不匹配 | 记录界面显示的 HTTP 状态码，检查公共网络认证页、证书及服务端接口变化。保留 TLS 与响应校验。 |
| 上传曲线波动较大 | 回执按块到达，采样区间内可能没有完整回执。结合阶段均速和中断连接数判断。 |

## 代码结构与视觉资源

[目录解析](lib/src/network/directory.dart)、[传输协议](lib/src/network/transport.dart)、[测量调度](lib/src/network/engine.dart)和[会话状态](lib/src/controller.dart)各自独立。测速运行在单独的 Dart isolate 中。原有 [Rust 桥接工程](rust_builder)与主应用分离，不参与六个平台的常规构建。

[Material 主题](lib/src/ui/design.dart)为提供对应接口的组件启用 Material 3 Expressive。[AuroraMotion](lib/src/ui/motion.dart)通过同一个垂直同步时钟驱动指针、进度和阶段颜色。目标值更新时保留弹簧速度，动画收敛后停止调度。系统启用「减少动态效果」时，表盘直接更新到目标值。表盘和速率曲线分别设置重绘边界。该优化位于 Flutter 应用层，项目未改动系统渲染器，也未测定系统级渲染负载降幅。

[黑白线条图标](assets/branding/mark.svg)提供亮色与暗色资源。Android 包含自适应图标、旧版位图和单色主题图层，iOS 提供标准、深色和着色版本，HarmonyOS 提供默认及深色资源。桌面图标的实际切换由系统版本和启动器决定。图标生成脚本依赖 Windows PowerShell 与 WPF。

```powershell
.\tool\generate_icons.ps1
.\tool\build_ohos.ps1 -SyncIconsOnly
```

## 数据来源与许可

- [中国大陆快照](assets/nodes/cn.json)来自 [spiritLHLS/speedtest.cn-CN-ID 的 950ce2b 版本](https://github.com/spiritLHLS/speedtest.cn-CN-ID/tree/950ce2bab78c6b2f83c6f15a04d90733b478cf4f)，从 `CN.csv` 筛选标记为启用且支持 HTTPS 的条目。
- [亚太快照](assets/nodes/regional.json)来自 [spiritLHLS/speedtest.net-CN-ID 的 826d262 版本](https://github.com/spiritLHLS/speedtest.net-CN-ID/tree/826d262ffe460c7baa1f3bf8d5a532960fd47d59)，取自 `HK.csv`、`JP.csv`、`SG.csv` 和 `TW.csv`。两份快照均保留[原始 MIT 许可](assets/nodes/LICENSE)。鸿蒙宿主模板保留 [Flutter 许可](ohos/LICENSE.flutter)。
- 全球目录由 [Speedtest.net](https://www.speedtest.net/) 提供，Anycast 节点使用 [Cloudflare Speed Test](https://speed.cloudflare.com/)。第三方服务的可用性和使用条件可能变化，部署前应核对服务条款。设计参考了 [speedtaier](https://github.com/transflo/speedtaier)、[speedtest-net](https://12101111.github.io/speedtest-net/) 和 [V2EX 讨论](https://www.v2ex.com/t/1236293)。

Klangtix 采用 [PolyForm Shield 1.0.0](LICENSE)，使用及分发须遵守其中的竞争限制和通知条款。第三方软件与数据保留各自许可。应用内可通过「测速设置 → 软件许可」查看相关声明。
