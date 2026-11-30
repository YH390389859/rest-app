# Rest for Windows

macOS 版（仓库里的 `macos/` 目录）的 Windows 移植，用 **C# / .NET 8 + WPF** 重写平台层。

核心约束：**节奏模型只有一份语义**。`src/Rest.Core/BreakPlanner.cs` 是
`../macos/Sources/Rest/Scheduler.swift` 的逐条移植，并由 `tests/Rest.Core.Tests` 里 28 个用例锁住行为；
改任何一边都必须同步另一边，否则测试会红。

对外分发走**微软商店**（MSIX，微软重签），GitHub Release 只留免安装的 portable.zip 作兜底；
安装器已经移除，理由见「为什么不再有安装器」。

## 为什么不能"直接编译到 Windows"

Swift 那套 UI 和媒体控制层在 Windows 上不存在：

| macOS 依赖 | Windows 上有没有 | 本仓库的处理 |
| --- | --- | --- |
| AppKit / SwiftUI（`NSScreen`、`NSWindow`、`NSStatusItem`） | 没有 | WPF 窗口 + WinForms `NotifyIcon` / `Screen` |
| MediaRemote（**私有框架**，`dlopen`） | 没有 | SMTC `GlobalSystemMediaTransportControlsSessionManager`（**公开 API**） |
| CoreAudio 进程对象 API | 没有 | `IAudioSessionManager2` COM 互操作 |
| AppleScript / 辅助功能点「暂停」按钮 | 没有 | 不需要——SMTC 能按应用直接下发暂停 |
| `SMAppService` 登录启动 | 没有 | `HKCU\...\CurrentVersion\Run` |
| `CGEventSource` 空闲检测 | 没有 | `GetLastInputInfo` |
| `NSSound` 系统音 | 没有 | `winmm.dll!PlaySound` + 系统 wav |

好消息：Windows 的媒体控制反而更简单。macOS 版要实现「系统 Now Playing 槽位 → AppleScript →
辅助功能按按钮」三级降级，是因为系统只有一个 Now Playing 槽；Windows 每个应用有独立 SMTC 会话，
一条 `TryPauseAsync()` 就够了。

## 工程结构

```
windows/
├── Rest.sln
├── build.ps1                      # 对应 macOS 的 build.sh
├── src/
│   ├── Rest.Core/                 # 纯 .NET，不含任何 Windows API，可在 macOS 上编译+测试
│   │   ├── BreakPlanner.cs        # ← 移植自 Scheduler.swift（唯一需要逐字对齐的类）
│   │   ├── RestSettings.cs        # ← 移植自 AppSettings.swift
│   │   └── Storage.cs             # 设置持久化（JSON）+ IClock 时钟抽象
│   ├── Rest.Platform.Windows/     # WinRT + P/Invoke + COM，无 UI（也能在 macOS 上编译）
│   │   ├── Media/MediaService.cs          # SMTC 枚举 / 暂停 / 恢复
│   │   ├── Media/AudioSessionInterop.cs   # Core Audio 会话枚举，补上没 SMTC 的播放器
│   │   ├── Wallpaper/BingWallpaperService.cs
│   │   └── Host/SystemServices.cs         # 空闲检测 / 开机自启 / 提示音
│   ├── Rest.App/                  # WPF 界面（WPF 工程只能在 Windows 上跑，但能在 macOS 上编）
│   │   ├── App.xaml.cs            # 对应 AppDelegate.swift
│   │   ├── BreakCoordinator.cs    # 对应 BreakCoordinator.swift
│   │   ├── TrayIconHost.cs        # 对应 StatusBarController.swift
│   │   └── Views/                 # BreakView / SettingsView / OverlayManager
│   └── Resources/Rest.ico         # 由 AppIcon.icns 转出来的 16/32/128/256 图标
└── tests/Rest.Core.Tests/         # 节奏模型契约测试
```

## 构建

要求：Windows 10 1809+ / Windows 11，.NET 8 SDK。

> 装 SDK 时注意：若系统开着 WinINET 代理（`127.0.0.1:7890` 之类），`dotnet-install.ps1`
> 会走代理并可能长时间卡在下载阶段。用 `curl.exe -L --noproxy '*'` 直接下 zip 再
> `Expand-Archive` 最稳妥。

