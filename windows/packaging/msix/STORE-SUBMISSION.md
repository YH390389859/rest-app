# 商店提交（Submission 1）逐项填写清单

产品：**Rest Break Reminder** ｜ Store ID `9MXWWBFL9LW8` ｜ 类型 MSIX 或 PWA 应用
提交页：Partner Center → 应用和游戏 → Rest Break Reminder → 「提交产品」

> 六个部分都显示「未启动」，填完一个会自动存草稿。中途关掉不会丢。

---

## 1. 包（先做这个）

点「包」→ 拖入或选择文件：

```
C:\Users\nullecho\Desktop\projects\rest-app\windows\dist\Rest-1.1.0-x64.msix
```

包内身份已经是 `NullEcho.RestBreakReminder` / `CN=DAE1BB74-3399-41C0-87BF-768167048600`，
PFN 为 `NullEcho.RestBreakReminder_qkjzwhcdx9e8e`，与产品标识一致。

上传后被拒时，对照这三条（都是已经被拒过一次的真实错误）：

| 报错 | 原因 | 修法 |
|---|---|---|
| 无效的软件包系列名称 / 发布者名称 | Publisher 抄错（如 `DAE1BB74` 写成 `DAE18B74`） | 从「产品标识」页复制，重打包 |
| 使用了你未保留的显示名称 | `DisplayName` 填了短名 `Rest` | 必须等于 `Rest Break Reminder` |
| 版本号已存在或过低 | 同版本号重复上传 | 递增版本号后重打 |

---

## 2. 定价和可用性

- 市场：**所有市场**（默认全选）
- 定价：**免费**
- 首次发布不设促销、不做限定发布
- 组织许可 / 批量许可：不勾（个人免费工具，不需要）

---

## 3. 属性

| 字段 | 填什么 |
|---|---|
| 类别 | **生产效率**（Productivity） |
| 子类别 | 若有，选「个人效率」或留空 |
| 系统要求 | `Windows 10 版本 2004 (build 19041) 或更高；x64` |
| 支持的联系方式 | `https://github.com/YH390389859/rest-app/issues` |
| 隐私政策 URL | `https://github.com/YH390389859/rest-app/blob/main/PRIVACY.md` |
| 应用网站 | `https://github.com/YH390389859/rest-app` |
| 版权信息 | `Copyright (c) 2026 YH390389859` |
| 许可证条款 | 可留空（MIT 在仓库里） |
| 桌面应用附加字段 | 「使用托管或非托管代码」→ 非托管/桌面包，按默认 |

---

## 4. 年龄分级（IARC 问卷）

全部按实际情况选「否」：

- 暴力、血腥、恐怖 → 否
- 性内容、裸露 → 否
- 脏话、药物、酒精、烟草、赌博 → 否
- 用户生成内容、社交功能、位置共享 → 否（应用没有任何社交或联网上传功能）
- 是否收集个人数据 → **否**

预期结果：3+ 或全年龄。若问卷问「是否允许用户在线交互」，答否。

---

## 5. Store 一览

**描述（英文，可直接粘贴）：**

```
Rest is a break reminder that actually stops you from forgetting to look away.

At an interval you choose, it pauses whatever media is playing — a video, a
podcast, a music track — covers every display with a calm countdown overlay,
and resumes playback the moment the break ends. The backdrop is Bing's daily
wallpaper, so the screen you stare at during the break is not the same window
you were working in.

It knows about your hardware. On a multi-monitor setup with mixed scaling
(150% next to 200%), each display gets its own correctly sized overlay instead
of one stretched image. Long breaks are scheduled separately from short ones,
so a 5-minute pause every 25 minutes does not have to be the same as the
20-minute one every two hours.

Everything happens locally. There is no account, no analytics, no telemetry,
and the only network request is downloading the wallpaper image. Preferences
are stored in a single file on your own device.

Media control works through the system APIs — MPNowPlayingInfoCenter on macOS
and System Media Transport Controls on Windows — so any player that reports to
the system (browsers, VLC, Spotify, Apple Music, most video apps) can be paused
and resumed. Players that do not report to the system are left alone.
```

**描述（中文，添加 zh-CN 语言后粘贴）：**

```
Rest 是一个真正能让你记得抬头的休息提醒。

按你设定的间隔，它会暂停正在播放的视频、播客或音乐，用一层柔和的倒计时
遮罩铺满所有显示器，休息结束的那一刻再把播放恢复。遮罩背景取自必应每日
壁纸——休息时看到的不再是你刚才一直盯着的那扇窗口。

它认识你的显示器。多屏且缩放比例不同（一边 150%、一边 200%）时，每块屏
各自铺一张尺寸正确的遮罩，而不是一张图被拉变形。长休息与短休息分开设置，
每 25 分钟休息 5 分钟，和每两小时休息 20 分钟可以同时存在。

所有处理都在本地完成：没有账号、没有统计、没有遥测，唯一的联网请求是下载
壁纸图片。设置存在你自己设备上的一个文件里。

媒体控制走系统接口（macOS 的 MPNowPlayingInfoCenter、Windows 的系统媒体
传输控件），凡是向系统报告播放状态的播放器（浏览器、VLC、Spotify、
Apple Music 以及多数视频应用）都能被暂停和恢复；不向系统报告的播放器不会被干扰。
```

