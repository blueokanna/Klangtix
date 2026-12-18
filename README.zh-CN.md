# Klangtix

[English](README.md) · 简体中文 · [PolyForm Shield 1.0.0](LICENSE)

Klangtix 提供公网 HTTPS 测速、TCP 建连计时、局域网双端吞吐测试和无线链路诊断。Flutter 宿主覆盖 Windows、macOS、Linux、Android、iOS 和 HarmonyOS。吞吐测试在独立的 Dart isolate 中运行，Rust 原生模块负责网关回显探测。项目不包含独立的 Flutter Web 客户端。

![Windows 原生窗口中的公网实测结果](docs/images/desktop-dark.png)

[Android 浅色首页](docs/images/compact-light.png) · [外观面板](docs/images/appearance.png) · [局域网客户端](docs/images/lan-client.png) · [ktix 简体中文](docs/images/ktix-zh.png) · [ktix 德语](docs/images/ktix-de.png)

手机截图来自 Android API 37 模拟器。两张 ktix 截图展示同一次探测切换语言后的读数。模拟器通过 `10.0.2.2` 访问宿主机，收到 5 次回显应答，往返延迟中位数为 4.37 ms。接收 2 Mbps、发送 1 Mbps 是 Android 为虚拟接口报告的链路参数，不能据此推断实体 Wi-Fi 网络的吞吐量。

| 测量目标 | 应用入口 | 所需对端 |
| --- | --- | --- |
| 手机与接入点的 Wi-Fi 协商速率、网关往返延迟 | 局域网 → ktix | 无需启动测速服务器。网关需允许 ICMP 回显，才能测得延迟。 |
| 手机与局域网设备之间的实际吞吐量 | 局域网 → OpenSpeedTest 或 iperf3 | 同一可信网络中的兼容服务端，可由另一台设备上的 Klangtix 提供。 |
| 设备到公网节点的上下行速率、请求延迟和抖动 | 互联网 → 选择测速节点 | 通过 HTTPS 协议校验的公网节点。 |
| 大陆线路 TCP 建连时间、抖动与成功次数 | 选择测速节点 → 中国大陆 → 泰尔 · TCP 延迟 | 所选地址与端口可建立 TCP 连接。 |

## 开始测速

1. 核对首页显示的流量上限。**默认采用标准模式和四路并发，正式测速的上下行有效载荷合计最多为 256 MiB。** 按流量计费时建议选择「省流量」。
2. 在「选择测速节点」中选择「中国大陆自动优选」或固定一个节点。比较不同接入网络时，应保持节点、模式和连接数一致。
3. 点击「开始测速」。表盘指示最近一个采样区间的速率，下载和上传卡片显示当前阶段的累计均速。完成后，表盘保留下载均速。缺失的指标显示为短横线。
4. 在「测速记录」中查看并复制完整结果。点击「停止测速」会终止工作 isolate。应用进入暂停或分离状态时也会停止测速。中止或失败的任务不会进入历史记录。

| 模式 | 单方向时限 | 单方向有效载荷上限 | 上下行合计上限 |
| --- | ---: | ---: | ---: |
| 省流量 | 4 秒 | 16 MiB | 32 MiB |
| 标准 | 7 秒 | 128 MiB | 256 MiB |
| 扩展 | 12 秒 | 512 MiB | 1 GiB |

先下载，后上传。各方向独立计时，在时长或流量任一达到上限时结束。节点发现、握手和延迟采样另计用时。所有并发连接共享当前方向的额度。下载按实际接收量计数，上传按节点协议核验每个请求。DNS、TLS、HTTP 头、重传和在途数据都会使运营商计费值与界面读数存在差异。

## 节点选择

| 入口 | 查询与选址方式 |
| --- | --- |
| 自动选择 | 向 Speedtest.net 请求最多 8 个附近候选，将返回结果中的前 4 个与 Cloudflare 并行预热，再按第二次成功请求的耗时择优。目录超时后仍可探测 Cloudflare。 |
| 全球 | 通过 Speedtest.net 的 HTTPS 目录按城市、国家或运营商检索，每次最多请求 100 条。搜索框留空时查询附近节点。 |
| 中国大陆自动优选 | 从本地目录选取候选，优先复核会话记录中最近成功的大陆节点。下载和上传均通过校验后才参与排序。 |
| 中国大陆 → HTTPS · 测速 | 34 个双向测速候选，覆盖 13 个省级地区、18 个城市。支持按省市、运营商、域名或节点 ID 检索。 |
| 中国大陆 → 泰尔 · TCP 延迟 | 587 个历史地址，覆盖 31 个省级地区、254 个省市组合。可筛选省份和运营商，按城市或 IP 检索。 |
| 亚太 | 内置 132 条候选记录，覆盖中国香港、日本、新加坡和中国台湾。以空格分隔多个关键词时，结果须匹配全部关键词。 |
| Cloudflare | 直连 `speed.cloudflare.com`，由 Anycast 路由决定实际接入位置。 |
| 自定义 | 输入有权测试的公网域名，可附加端口。服务端需支持下文列出的 HTTPS 接口。 |