```powershell
cd windows
.\build.ps1                                    # Debug 构建到 dist/win-x64
.\build.ps1 -Configuration Release -Test -Zip  # 跑测试 + 出 Release 便携包
.\build.ps1 -Configuration Release -Zip -Msix  # 再额外打一个商店用的 msix
.\build.ps1 -SelfTest                          # 构建后跑一次无界面自检
```

产物（版本号取自仓库根的 `VERSION`，也可以用 `-Version` 覆盖）：

| 文件 | 说明 |
| --- | --- |
| `dist/win-x64/` | self-contained 发布目录（自带 .NET 运行时，约 70 MB） |
| `dist/Rest-<版本>-win-x64-portable.zip` | 免安装包，解压即用；GitHub Release 上的 Windows 产物只有这一个 |
| `dist/Rest-<版本>-x64.msix` | 商店上传包（未签名，认证时由微软重签）；需要 `-Msix`，平时 CI 不产 |

签名相关的两个开关（CI 用，本地一般用不到）：

| 开关 | 作用 |
| --- | --- |
| `-NoPublish` | 跳过 `dotnet publish`，复用现有 `dist/win-x64`（送签回填后重新打包时用） |
| `-NoSign` | 跳过本地 `signtool`（签名交给远程服务时用） |

远程签名的顺序见下面「签名通道」一节。

也可以直接用 SDK 命令：

```powershell
dotnet test tests/Rest.Core.Tests/Rest.Core.Tests.csproj
dotnet publish src/Rest.App/Rest.App.csproj -c Release -r win-x64 --self-contained -o dist/win-x64
```

**交叉编译**：`Rest.Core` 和 `Rest.Platform.Windows` 在 macOS / Linux 上也能 `dotnet build`
（前者纯 .NET，后者只用到 WinRT 投影和 P/Invoke 声明）。`Rest.App` 需要
`-p:EnableWindowsTargeting=true` 才能在 macOS 上编译，产物可以正常在 Windows 上运行。

## 为什么不再有安装器

以前有一套 Inno Setup 安装器（`installer/Rest.iss`），1.1.2 之后删掉了。理由：

- **它和商店版功能完全重叠，却拿不到商店版的签名**。本机（SAC=Enforce）实测：未签名的
  `setup.exe` 直接报「应用程序控制策略已阻止此文件」，连向导都出不来。拦的是 PE 加载，
  和有没有安装器无关。
- 对用户来说那是最差的一条下载路径：先遇 SmartScreen，再安装，然后被系统拦住。
- 卸载器还得单独签一遍（Inno 的 `unins000.exe` 是复制 setup 再改写出来的，不继承签名），
  否则开了 SAC 的机器**装得上、卸不掉**。这是一整套只能伺候一个注定被拦的产物的维护成本。

现在 Windows 侧的出口只有两个：**微软商店**（主路径，微软重签）和 **portable.zip**
（免安装，解压即用，删除目录即卸载）。商店版也可以直接用 winget 装：

```powershell
winget install --id 9MXWWBFL9LW8 --source msstore
```

## 在 Windows 上运行的前提：Smart App Control

Win11 的智能应用控制（SAC）在强制模式下只放行两类程序：

1. 微软的应用智能服务能预测为安全的应用；
2. 用**微软受信任根计划内的 CA** 签发的证书签名的应用——哪怕它毫无下载量、服务从没见过它。

不满足就拦在**镜像加载**层（CodeIntegrity 事件 3077/3033），表现是双击毫无反应、不弹任何错误框：

```
\'Rest.exe\' was blocked by your organization\'s Device Guard policy.
```

因此：

- **自签名证书没用**。本机实测：自签证书签完 `Get-AuthenticodeSignature` 是 `UnknownError`
  （自签根不在受信列表里），运行时直接被「应用程序控制策略已阻止此文件」拦掉。
  就算把自签根装进本机「受信任的根」也不行——它不在微软受信任根计划里，SAC 不认。
- `--self-test` / `--render` 一起被拦，headless 救不了。
- **这和 SmartScreen 不是一回事**：SmartScreen 看下载量，OV 证书也要先攒信誉；SAC 只看证书链，
  签一次就过。这是选方案的关键——不需要「慢慢养信誉」。

三种处理方式：

| 方式 | 代价 |
| --- | --- |
| 关掉 SAC（安全中心 → 应用和浏览器控制 → 智能应用控制） | **关掉后只能重装/重置系统才能再开**，微软明确如此，不该让用户这么干 |
| 用受信任 CA 签发的证书签名 | 对外分发唯一正规的解法，见下 |
| 换没开 SAC 的机器 / 虚拟机 | 只够开发自测，解决不了用户侧 |

