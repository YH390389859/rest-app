# Rest

[![build](https://github.com/YH390389859/rest-app/actions/workflows/build.yml/badge.svg)](https://github.com/YH390389859/rest-app/actions/workflows/build.yml)

休息提醒工具，两个平台各自原生实现：

- **macOS**：Swift + AppKit/SwiftUI，菜单栏应用
- **Windows**：C# / .NET 8 + WPF，托盘应用

参考 [Stretchly](https://github.com/hovancik/stretchly) 的节奏思路，针对三个痛点做了重做：全屏看视频时能在休息遮罩里暂停播放、休息界面接必应每日 4K 壁纸并跨屏覆盖、倒计时结束后按「自动 / 等按钮 / 任意键鼠动作」三种策略收尾。

**节奏模型的语义只有一份**：`macos/Sources/Rest/Scheduler.swift` 与 `windows/src/Rest.Core/BreakPlanner.cs` 逐条对齐，由 Windows 侧 22 个节奏模型用例锁住行为（提示语轮换另有 6 条）。UI 与媒体控制层按平台各写一套——macOS 靠 CoreAudio + MediaRemote，Windows 靠 SMTC + Core Audio 会话。

## 下载

### Windows

**从微软商店安装**，这也是唯一能绕开「未签名」全部麻烦的方式：

[![Microsoft Store](https://img.shields.io/badge/Microsoft_Store-Rest_Break_Reminder-0067b8?logo=microsoft&logoColor=white)](https://apps.microsoft.com/detail/9MXWWBFL9LW8)

> <https://apps.microsoft.com/detail/9MXWWBFL9LW8>

商店包由微软在认证通过后重新签名，安装时不会弹 SmartScreen，开了智能应用控制（SAC）的机器也能正常跑，更新随商店自动推送。

### macOS，以及 Windows 的免安装版

到 [Releases](https://github.com/YH390389859/rest-app/releases/latest) 取最新版本（`<版本>` 即仓库根 `VERSION` 的内容）：

| 平台 | 文件 | 说明 |
| --- | --- | --- |
| macOS | `Rest-<版本>.dmg` | 拖进「应用程序」即可 |
| macOS | `Rest-<版本>.zip` | 便携包 |
| Windows | `Rest-<版本>-win-x64-portable.zip` | 免安装，解压即用；**未签名** |
| Windows | `Rest-<版本>-win-x64-setup.exe` | 安装器，按用户安装、不弹 UAC；**未签名** |

要求：macOS 14+；商店版 Windows 10 2004（19041）+ / 11（x64），GitHub 的免安装包 Windows 10 1809+。

> **macOS** 目前是自签名证书，第一次打开要在「隐私与安全性」里点「仍要打开」。
>
> **Windows 的 GitHub 包未签名**：会弹 SmartScreen（点「更多信息 → 仍要运行」），
> 开了智能应用控制（SAC）的 Win11 会直接拦掉，连安装器也一样。
> 这就是为什么 Windows 侧推荐走商店——见下面「签名现状」。

## 仓库结构

```
rest-app/
├── VERSION                     # 唯一版本号来源，两个平台构建时都读它
├── LICENSE                     # MIT
├── CODE-SIGNING-POLICY.md      # 签名规则（也是申请免费签名服务要交的材料）
├── PRIVACY.md                  # 隐私政策（商店提交必填）
├── macos/                      # Swift Package + 打包脚本
│   ├── Package.swift
│   ├── Sources/Rest/           # 19 个 Swift 文件
│   ├── Resources/              # Info.plist / AppIcon.icns
│   ├── tools/                  # 图标生成 / 自签名证书 / DMG 打包
│   ├── build.sh                # 编译 + 签名 + 可选 --dmg / --install
│   └── README.md               # macOS 侧技术细节
├── windows/                    # .NET 解决方案
│   ├── Rest.sln
│   ├── src/Rest.Core/          # 纯 .NET：节奏模型、设置、存储
│   ├── src/Rest.Platform.Windows/  # SMTC / 音频会话 / 壁纸 / 系统集成
│   ├── src/Rest.App/           # WPF 界面
│   ├── tests/Rest.Core.Tests/  # 28 个单元测试（节奏模型 + 提示语轮换）
│   ├── installer/Rest.iss      # Inno Setup 安装器
│   ├── build.ps1               # 编译 + 测试 + 便携包 + 安装器（含两遍签名流程）
│   └── README.md               # Windows 侧技术细节
├── .signpath/                  # 远程签名用的 artifact configuration
└── .github/workflows/build.yml # 一条流水线出两个平台的包
```

两个平台目录完全平行，谁都不寄生在谁里面：根目录没有任何 Swift 或 .NET 工程文件，
`git clone` 之后想构建哪个平台就进哪个目录。

## 构建

macOS（在 `macos/` 下）：

```bash
./build.sh                          # 产出 build/Rest.app
./build.sh release --dmg            # 顺带打 dist/Rest-<版本>.dmg
UNIVERSAL=1 ./build.sh release      # 通用二进制（arm64 + x86_64）
```

Windows（在 `windows/` 下，需要 .NET 8 SDK；打安装器还要 Inno Setup 6）：

```powershell
winget install JRSoftware.InnoSetup
.\build.ps1 -Configuration Release -Test -Zip -Installer
```

版本号不用手改代码：两个脚本默认读仓库根的 `VERSION`，也可以临时用 `VERSION=v1.2.3 ./build.sh` 或 `-Version 1.2.3` 覆盖。

## 发版

1. 改 `VERSION`（比如 `1.1.1`），提交；
2. 打 tag：`git tag -a v1.1.1 -m "..."`；
3. `git push origin main --follow-tags`。

CI（`.github/workflows/build.yml`）的三个 job：

- `version`：读 `VERSION`，**断言 tag 名与它一致**，不一致直接失败；
- `macos` / `windows`：并行构建，各自上传 artifact；
- `release`：只在 tag 上跑，等两个平台都成功，才把 4 个包挂到同一个 Release。

推到 `main` 或开 PR 时也会两边都构建（产物作为 artifact 留 30 天），只是不发 Release——这样任何一次改动都能拿到两个平台的包来验，不用先打 tag。

**商店包是另一条线**，CI 不负责：本地 `build.ps1 -Msix` 产出 MSIX，再到 Partner Center 上传、提交认证。同一时间只能有一个进行中的提交，所以新版本要等上一版出结果。逐项填法见
[windows/packaging/msix/STORE-SUBMISSION.md](windows/packaging/msix/STORE-SUBMISSION.md)。

## 签名现状

| 平台 | 现在 | 用户侧表现 |
| --- | --- | --- |
| macOS | 本地自签名证书（CI 用 `SIGNING_P12` secret，没有则 ad-hoc） | 首次打开需在「隐私与安全性」放行；TCC 授权不再随编译失效 |
| Windows（商店） | **微软商店分发，MSIX 由微软在认证通过后重新签名** | 无任何提示，随商店自动更新 |
| Windows（GitHub 包） | 未签名 | SmartScreen 提示；SAC 开启时直接拦截，安装器也一样 |

SAC（智能应用控制）拦的是 PE 镜像加载，和有没有安装器无关：实测在 SAC=Enforce 的机器上运行未签名的
`setup.exe` 会直接报「应用程序控制策略已阻止此文件」。所以「做个安装器」只解决了安装体验，没解决拦截。

结论是绕开证书——走**微软商店**，包由微软重签。这条路已经走通：个人开发者账号零注册费，提交 MSIX
后微软用自己的证书签名，SAC 对商店分发的应用放行。代价是应用要转成打包身份（自启改 `StartupTask`）、
过认证，改版也要重新审核。打包脚本见 [windows/packaging/msix](windows/packaging/msix/README.md)。

SignPath Foundation 的免费签名申请过一次，被以「公开可见度不足」为由拒绝（该项目 0 star），
等仓库有真实用户量后可以再交一次；「卸载器同样要签，否则能装不能卸」这条坑见
[windows/README.md](windows/README.md#签名通道)。

签名策略（提供给签名服务的说明）：[CODE-SIGNING-POLICY.md](CODE-SIGNING-POLICY.md)。
隐私政策（应用不收集任何数据）：[PRIVACY.md](PRIVACY.md)。

### Code signing

Windows 版通过 **Microsoft Store** 分发：包由微软在认证通过后重新签名，用户看到的发布者为
Microsoft Store。GitHub Releases 上的 Windows 包仍然未签名，只作为无法使用商店时的备用，
构建仍只由 GitHub 托管的 runner 从本仓库对应 tag 的提交产出。

> Windows builds are distributed through the Microsoft Store, where packages are
> re-signed by Microsoft after certification. The unsigned binaries on GitHub
> Releases are a fallback only; builds are produced only by GitHub-hosted runners
> from this repository.

不收集任何用户数据；唯一的对外请求是下载必应每日壁纸图片，不上传任何信息。


## 更多

- macOS 实现细节（媒体控制三级降级、壁纸缓存、遮罩窗口行为）：[macos/README.md](macos/README.md)
- Windows 实现细节（API 映射、调试参数、已知差异、真机验证记录）：[windows/README.md](windows/README.md)
