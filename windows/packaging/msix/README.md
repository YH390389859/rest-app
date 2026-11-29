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
# 本地出包（占位身份，仅供打包自检）
.\build.ps1 -Configuration Release -NoSign -Msix

# 用真实身份出包（Partner Center 里拿到的值）
.\build.ps1 -NoSign -Msix `
    -MsixIdentityName '49123YH390389859.Rest' `
    -MsixPublisher 'CN=8B4C1F2A-...' `
    -MsixPublisherDisplayName 'yanghui'
```

单独调用打包脚本（不再跑 dotnet publish）：

```powershell
.\packaging\msix\build-msix.ps1 -SourceDir ..\dist\win-x64 -OutFile ..\dist\Rest-x64.msix
```

`makeappx.exe` 优先用本机 Windows SDK；没装就从 NuGet 的
`Microsoft.Windows.SDK.BuildTools` 里取（脚本会自动还原），无需装整个 SDK。

## 包身份必须换

`Identity Name` 和 `Publisher` 不是自己起的名字，是 Partner Center 分配的：

1. 在 Partner Center「应用和游戏」→ 新建产品 → 预留名称 `Rest`
2. 进入产品的「产品标识」（Product identity）页，抄下三样：
   - `Package/Identity/Name`（形如 `49123YH390389859.Rest`）
   - `Package/Identity/Publisher`（形如 `CN=8B4C…`，一长串）
   - `Package/Properties/PublisherDisplayName`
3. 用上面三个值重新出包，再上传 `.msix`

值对不上时上传会直接报 identity mismatch，不会进入人工审核。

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

- [ ] Partner Center 账号（个人账号零注册费，需身份证 + 自拍核验）
- [ ] 预留名称 `Rest`，抄下三个 identity 字段
- [ ] 隐私政策 URL（商店要求，应用不收集数据也要写清楚）
- [ ] 商店截图（至少 1 张 1366×768 以上）
- [ ] 年龄分级问卷
- [ ] `vars.BUILD_MSIX=true` + `MSIX_IDENTITY_NAME` / `MSIX_PUBLISHER` /
      `MSIX_PUBLISHER_DISPLAY_NAME` 三个仓库变量
- [ ] 提交后等认证（通常 1–3 个工作日）

## CI

默认不跑。打开仓库变量 `BUILD_MSIX=true` 后，`windows` job 会在便携包之后
出 msix 并上传为 `msix-store-package` 工件；该工件**不进** GitHub Release，
因为里面是占位身份、未签名，用户下载了也装不上。