**功能要点（最多 5 条，英文）：**

```
• One click to start; runs in the tray and stays out of the way
• Pauses and resumes the media that is actually playing, via system media APIs
• Per-monitor overlays that respect mixed DPI scaling on multi-monitor setups
• Separate short-break and long-break intervals
• Bing daily wallpaper as the break backdrop; nothing leaves your device
```

**截图**：`windows/dist/shots/break.png`（2560×1440）
**应用图标**：包里已带，商店会自动读取

---

## 6. 提交选项

### 为什么需要 `runFullTrust`（必填，英文）

上传时会出警告「The following restricted capabilities require approval」。这是**预期内的**，
不是错误：商店免费榜里绝大多数打包桌面应用都声明了它，没有它包根本装不上。
必须在下面这栏解释，认证人员据此审批。

```
Rest is a WPF desktop application packaged as MSIX. It declares runFullTrust
because a full-trust desktop process cannot run inside an app container, and the
three things this app does all require APIs that are unavailable there:

1. It reads and controls the system media session (System Media Transport
   Controls) so it can pause whatever is currently playing and resume it when
   the break ends. This is the core feature.
2. It creates borderless always-on-top windows on every monitor with
   per-monitor DPI awareness, and uses GetLastInputInfo to detect that the user
   is away so it can skip a break instead of covering an empty desktop.
3. It registers a StartupTask so the user can choose to have it start at login.

The app does not download or execute code, does not install drivers or services,
does not request elevation (it installs per user under %LOCALAPPDATA%), and
writes only its own settings file inside its package data folder. It collects no
user data.
```

### 认证测试备注（Notes for certification，英文，务必填）

认证人员拿到的是一个中文界面、启动后只有托盘图标的程序。不写这段，很容易被判「打开后
看不到功能」。

```
No account or sign-in is required.

How to see the main feature immediately:
1. Launch the app. On first run a Settings window opens automatically. If the app
   has already been configured, double-click the tray icon in the notification
   area to reopen it.
2. At the bottom of the Settings window, click the button labelled
   "预览休息界面" (Preview break). A countdown overlay appears within a second.
3. The overlay has a "跳过" (Skip) button that dismisses it early, and a
   "延后 N 分钟" (Postpone) button that postpones the break.

Things worth knowing while testing:
- The user interface is in Simplified Chinese only. The two buttons above are the
  only ones needed to evaluate the app.
- When no media is playing there is nothing to pause and the break runs normally.
  To observe pause/resume, start a video in a browser or a media player first,
  then trigger the preview.
- The only network request is downloading the daily wallpaper image from
  bing.com. When offline the overlay falls back to a plain backdrop and
  everything else behaves the same.
- The overlay is borderless and topmost by design; it is supposed to cover the
  desktop for the duration of the break. That is not a modal error state.
- Launch at login is off by default and can only be enabled by the user from
  inside the app.
```

### 其他

- 认证测试账号：**不需要**（应用无需登录）

---

## 提交之后

1. 状态变成「认证中」，通常 **1–3 个工作日**
2. 通过后点「发布」，商店才会真正上架（认证通过 ≠ 已上架）
3. 认证失败会给出具体条目，按条目改完重新提交即可，不影响下次

### 如果 `runFullTrust` 被拒

报告里会写明理由（常见是"未说明用途"或"说明与实际行为不符"）。处理顺序：

1. **不要删掉这个能力** —— 删了包能通过校验但装上打不开，等于白做
2. 按报告指出的点补充说明后重新提交，说明要落到具体 API 和具体用户可见行为上，
   而不是"这是桌面应用所以需要"
3. 仍然被拒可以在 Partner Center 提支持工单申诉，附上这段说明和仓库链接

首次批准后，后续更新一般不需要再次申请，除非声明了新的受限能力。

### 语言一致性

应用界面目前**只有简体中文**，所以 Store 一览里主语言用 `zh-CN`，不要把英文页面做成
"看起来支持英文"的样子——描述与界面不符是认证常见驳回点。英文页面可以保留，但描述里
应说明界面语言。

## 版本号提醒

商店不允许同版本号重复上传，也不允许比已发布版本低。下次更新流程：

1. 改仓库根的 `VERSION`
2. 打 tag 推送，CI 出新包
3. 在 Partner Center 新建一次提交，上传新 msix