打开「全球」页会发起目录请求。输入停止 500 毫秒后发出新查询，已过期的结果不会覆盖当前列表。内置目录均在本地检索。大陆目录支持「江苏省南京市中国电信」等连续输入，也可用空格组合多个关键词。手动指定节点后，本次测试固定使用该节点，避免混合不同网络路径的数据。

目录记录代表候选地址。服务端负载、运营商路由、端口策略、证书有效期和协议变化均会影响实际可用性。一次握手成功只能说明当时该请求可达，持续传输能力需要通过完整测速确认。

### 泰尔线路的覆盖范围和测量方法

[泰尔目录](assets/nodes/taier.json)仅在打开对应分区时加载。选择地址并点击「检测链路」后，[诊断模块](lib/src/network/taier.dart)向该地址串行发起最多 5 次 TCP 连接，单次上限 1.5 秒，间隔 180 毫秒。连接建立后立即关闭，不发送应用数据。停止或关闭面板会取消未完成的连接。浏览和搜索不会探测整份目录。

界面显示成功次数与尝试次数，延迟取成功样本的中位数。至少需要两个成功样本才能计算抖动。超时和拒绝连接均不计入延迟。结果仅反映当时到指定端口的建连耗时，无法推导丢包率、下载或上传速率，也不会写入吞吐测速历史。

