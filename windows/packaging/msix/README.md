# MSIX（Microsoft Store 通道）

Windows 上有三条分发通路，这张目录只服务第三条：

| 通路 | 产物 | 谁签名 | 适用 |
|---|---|---|---|
| 便携 | `Rest-<版本>-win-x64-portable.zip` | 不签 | 不想装东西的用户 |
| 安装器 | `Rest-<版本>-win-x64-setup.exe` | 自己（SignPath / PFX） | GitHub 分发主路径 |
| **商店** | `Rest-<版本>-x64.msix` | **微软**（认证通过后重签） | 绕开 Smart App Control |

选商店路的唯一理由：SAC 强制模式下只放行「微软签名」或「受信任根 CA 签名」的程序，
而商店包由微软自己重签，不需要你买任何证书。代价是要转成打包应用、过认证。

## 用法

```powershell
# 出包（身份自动取自 store-identity.json）
.\build.ps1 -Configuration Release -NoSign -Msix

# 换账号 / 打一个哑身份自检时，命令行覆盖
.\build.ps1 -NoSign -Msix `
    -MsixIdentityName 'Someone Else.Rest' `
    -MsixPublisher 'CN=8B4C1F2A-...' `
    -MsixPublisherDisplayName 'Someone'
```

单独调用打包脚本（不再跑 dotnet publish）：

```powershell
.\packaging\msix\build-msix.ps1 -SourceDir ..\dist\win-x64 -OutFile ..\dist\Rest-x64.msix
```

`makeappx.exe` 优先用本机 Windows SDK；没装就从 NuGet 的
`Microsoft.Windows.SDK.BuildTools` 里取（脚本会自动还原），无需装整个 SDK。

## 包身份

`Identity Name` 和 `Publisher` 不是自己起的名字，是 Partner Center 分配的，值存在
[`store-identity.json`](store-identity.json)，出包时自动读取。当前产品：

| 项 | 值 |
|---|---|
| 商店名称 | `Rest Break Reminder`（`Rest` 已被占用） |
| Store ID | `9MXWWBFL9LW8` |
| Identity/Name | `NullEcho.RestBreakReminder` |
| Identity/Publisher | `CN=DAE1BB74-3399-41C0-87BF-768167048600` |
| PublisherDisplayName | `Null Echo` |
| Package Family Name | `NullEcho.RestBreakReminder_qkjzwhcdx9e8e` |

换账号或换产品时只改这一个 JSON，脚本不用动。

**这三个值必须从「产品标识」页复制，不要手打或从截图抄。** Publisher 里
`DAE1BB74` 和 `DAE18B74`、`41C0-87BF` 和 `41C0-67BF` 这种差别肉眼几乎看不出来，
但 PFN 后缀完全由它哈希得出，差一个字符就整包作废。为此 `build-msix.ps1` 会在打包前
自己算一遍 PFN（用商店声明的 `expectedPfn` 比对），不一致直接中止 —— 这样错误在本地
就被拦住，不用等上传后才被拒。

**显示名必须等于商店保留名**：`Package/Properties/DisplayName` 填 `Rest Break Reminder`。
这一项是商店的机械校验，填短名 `Rest` 会直接报「使用了你未保留的显示名称」，
与人工审核时是否构成"误导"无关。

**版本号**：MSIX 要求四段且末段必须为 0，脚本按 `VERSION` 加 `.0` 生成（`1.1.0` → `1.1.0.0`）。
每次提交新版本必须严格递增，同版本号不能重复上传。

## 打包身份下行为差异

| 能力 | 未打包（zip / setup） | 打包（msix） |
|---|---|---|
| 开机自启 | `HKCU\...\Run` | `StartupTask` 扩展，需用户确认 |
| 设置文件 | `%APPDATA%\Rest\settings.json` | 同上路径，但被重定向进包容器 |
| 卸载 | 卸载器 / 删目录 | 系统「应用和功能」 |
| 单实例 | 具名互斥体 | 同样可用 |

代码里靠 `PackageIdentity.IsPackaged` 分流，`AutostartService` 两条实现都保留了，
所以同一份二进制既能进商店，也能继续出便携包和安装器。

**自启有个硬限制**：`StartupTask` 声明为 `Enabled="false"`，首次由应用调用
`RequestEnableAsync` 让用户确认；如果用户之后在「任务管理器 → 启动」里禁用了它，
程序无权改回来，只能引导用户去「设置 → 应用 → 启动」手动开。

## 本地装不上是正常的

在 SAC 处于**强制**模式的机器上，未签名的 msix 会以 `0x80073CFF`
（`需要有 Windows 开发者许可证或启用旁加载`）失败——这是旁加载策略拦的，不是包写错了。

要在本机实测，只有这几种办法：

- 换一台没开 SAC 的干净虚拟机（推荐，也最接近商店用户环境）
- 临时打开开发者模式（`AllowDevelopmentWithoutDevLicense=1`，需要管理员）
- 等认证通过后从商店页面侧装

注意：即使在本机装上，SAC 仍可能拦打包内层的 `Rest.exe`，因为它是我们自己的
未签名二进制。商店包的最终行为只能以认证后的真机为准。

## 上架前检查清单

- [x] Partner Center 账号（个人账号零注册费，需身份证 + 自拍核验）
- [x] 预留名称（`Rest` 被占 → `Rest Break Reminder`），抄下三个 identity 字段
- [x] 隐私政策 URL —— [PRIVACY.md](../../../PRIVACY.md)
- [x] 商店截图 —— `dist/shots/break.png`（2560×1440）
- [ ] 年龄分级问卷
- [ ] 应用商店列表文案（描述、功能要点、系统要求）
- [ ] 提交后等认证（通常 1–3 个工作日）

## CI

默认不跑。打开仓库变量 `BUILD_MSIX=true` 后，`windows` job 会在便携包之后
出 msix 并上传为 `msix-store-package` 工件；该工件**不进** GitHub Release，
因为它是未签名包，用户从 Release 下载了也装不上，只有通过商店分发才有意义。

身份不需要再配置三个仓库变量——CI 直接读仓库里的 `store-identity.json`；
只有想用另一套身份时才设 `MSIX_IDENTITY_NAME` / `MSIX_PUBLISHER` / `MSIX_PUBLISHER_DISPLAY_NAME` 覆盖。