### 签名通道

两条，配哪条用哪条；都没配就发未签名包（CI 照样能过，只是用户侧还会被拦）。

**A. SignPath Foundation（开源项目免费）**

证书由 Sectigo 签发（受信任根计划成员），主体写 `SignPath Foundation`，私钥存对方 HSM，
本地和 CI 都不接触私钥。代价：只能在 GitHub 托管 runner 上构建、每次签名人工批准、发布者显示为基金会。

`.github/workflows/build.yml` 的 windows job 已按这个模型拆好：

```
发布主程序（未签名）
  → Rest.exe 送签 → 回填
  → 打包便携包 → 断言签名必须 Valid → 解压 + 自检冒烟
```

审核通过后要配：

| 类型 | 名字 | 说明 |
| --- | --- | --- |
| variable | `SIGNPATH_ORGANIZATION_ID` | 组织 ID |
| variable | `SIGNPATH_PROJECT_SLUG` | 项目 slug；**不配则所有签名步骤自动跳过** |
| variable | `SIGNPATH_POLICY_SLUG` | 签名策略 slug，例如 `release-signing` |
| secret | `SIGNPATH_API_TOKEN` | submitter 角色的 API token |

artifact configuration 用仓库里的 `.signpath/artifact-configurations/app.xml`（slug `app`），
内容还要同步粘到 SignPath 项目里。给审核看的签名策略页是仓库根的 `CODE-SIGNING-POLICY.md`。

> 首次申请已以「公开可见度不足」被拒，四个值目前都没配，CI 里这些步骤整体跳过。

**B. 自己的证书（PFX）**

| secret | 内容 |
| --- | --- |
| `WINDOWS_SIGN_PFX_BASE64` | 代码签名证书（.pfx）的 base64；为空就跳过签名 |
| `WINDOWS_SIGN_PFX_PASS` | pfx 密码 |

配了就用 `signtool` 以 SHA256 + DigiCert 时间戳签 `Rest.exe`，签失败直接让构建红掉，
不会悄悄发一个没签的包。

### 开发自测的临时绕过：用 dotnet 宿主加载

SAC 拦的是**镜像加载**这一步——被地图加载的是 `Rest.exe` 这个 apphost；托管程序集走 CLR
自己的加载器，不过这道检查。所以「框架依赖 + `dotnet Rest.dll`」在开着 SAC 的机器上能正常跑：

```powershell
dotnet publish src/Rest.App/Rest.App.csproj -c Release `
  -f net8.0-windows10.0.19041.0 --no-self-contained -o dist/fx