[目录生成脚本](tool/build_taier.ps1)固定来源版本并校验 SHA-256。`speedtaier` 的 [bfde30a 快照](https://github.com/transflo/speedtaier/blob/bfde30a732420d883b289781bed3fb149706b9a1/serverlist_decrypted.json)含 596 个 IP，与 [3212959](https://github.com/transflo/speedtaier/blob/321295933f6ee67f381f37cd612d3e1c085f301d/serverlist_decrypted.json) 的地址交集为空，只有 45 个落在[比对网段](https://github.com/17mon/china_ip_list/blob/ad969874df17c5e15e437c682cd928309db5059c/china_ip_list.txt)内。生成器仅用该版本复核地点、运营商、名称和端口，保留 [a8d887b](https://github.com/transflo/speedtaier/blob/a8d887be68b0cfc1512e55a8e19bf0703802ab88/serverlist_decrypted.json) 与 `3212959` 中地址和标签完全一致且通过网段核验的记录。网段归属无法证明物理位置或当前服务身份。南京和上海的抽样文件传输请求收到 HTTP 403，因此未将这些地址接入 HTTPS 测速。

在仓库根目录执行 `powershell.exe -NoProfile -File .\tool\build_taier.ps1` 可重新生成目录。输入文件缓存在 `build\taier-sources`，再次运行时仍会校验散列。更新地名后需重新生成下文的字体子集。

### 中国大陆自动优选与故障回退

「中国大陆自动优选」直接读取[内置目录](assets/nodes/cn.json)，无需依赖全球目录服务。[选址模块](lib/src/network/probe.dart)最多抽取 8 个不同的主机，每批并行探测 2 个，单节点最多等待 6 秒，选址总时限为 10 秒。优先复核会话中最近成功的大陆节点、昆山节点和一个绥化节点，其余候选尽量覆盖不同省份、运营商和城市。历史成绩只影响探测顺序，所有候选均须重新验证。

每个候选先预热连接，再测量第二次 HTTP 往返耗时，然后读取 4 KiB 二进制数据并核对 4 KiB 上传回执。选址阶段在测速模式额度之外最多另计 64 KiB 有效载荷。固定长度响应、在途数据和协议开销会增加实际流量。获得两个有效候选后停止探测，优先采用复核通过的上次成功节点，其余按 HTTP 耗时排序。

正式测速失败且上下行均有剩余额度时，最多切换一次已验证的备用节点。切换会清空旧曲线并重新采样延迟，已预留的字节仍从原额度扣除。历史记录只保存成功线路的测量结果。手动固定的节点不会自动切换。若候选均不可用，可在「中国大陆」列表中按城市或运营商筛选，核对当前网络的出站端口策略及节点证书。

### 传输协议与校验

[传输层](lib/src/network/transport.dart)接受 ASCII 公网域名及 443 或 1024–65535 范围内的端口，省略端口时使用 443。输入中不得包含 URL 协议头、路径、账号口令、IP 字面量或本地域名。客户端过滤 DNS 解析结果，连接经过检查的地址，并按原域名执行 TLS 证书校验。测速连接关闭应用层代理、重定向和自动解压。响应必须为 HTTP 200，且未经压缩。

| 操作 | Speedtest 兼容节点 | Cloudflare |
| --- | --- | --- |
| 预热与延迟 | `GET /hello`，响应以 `hello` 开头 | `GET /__down?bytes=0`，响应体为空 |
| 下载 | `GET /download?size=N` | `GET /__down?bytes=N` |
| 上传 | `POST /upload`，响应为 `size=N` | `POST /__up`，响应头 `cf-meta-upload-bytes` 等于 `N` |

`N` 表示请求或发送的字节数。每次请求生成独立的 `nocache` UUID。访问兼容节点时，同一次测速的各阶段共用一个随机 UUID v4 作为 `guid`。下载开始前检查 `Content-Length` 和 `application/octet-stream`，再按实际收到的数据块计数。上传数据由本机生成，只有回执字节数与本次请求完全一致时才计入成绩。控制响应限制为 4 KiB，目录响应限制为 1 MiB。重定向、HTTP 拒绝或协议校验失败均会终止当前阶段。

部分内置 `*.speedtest.cn` 节点在握手中标明 v3，且不论请求大小均返回 10 MiB 二进制响应。仅当域名、握手版本、内容类型和固定长度同时匹配时，客户端才按预留额度读取响应前段，达到额度后立即关闭该连接，避免为复用连接而继续接收剩余数据。此类节点的 `upload size:N` 回执同样要求字节数完全一致。认证页、数据截断或错误回执均无法通过校验。

### 南京航空航天大学 LibreSpeed

[南航测速站](https://speed.nuaa.edu.cn/)支持手动选择。预热和延迟请求访问 `GET /backend/empty.php`。下载请求使用 `GET /backend/garbage.php?ckSize=N`，每块 1 或 2 MiB，按解码后的二进制正文计数，排除 HTTP 分块边界。正常结束的响应须满足请求长度。上传完整发送请求体且 `POST /backend/empty.php` 返回空正文的 HTTP 200 后才计量。服务端不返回接收字节数。该规则仅适用于内置南航条目，自定义输入同一域名仍执行标准回执校验。大陆自动优选仅从支持精确回执的 33 个候选中取样。

### 测量方法

- **延迟与抖动**　预热后连续采样 5 次 HTTP 往返耗时。延迟取中位数，抖动取原始采样顺序中相邻两次耗时之差绝对值的平均数，单位均为毫秒。耗时包含应用层和服务端处理时间。该方法不测量 ICMP 延迟或丢包率。
- **速率**　将当前方向有效字节数乘以 8，再除以实际耗时的微秒数，得到十进制 Mbps。单调时钟覆盖阶段内的建连、传输和回执等待时间。表盘约每 200 毫秒采样一次，最终成绩按整个阶段的累计字节和总耗时计算。
- **并发与块大小**　可选择单连接或最多 4 路并发。各路先预留本次请求的额度再发送。通常下载从 64 KiB 起步，上传从 4 KiB 起步，两个方向均可逐步增加至 2 MiB。采用固定响应的大陆 v3 节点每次最多预留 10 MiB 下载额度。上传阶段对同一节点重建连接池。
- **连接中断**　个别连接中断后，其他连接可在原额度内继续，已预留额度不会再次分配。界面提示部分中断，JSON 分方向记录掉线数。全部连接中断则本阶段失败。到达时限时，已经收到的下载数据仍参与计量，尚未通过协议校验的上传块不计入。任一方向有效字节为零时，测试无法完成。

比较线路时宜暂停后台大流量任务。单连接便于观察单条连接的吞吐瓶颈，多连接更容易利用高延迟链路。无线信号、VPN、路由变化及服务端限速均会影响结果。测速值反映到当前节点的 HTTPS 吞吐能力，无法单独用于认定接入宽带的标称速率。

## ktix 无服务器链路检测

在「局域网 → ktix」中点击「检测链路」。默认读取当前 Wi-Fi 的 IPv4 网关，也可填写自有路由器的私有 IPv4 地址。手动地址只改变回显目标，协商速率始终来自当前无线接口。ktix 不需要在路由器上安装服务，也不会开启监听端口。

- **接收、发送链路速率**由操作系统和无线驱动报告，单位为 Mbps。两者可能不同，也可能随信号、干扰或节能状态改变。加密、介质竞争、重传和协议头会占用空口时间，因此协商速率无法直接换算为应用层吞吐量。
- **路由器往返延迟**由 [Rust 回显模块](rust/src/echo.rs)测量。最多发送 5 次 IPv4 ICMP Echo，每次最多等待 450 毫秒，两次探测间隔约 120 毫秒。结果取有效回显的中位数，同时显示收到的回显数。系统不允许普通套接字发送 ICMP、设备屏蔽回显或没有有效网关时，缺失项显示为 `—`。回显数量不足以推断无线链路丢包率。
- **实际吞吐量**需要能够接收和发送数据的对端。路由器已提供兼容服务时，直接填写路由器地址。也可使用通过网线接入同一路由器的电脑作为对端，此时测得的是手机经接入点到电脑的整条路径。

| 原生宿主 | 系统可能提供的无线数据 |
| --- | --- |
| Android 10 及以上、Windows、HarmonyOS API 17 | 接收速率、发送速率、网关 |
| macOS、使用 NetworkManager 的 Linux | 发送速率及网关，取决于驱动和系统服务 |
| iOS、Android 7 至 9 | Wi-Fi 路由信息及可用的网关。无独立的双向速率读数。 |

## 局域网双端测速

1. 两台设备接入同一可信网络。服务端打开「局域网」，选定协议和「服务器」，通过刷新按钮列出接口。默认的 `127.0.0.1` 仅供本机测试。跨设备使用时明确选择本机的私网 IPv4 地址，核对端口后启动服务器。
2. 客户端选择相同协议，输入服务端的私网 IPv4 地址和端口。端口范围为 1024–65535。单向时长可选 3、5 或 10 秒，先下载再上传。速率方向以客户端为准。局域网模式按时间运行，流量可超过公网模式上限。
3. 测试结束后停止服务器。切换应用内页面会保留当前任务。应用暂停或分离时会停止任务并释放监听端口。公网测速、局域网测试和 ktix 互斥。若无法连接，检查访客网络隔离、系统局域网权限以及主机防火墙对所选私有接口的入站规则。

切换协议时，当前会话分别保留 OpenSpeedTest 和 iperf3 的端口。地址和端口接受全角数字及两组阿拉伯文数字，地址还接受全角句点。端口必须完整通过校验。粘贴超长数值或夹杂其他字符的端口时，应用保留输入并提示更正。

**网络边界**　界面只接受回环地址或 RFC 1918 私有 IPv4 地址。ktix 还排除回环地址。局域网协议采用明文传输且没有用户认证。仅在受控设备间使用，不应配置公网端口映射。私网地址本身无法验证设备身份。

### OpenSpeedTest

默认端口为 `3000`。客户端使用 HTTP `GET /downloading` 和 `POST /upload`。内置服务器提供 30 MiB 下载响应，单次上传限制为 35 MiB，最多同时处理 32 个请求。服务端支持 `HEAD` 和 `OPTIONS`，检查对端地址、`Host` 和浏览器请求来源。服务器显示最近完成的请求样本，客户端按整个阶段计量，两个读数的统计窗口不同。

在局域网浏览器中访问 `http://192.168.1.20:3000/`，将示例地址替换为实际监听地址。内置页面按浏览器语言显示，两个方向各运行 3 秒，支持取消。已验证内置双端及浏览器收发。另在本机回环地址上使用 OpenSpeedTest 上游的 Nginx 配置及 30 MiB 下载文件，验证了应用客户端的上传与下载。上游浏览器客户端与内置服务器之间的完整流程尚未验证。

### iperf3

默认端口为 `5201`。当前实现支持单路 TCP 定时测速及反向传输。使用 Windows iperf3 3.22.1 验证了应用作为客户端和服务端时的正向、反向传输。UDP、多流、同时双向以及认证模式不在当前实现范围内。

在自有的局域网主机上启动 iperf3 服务端时，使用该主机的私网地址。

```shell
iperf3 -s -B 192.168.1.20 -p 5201
```

若由 Klangtix 监听该地址，可在另一台设备上依次测量客户端上传和下载。

```shell
iperf3 -c 192.168.1.20 -p 5201 -t 5 -P 1
iperf3 -c 192.168.1.20 -p 5201 -t 5 -P 1 -R
```

## 隐私与数据导出

应用在内存中保留最近 25 次完整的公网测速记录。局域网和 ktix 的读数只显示在各自的面板中。退出进程后，历史记录和偏好设置一并清除。手动清空历史后，大陆自动优选也不再优先复核上次成功的节点。点击「复制测速结果（JSON）」会将选定的公网记录写入系统剪贴板，系统剪贴板历史或跨设备同步可能保留副本。

| JSON 字段 | 含义 |
| --- | --- |
| `completedUtc`、`endpoint`、`directory`、`serverId` | UTC 完成时间、实际节点地址、目录来源和可用的服务端 ID |
| `profile`、`connections`、`downloadDropped`、`uploadDropped` | 测速模式、配置的最大连接数、下载与上传阶段中断的连接数 |
| `httpMedianMs`、`httpJitterMs` | HTTP 延迟中位数与抖动，单位为毫秒 |
| `downloadMbps`、`downloadBytes`、`downloadUs` | 下载均速、实际接收字节数和阶段耗时微秒数 |
| `uploadMbps`、`uploadBytes`、`uploadUs` | 上传均速、通过协议校验的上传字节数和阶段耗时微秒数 |
| `uploadVerification` | `byteCount` 表示服务端回执字节数与发送量一致。`httpCompletion` 表示完整发送并收到符合约定的空响应。 |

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

**在首次原生构建前**，先通过 `rustup` 安装稳定版 Rust 和目标平台的标准库。[CargoKit](rust_builder/cargokit) 通过 Gradle、CMake 或 CocoaPods 调用 Cargo。[原生桥接包](rust_builder)是主应用的运行时依赖，工作 isolate 按需加载原生库。仓库已包含 Flutter Rust Bridge 2.13.0 生成的绑定。修改 Rust 接口后，使用同版本生成器在项目根目录执行 `flutter_rust_bridge_codegen generate`。

Android 需要 Flutter 指定的 NDK 和相应 ABI 的 Rust 目标。下列命令包括 ARMv7、ARM64、x86 和 x86-64，覆盖调试模拟器的构建需求。

```powershell
rustup target add armv7-linux-androideabi aarch64-linux-android i686-linux-android x86_64-linux-android
cargo test --locked --manifest-path rust\Cargo.toml
cargo clippy --locked --manifest-path rust\Cargo.toml --all-targets -- -D warnings
```

运行其他上游平台时，将 `windows` 替换为设备列表中的目标 ID。iOS 真机需安装 `aarch64-apple-ios`，模拟器需安装对应架构的模拟器目标。HarmonyOS 使用下文的专用构建流程。

| 平台 | 构建工具及命令 | 已验证范围 |
| --- | --- | --- |
| Windows x64 | Visual Studio C++ 桌面工作负载、Windows SDK，`flutter build windows --release` | 已构建 Release，并通过原生联网集成测试。 |
| Android | Android SDK、NDK、JDK 17、Gradle，`flutter build apk --debug` | API 37 模拟器已验证两种局域网协议、宿主 HTTP 收发、玻璃导航和 Rust 回显。实体手机无线链路待验证。 |
| macOS | macOS、Xcode、CocoaPods，`flutter build macos --release` | 已配置宿主、图标及网络权限，待原生编译。 |
| iOS | macOS、Xcode、CocoaPods，`flutter build ios --release --no-codesign` | 已配置宿主与图标目录，待原生编译及签名。 |
| Linux | Linux、Clang、CMake、Ninja、pkg-config、GTK 3 开发包，`flutter build linux --release` | 原生链路读取模块已编译，完整 Flutter 应用待构建及运行验证。 |
| HarmonyOS | CPF-Flutter 3.47.x、DevEco、API 17 | 已在上游 Flutter 验证隔离构建中的 Dart 适配层，待 HAP 构建与真机测试。 |

### Windows 单文件分发

先构建 x64 应用，再运行[打包脚本](tool/package_windows.ps1)。需要 NSIS 3.13 和可再发行的 x64 Visual C++ 运行库。脚本默认查找 `build\nsis\nsis-3.13\makensis.exe` 并从 Visual Studio 安装目录定位 CRT。其他安装位置可通过 `-MakeNSIS` 和 `-RuntimeDirectory` 指定。发布前应核对构建环境适用的微软运行库再分发条款。

```powershell
flutter build windows --release
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tool\package_windows.ps1 -Verify
```

`build\distribution` 目录生成两个独立的 EXE，均包含 Flutter 运行时、Rust 动态库、应用资源和必要的运行库。

- **Klangtix-Portable.exe** 每次启动时解包到独立的临时目录，正常退出后清理，不注册安装信息。强制结束进程可能留下临时文件。
- **Klangtix-Setup.exe** 安装到当前账户的 `%LOCALAPPDATA%\Programs\Klangtix`，创建快捷方式及卸载项。安装、卸载均支持 `/S` 静默模式。文件布局发生变化时，先卸载旧版本。

两份 EXE 的[语言资源](tool/windows/languages.nsh)覆盖应用支持的 12 种语言。NSIS 按 Windows 显示语言选择提示文案，独立于应用内语言设置。葡萄牙语使用巴西版本，西班牙语使用国际版本。系统语言不匹配时回退至英语。

`-Verify` 会同时启动两个便携实例，并使用独立的测试安装包在隔离目录完成安装、修复和卸载。验证内容包括文件哈希、快捷方式、注册表、目录联接点拦截及用户文件保留。打包脚本不附加 Authenticode 签名。

**Linux**　部署时保留目标架构的完整 `release/bundle` 目录及其中的 `lib`、`data` 和原生 Rust 库。

**Android**　应用 ID 为 `io.klangtix.app`。[Gradle 构建配置](android/app/build.gradle.kts)在 `android/key.properties` 存在时读取 `storeFile`、`storePassword`、`keyAlias` 和 `keyPassword`。密钥库相对路径以 Android 工程根目录为基准。密钥库与口令不得纳入版本控制。完成私有签名配置后，执行 `flutter build apk --release` 或 `flutter build appbundle --release`。缺少发布密钥时，Release 产物未签名。调试 APK 使用 Android 调试密钥。

从集成测试或调试构建切换至发布构建时，依次运行各构建任务，并保留 `flutter build apk --release` 默认的插件注册生成步骤。在 Flutter 3.50.2 下，`--no-pub` 可能使 Android 注册文件继续引用仅调试构建使用的 `integration_test` 插件。由 Flutter 按目标模式重新生成该文件即可。

**Apple 平台**　部署目标为 iOS 15 和 macOS 12。在 Xcode 中配置签名团队及与 Bundle ID 匹配的描述文件。设备安装与分发需使用已签名的归档。macOS 沙箱的调试和发布权限文件均已允许出站和入站连接。两个宿主均包含[本地网络授权提示的多语言资源](assets/InfoPlist.xcstrings)。首次访问局域网时需根据系统提示授权。

### HarmonyOS 与 Flutter 3.47

鸿蒙宿主以 [CPF-Flutter 3.47.7 预览版](https://gitcode.com/CPF-Flutter/flutter_flutter/tree/3.47.7+ohos-0.0.1-pre)为基准，构建脚本限定 CPF-Flutter 3.47.x。安装 DevEco Studio、HarmonyOS 5.0.5 SDK（API 17）、OHPM 和 Hvigor，确认 CPF 工具链能够定位这些组件。[构建脚本](tool/build_ohos.ps1)会核对 SDK 版本及 `build hap` 能力。

```powershell
$cpf = 'D:\flutter-ohos\bin\flutter.bat'
& $cpf doctor -v
rustup target add aarch64-unknown-linux-ohos
$env:OHOS_SDK_HOME = 'D:\DevEco\sdk\default\openharmony\native'
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tool\build_ohos.ps1 -Flutter $cpf -Mode release
```

将命令中的路径替换为实际 SDK 安装位置。`OHOS_SDK_HOME` 指向包含 `llvm\bin\clang.exe` 和 `sysroot` 的原生工具链目录。当前目标架构为 arm64，脚本按 Cargo 锁文件为 `aarch64-unknown-linux-ohos` 编译原生库，随后将其复制到临时工程的 `ohos\entry\libs\arm64-v8a`。

脚本在临时工程内复制源码、启用[鸿蒙界面适配层](ohos/design.dart)、解析 SDK 本地化依赖并同步图标。CPF-Flutter 在平台枚举中增加了 `TargetPlatform.ohos`，部分上游 `material_ui` 的穷举分支无法处理该值。因此鸿蒙构建使用 CPF SDK 内置 Material，保留相同的表盘弹簧参数，按按钮状态切换形状，并使用 SDK 进度指示器。主工程的依赖清单和锁文件保持不变。

默认输出为 `ohos\build\hap\release\entry-default-unsigned.hap`。签名构建需通过 `-SigningProfile` 指定完整的私有 DevEco `build-profile.json5`，其中签名材料使用绝对路径，并与应用包名及 `default` 产品匹配。脚本将已签名产物保存为 `entry-default-signed.hap`，退出时清理临时工程。签名配置和凭据应存放在项目目录之外。

## 验证与排障

```powershell
flutter analyze --no-pub
flutter test --no-pub --concurrency=1 test
.\tool\build_ohos.ps1 -TestAdapter
```

回归测试使用本地数据和仅监听回环地址的 HTTP 服务，覆盖目录过滤、公网地址限制、流量额度、连接中断、v3 传输取消、回执校验、工作线程退出、12 种语言及 1.7 倍文字缩放下的窄屏布局。适配层测试会先解析临时工程的依赖，再运行相同的 Dart 测试集。HAP 编译、ArkTS 宿主和 arm64 原生库加载仍需使用 DevEco 工具链和设备单独验证。

主工程和适配层均可启用 6 项外部互通测试。

- 将 `IPERF3` 设为命令行程序的绝对路径，或将其目录加入 `PATH`。4 项测试分别覆盖应用作为客户端和服务端时的正向及反向 TCP 传输。
- 在 `127.0.0.1` 上启动独立的 OpenSpeedTest HTTP 服务，将 `OPENSPEEDTEST_PORT` 设为监听端口。2 项测试分别执行 1 秒下载和 1 秒上传，服务需提供 `/downloading` 和 `/upload`。

各目标的原生集成测试依次执行。[局域网用例](integration_test/lan_test.dart)切换两种玻璃样式，并从界面分别启动两种协议的客户端和服务端。用例还会在切换到其他页面后通过回环地址完成一次传输，再返回局域网页面停止监听。ktix 用例检查原生桥接和当前网络接口。若需将收到真实回显设为通过条件，可附加 `--dart-define=KTIX_TEST_ROUTER=192.168.1.1`，将地址替换为经授权且支持 ICMP 的私有地址。

```powershell
cargo test --locked --manifest-path rust\Cargo.toml -- --include-ignored
flutter test -d windows integration_test\lan_test.dart integration_test\ktix_test.dart
```

下列命令会访问真实服务。[协议探针](tool/probe.dart)通常请求下载 64 KiB、上传 4 KiB。`--nearby` 额外查询全球目录。`--mainland` 按内置地址选择协议，南航的下载块为 1 MiB。`--taier` 只接受目录中的完整地址和端口，只计时建连。检查已有授权的兼容节点时，可将域名及可选端口作为唯一参数传入。[Cloudflare 集成测试](integration_test/speed_test.dart)和[大陆集成测试](integration_test/mainland_test.dart)共执行三次省流量测速，覆盖 Cloudflare、大陆自动优选及南航手选。每次正式测速的有效载荷上限为 32 MiB，选址和协议开销另计。

```powershell
dart run tool\probe.dart
dart run tool\probe.dart --nearby
dart run tool\probe.dart --mainland speed.nuaa.edu.cn
dart run tool\probe.dart --taier 218.2.122.246:65499
flutter test -d windows integration_test\speed_test.dart integration_test\mainland_test.dart
```

| 现象 | 排查路径 |
| --- | --- |
| 全球目录无法加载 | 检查 DNS 与目录代理，再尝试 Cloudflare 或内置目录。命令行探针不会调用 Windows 宿主的系统代理读取逻辑。 |
| 握手通过，持续传输中断 | 先改用单连接，核对目标端口，再选同地区的另一家运营商交叉验证。小流量探针无法验证长时间传输能力。 |
| 节点拒绝请求或协议不匹配 | 记录界面显示的 HTTP 状态码，检查公共网络认证页、证书及服务端接口变化。保留 TLS 与响应校验。 |
| 上传曲线波动较大 | 回执按块到达，采样区间内可能没有完整回执。结合阶段均速和中断连接数判断。 |

## 代码结构与视觉资源

[目录解析](lib/src/network/directory.dart)、[传输协议](lib/src/network/transport.dart)、[测量调度](lib/src/network/engine.dart)和[会话状态](lib/src/controller.dart)各自独立。[局域网会话](lib/src/lan/session.dart)管理工作 isolate 的生命周期和端口释放。[链路读取模块](lib/src/lan/ktix.dart)通过平台通道获取操作系统提供的网络信息，再由工作 isolate 调用 [Rust 桥接模块](rust_builder/lib/ktix.dart)执行有次数和时限约束的 ICMP 探测。Windows 使用 IP Helper，Unix 系统使用受操作系统权限约束的 ICMP 数据报套接字。即使系统无法执行回显探测，界面仍保留已取得的协商速率。

### 外观与动效

「外观」提供跟随系统、浅色、深色三种模式，主题色可选翡翠绿、靛蓝、琥珀橙和玫瑰红。[Material 主题](lib/src/ui/design.dart)为支持的组件启用 Material 3 Expressive。选项标签、分段按钮和活动标记的形状随交互状态变化，表盘与曲线颜色随主题更新。[AuroraMotion](lib/src/ui/motion.dart)通过同一个垂直同步时钟驱动指针、进度和阶段颜色。目标值变化时延续弹簧速度，动画收敛后停止请求新帧。系统启用「减少动态效果」时，表盘和导航选择直接更新到目标位置。表盘和速率曲线分别设置重绘边界。调度位于 Flutter 应用层，尚未测量系统级渲染负载变化。

窄屏下可在[外观面板](lib/src/ui/appearance.dart)的「导航栏样式」中设置底部[胶囊导航栏](lib/src/ui/glass.dart)。**AeroGlass** 对胶囊轮廓内的背景做模糊处理。**LiquidGlass** 在支持图像着色器滤镜的渲染器上叠加[折射效果](assets/shaders/liquid.frag)，不支持时保留模糊和边缘高光。高对比度模式使用不透明背景。窗口宽度达到 860 逻辑像素后，导航移至顶部并停用背景滤镜。

点击标签或横向拖动[选中指示器](lib/src/ui/dock_selector.dart)即可切页。指示器与前景共用一个动态裁切区域，图标与文字沿移动边缘同步切色。松手时确定目标页，系统取消手势时回到原页。阿拉伯语布局同步反转拖动方向。空间不足时显示短标签或仅保留图标，工具提示和屏幕阅读器仍提供完整名称。

### 语言与字体

[语言匹配规则](lib/src/ui/translations.dart)覆盖简体中文、繁体中文、英语、日语、韩语、法语、德语、西班牙语、葡萄牙语、俄语、阿拉伯语和意大利语。中文优先采用语言标记中明确指定的简繁字形，其次根据地区判断。阿拉伯语采用从右到左的导航布局。数值按当前语言格式显示。内置浏览器页面独立读取请求中的语言偏好。

应用随附 Noto Sans、Noto Sans Arabic 和四套中日韩字形子集。主题按界面语言设置回退字体。[节点名称与地区](lib/src/ui/formatting.dart)还会按文字和地区单独选择字体，因此英文界面也能使用内置字体显示日语地名和阿拉伯语运营商名称。未收录的字符由系统字体补足。[字体源目录](assets/fonts)保留四套完整的中日韩字体，便于重新生成。四套字体计入应用资源的总大小由 41,637,060 字节降至 2,776,724 字节。六套字体均保留 SIL Open Font License 许可声明。

更新翻译或节点数据后，在生成资源的 Python 环境中安装 `fonttools==4.69.1`，构建前执行[字形裁剪脚本](tool/subset_fonts.ps1)。脚本从 Dart 源码和内置节点数据提取字符，将生成的字体写入 `ui` 子目录。

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tool\subset_fonts.ps1
```

### 内存实测

下表为扩充大陆目录前的历史基线。测试未覆盖打开或筛选泰尔目录时的内存占用。

[上传数据生成器](lib/src/payload.dart)在每个发送 isolate 内复用一块 64 KiB 的只读缓冲区，末尾不足一块的数据通过视图截取并按流写入。[页面容器](lib/src/ui/shell.dart)按需创建页面，暂停隐藏页面的动画，过渡结束后释放互联网和历史页面，同时保留局域网表单。主题缓存只保存当前语言、配色和对比度对应的明暗两套主题。

每组在同一台设备、同一构建模式下启动三次，表中取中位数。Windows 在进程创建 7 秒后读取进程计数器。Android API 37 模拟器使用 1080 × 2400 分辨率和 420 dpi 屏幕密度，在 `am start -W` 返回 7 秒后通过 `dumpsys meminfo` 读取按比例分摊的驻留内存（PSS）。随后依次进入局域网、测速记录和互联网，分别等待 2 秒、2 秒和 4 秒，再次读取 PSS。降幅按原始 KiB 数据计算。

| 环境与统计口径 | 优化前 | 优化后 | 降幅 |
| --- | ---: | ---: | ---: |
| Windows x64 Release，进程私有内存 | 322.3 MiB | 171.2 MiB | 46.9% |
| Windows x64 Release，工作集 | 133.8 MiB | 117.3 MiB | 12.3% |
| Android API 37 模拟器 Debug，冷启动 PSS | 387.4 MiB | 290.0 MiB | 25.1% |
| Android API 37 模拟器 Debug，切页后 PSS | 382.5 MiB | 316.1 MiB | 17.4% |

Windows 三次私有内存读数分别为 168.2、171.2 和 305.3 MiB，工作集范围为 116.9 至 139.8 MiB。启动样本波动较大，中位数降幅不能代表每次启动的表现。数据仅覆盖启动与页面切换，持续传输峰值和 Android 实体手机表现需另行测量。Windows 私有内存与 Android PSS 的统计口径不同，不能直接比较。

[黑白线条图标](assets/branding/mark.svg)提供亮色与暗色资源。Android 包含自适应图标、旧版位图和单色主题图层，iOS 提供标准、深色和着色版本，HarmonyOS 提供默认及深色资源。桌面图标的实际切换由系统版本和启动器决定。图标生成脚本依赖 Windows PowerShell 与 WPF。

```powershell
.\tool\generate_icons.ps1
.\tool\build_ohos.ps1 -SyncIconsOnly
```

## 数据来源与许可

- [中国大陆 HTTPS 目录](assets/nodes/cn.json)包含 [spiritLHLS/speedtest.cn-CN-ID 的 950ce2b 版本](https://github.com/spiritLHLS/speedtest.cn-CN-ID/tree/950ce2bab78c6b2f83c6f15a04d90733b478cf4f)和单独核验的南航站点。`CN.csv` 的 57 条记录中有 33 条同时满足 `active=1` 和 `https=1`，另有 22 条未标记 HTTPS、2 条标记为 `active=2`。
- [亚太快照](assets/nodes/regional.json)来自 [spiritLHLS/speedtest.net-CN-ID 的 826d262 版本](https://github.com/spiritLHLS/speedtest.net-CN-ID/tree/826d262ffe460c7baa1f3bf8d5a532960fd47d59)，取自 `HK.csv`、`JP.csv`、`SG.csv` 和 `TW.csv`。[原始 MIT 许可](assets/nodes/LICENSE)适用于上述两个 spiritLHLS 来源。泰尔地址的来源及核验方法见上文，`speedtaier` 所用版本未附许可文件。鸿蒙宿主模板保留 [Flutter 许可](ohos/LICENSE.flutter)。
- 全球目录由 [Speedtest.net](https://www.speedtest.net/) 提供，Anycast 节点使用 [Cloudflare Speed Test](https://speed.cloudflare.com/)。第三方服务的可用性和使用条件可能变化，部署前应核对服务条款。设计参考了 [speedtaier](https://github.com/transflo/speedtaier)、[speedtest-net](https://12101111.github.io/speedtest-net/) 和 [V2EX 讨论](https://www.v2ex.com/t/1236293)。

Klangtix 采用 [PolyForm Shield 1.0.0](LICENSE)，使用及分发须遵守其中的竞争限制和通知条款。第三方软件与数据保留各自许可。应用内可通过「测速设置 → 软件许可协议」查看相关声明。