dotnet dist/fx/Rest.dll              # 正常启动（托盘 + 计时）
dotnet dist/fx/Rest.dll --self-test  # 自检
dotnet dist/fx/Rest.dll --render C:\temp\break.png
```

真机实测（Win11 26300、SAC=Enforce）：`Rest.exe` 直接双击/命令行都是 `Permission denied`，
事件日志 3077/3118 记一次拦截；同目录换成 `dotnet Rest.dll` 五项自检全过、托盘和遮罩都正常。

**这只够自己调试**：用户机器上没有 .NET 运行时，也不会敲命令，对外分发仍然必须走签名。

## 调试参数（对齐 macOS 版的同名参数）

| 参数 | 作用 |
| --- | --- |
| `--preview` | 启动 0.8 秒后弹一次休息界面 |
| `--render <路径>` | 把休息界面离屏渲染成 PNG（2560×1440），**不需要桌面会话** |
| `--render-settings <路径>` | 渲染设置界面 PNG |
| `--dump-media` | 打印当前所有音频源及其可控性 |
| `--test-pause [关键字]` | 对匹配的音频源执行一次暂停→恢复，验证通道 |
| `--self-test` | 无界面自检：设置读写 / 节奏模型 / 音频枚举 / 壁纸 / 显示器，失败返回 1 |
| `--verbose` | 打印节奏与倒计时日志 |

`--self-test` 和 `--render` 是为远程调试准备的：看不到桌面也能判断"跑没跑起来、界面长什么样"，
日志同时写到 `%TEMP%\rest-debug.log`。

但**通过 SSH 登录跑不起 GUI 进程**：Windows OpenSSH 的会话落在 Session 0（服务会话），
没有交互桌面——实测连 `notepad` 都起不来，WPF 窗口自然也没有。要在无人值守的情况下验证界面，
需要用计划任务把进程投到已登录用户的会话（`/it` 表示"仅用户登录时运行"，**未实测**）：

```powershell
schtasks /create /tn RestSelfTest /tr "C:\...\Rest.exe --self-test" /sc once /st 23:59 /ru <用户名> /it /f
schtasks /run /tn RestSelfTest
```

## 行为对齐清单

已经按 macOS 版逐条实现的：

- [x] 节奏模型：每段工作 = 小憩间隔；`breakNumber % slots == 0` 时来长休息
- [x] 跳过不占槽位；推迟会把槽位还回去，N 分钟后再来同一种
- [x] 长休息结束后计数归零
- [x] 只开一种休息时退化成纯时间间隔（只开休息 → 一段工作 = 一个完整周期）
- [x] 严格模式按类型分别生效，禁用对应的跳过 / 延后按钮和菜单项
- [x] 两种「结束行为」：直接进入下一轮 / 停留等按钮 / 透明遮罩 + 任意操作（800ms 宽限期）
- [x] 多屏遮罩（可只遮主屏）；分辨率变化 / 插拔屏幕时整块重铺，200ms 防抖
- [x] 人不在电脑前（>120s 无输入）跳过本次休息，预览模式不受此限
- [x] 必应每日壁纸：8 天窗口轮换、按 id 缓存、预取下一张、超过 24 张清理
- [x] 音频源列表：每 5 秒刷新，中途开新视频也能列出来；单行暂停 / 恢复、全部暂停
- [x] 休息结束按设置恢复播放；用户自己播起来了就不插手
- [x] 托盘菜单状态文案（下次小憩/休息、N 次小憩后、严格模式提示）
- [x] 提示音、开机自启

## 已知差异（有意为之）

1. **字体与字距**：macOS 用 `.system(size:weight:design:.rounded)` 且对标题做了 `tracking(8)`；
   WPF 没有字距属性，标题用 14pt 粗体近似（差一点点疏朗感）。
2. **遮罩不用分层透明窗口**：`AllowsTransparency=false` 走普通窗口，4K 壁纸性能好得多；
   代价是「透明遮罩」模式改为「隐藏窗口 + 低层钩子」，视觉结果一致。
3. **图标来源**：macOS 用 `NSWorkspace` 拿应用图标；Windows 用
   `Icon.ExtractAssociatedIcon(进程主模块)`，权限受限的进程拿不到图标，界面退回首字母。
4. **设置界面**：原生 WPF 控件（自绘开关 / 步进器），不是 SwiftUI Form 的观感，
   分组和文案保持一致。
5. **权限**：Windows 版**不需要任何授权**（没有辅助功能 / 自动化概念）。

## 真机验证记录

环境：Windows 11 26300 / x64，双 4K 屏（主屏 3840×2160 @150%，副屏 3840×2160 @200%，副屏在主屏左侧）。

已验证：

- [x] 启动、托盘、单实例互斥（第二个实例打印「Rest 已在运行」后退出，退出码 0）
- [x] 双屏混合 DPI：两块遮罩窗口的物理矩形分别是 `(0,0,3840×2160)` 与 `(-3840,0,3840×2160)`，
      各自铺满、内容水平居中（实测偏差 ≤1px），200% 屏上的界面比 150% 屏大约 1.33 倍，符合 DPI 缩放
- [x] 必应每日壁纸：显示、右下角版权文案、8 天轮换的图片缓存都正常
- [x] `--self-test` 五项全过；`Rest.Core.Tests` 22 个用例全绿
- [x] `--render` / `--render-settings` 离屏渲染正常，可用于没有桌面的远程排查
- [x] **修掉一个首次打开设置窗口必崩的 bug**：`SettingsView.xaml` 里 `Run.Text` 绑定
      `LongCycleMinutes` 时没写 `Mode=OneWay`，而 `Run.Text` 默认 TwoWay、该属性是只读计算属性，
      WPF 在首次布局时抛 `InvalidOperationException`（真机上表现为设置窗口闪一下就没了）

还没验证：

- 全屏应用、独占全屏游戏之上能否覆盖
- SMTC 对各家播放器的实际可控性（Chrome / Edge / Spotify / QQ 音乐 / 网易云 / PotPlayer）
- 托盘图标在 Win11 的溢出区表现
- 壁纸在 4K 屏上的加载耗时（4K 图在双屏上都加载正常，耗时可接受）
