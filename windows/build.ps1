<#
.SYNOPSIS
    Rest 的 Windows 构建脚本（对应 macOS 的 macos/build.sh）。

.DESCRIPTION
    需要在装了 .NET 8 SDK 的 Windows 上运行。参数：
      -Configuration Release   默认 Debug
      -Test                    先跑核心逻辑单元测试
      -Zip                     打出 dist/Rest-<版本>-win-x64-portable.zip（免安装）
      -Msix                    打出 dist/Rest-<版本>-x64.msix（应用商店用，未签名）
      -SelfTest                构建后跑一次无界面自检（会打印到当前控制台）
      -Preview                 构建后直接启动并弹一次休息界面
      -Version 1.2.3           覆盖版本号；默认读仓库根的 VERSION 文件
      -NoPublish               跳过 dotnet publish，复用现有 dist/win-x64
      -NoSign                  跳过本地 signtool 签名（签名交给 CI 的远程服务时用）

.EXAMPLE
    .\build.ps1 -Configuration Release -Test -Zip

.EXAMPLE
    # CI 里的"远程签名"流程（本地没有证书）：先发布不签名，签完回填再收 zip
    .\build.ps1 -Configuration Release -NoSign -Test
    #   → 把 dist\win-x64\Rest.exe 交给签名服务，回填
    .\build.ps1 -NoPublish -NoSign -Zip

.NOTES
    Windows 侧对外分发走微软商店（MSIX 由微软重签），不再产出安装器；
    GitHub Release 只留免安装的 portable.zip 作为兜底。
#>
param(
    [ValidateSet('Debug', 'Release')]
    [string]$Configuration = 'Debug',
    [switch]$Test,
    [switch]$Zip,
    [switch]$Msix,
    [switch]$SelfTest,
    [switch]$Preview,
    [switch]$NoPublish,
    [switch]$NoSign,
    [string]$Version = '',

    # MSIX 包身份。留空 = 用 packaging/msix/store-identity.json 里的商店身份；
    # 传值则覆盖（换账号、或者想打一个本地自检用的哑身份时）。
    [string]$MsixIdentityName = '',
    [string]$MsixPublisher = '',
    [string]$MsixPublisherDisplayName = ''
)

$ErrorActionPreference = 'Stop'
# 日志里不要 Compress-Archive 的进度条（不加会一条条刷进度，CI 日志几万行）
$ProgressPreference = 'SilentlyContinue'
$root = $PSScriptRoot
$appProject = Join-Path $root 'src/Rest.App/Rest.App.csproj'
$testProject = Join-Path $root 'tests/Rest.Core.Tests/Rest.Core.Tests.csproj'
$outDir = Join-Path $root "dist/win-x64"

# 版本号只有一份：仓库根的 VERSION。CI 打 tag 时用 tag 名覆盖（v1.2.3）。
if (-not $Version) {
    $versionFile = Join-Path (Split-Path -Parent $root) 'VERSION'
    if (Test-Path $versionFile) { $Version = (Get-Content $versionFile -Raw).Trim() }
}
$Version = $Version -replace '^v', ''
if (-not $Version) { $Version = '0.0.0' }

Write-Host "== 环境 ==" -ForegroundColor Cyan
dotnet --version
Write-Host "版本号 $Version"

if ($Test) {
    Write-Host "== 单元测试（节奏模型）==" -ForegroundColor Cyan
    dotnet test $testProject -c $Configuration --nologo
    if ($LASTEXITCODE -ne 0) { throw "测试失败" }
}

$exe = Join-Path $outDir 'Rest.exe'

$distDir = Join-Path $root 'dist'
if (-not (Test-Path $distDir)) { New-Item -ItemType Directory -Path $distDir | Out-Null }

if ($NoPublish) {
    Write-Host "== 跳过发布，复用 $outDir ==" -ForegroundColor Cyan
    if (-not (Test-Path $exe)) { throw "-NoPublish 但 $exe 不存在，先跑一次不带 -NoPublish 的构建" }
}
else {
    Write-Host "== 发布 $Configuration / win-x64 ==" -ForegroundColor Cyan
    if (Test-Path $outDir) { Remove-Item $outDir -Recurse -Force }

    dotnet publish $appProject `
        -c $Configuration `
        -r win-x64 `
        --self-contained true `
        -p:PublishReadyToRun=false `
        -p:Version=$Version `
        -o $outDir

    if ($LASTEXITCODE -ne 0) { throw "发布失败" }

    if (-not (Test-Path $exe)) { throw "产物里没有 Rest.exe" }
}

Write-Host "产物：$exe" -ForegroundColor Green

# 有证书就签，没有就跳过。SmartScreen / 智能应用控制只认受信任的签名，
# 自签名和「不签」在陌生机器上是同一个结果，所以这里不做自签名兜底。
# -NoSign 用于签名交给远程服务（SignPath）的场景：本地不留私钥，签不了。
function Sign-Artifact([string]$Path) {
    if ($NoSign) { return }
    $pfx = $env:WINDOWS_SIGN_PFX_BASE64
    if (-not $pfx) { return }
    $signtool = (Get-Command signtool.exe -ErrorAction SilentlyContinue).Source
    if (-not $signtool) {
        # Windows SDK 装了就有，但不在 PATH 里
        $signtool = Get-ChildItem (Join-Path ${env:ProgramFiles(x86)} 'Windows Kits/10/bin') `
            -Filter signtool.exe -Recurse -ErrorAction SilentlyContinue |
            Where-Object FullName -like '*x64*' |
            Sort-Object FullName -Descending |
            Select-Object -First 1 -ExpandProperty FullName
    }
    if (-not $signtool) { throw "配了 WINDOWS_SIGN_PFX_BASE64 但找不到 signtool.exe（装 Windows SDK）" }

    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("rest-sign-" + [guid]::NewGuid() + ".pfx")
    try {
        [System.IO.File]::WriteAllBytes($tmp, [Convert]::FromBase64String($pfx))
        & $signtool sign /f $tmp /p $env:WINDOWS_SIGN_PFX_PASS `
            /fd SHA256 /tr http://timestamp.digicert.com /td SHA256 $Path
        if ($LASTEXITCODE -ne 0) { throw "签名失败：$Path" }
        Write-Host "已签名：$Path" -ForegroundColor Green
    }
    finally {
        Remove-Item $tmp -Force -ErrorAction SilentlyContinue
    }
}

Sign-Artifact $exe

# 便携包放在签名回填之后打：远程签名流程里 Rest.exe 是中途被替换成已签名版本的，
# zip 必须在最后一刻收，否则打进去的还是未签名的那份
if ($Zip) {
    $zipPath = Join-Path $distDir "Rest-$Version-win-x64-portable.zip"
    if (Test-Path $zipPath) { Remove-Item $zipPath -Force }

    # 用系统自带的 bsdtar（Win10 1809+ 的 System32\tar.exe），不用 Compress-Archive：
    # 后者在 PS 5.1 里每写一个文件就刷一行进度条，$ProgressPreference 压不住，
    # CI 日志会多出几万行；压这个 70 MB 目录也要慢好几倍（实测 5s vs 20s+）。
    $tar = Join-Path $env:SystemRoot 'System32\tar.exe'
    if (Test-Path $tar) {
        $prev = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            Push-Location $outDir
            & $tar -a -c -f $zipPath *
            $code = $LASTEXITCODE
        }
        finally {
            Pop-Location
            $ErrorActionPreference = $prev
        }
        if ($code -ne 0) { throw "打包失败（tar exit=$code）" }
    }
    else {
        Write-Host "没有 System32\tar.exe，退回 Compress-Archive" -ForegroundColor Yellow
        Compress-Archive -Path (Join-Path $outDir '*') -DestinationPath $zipPath
    }
    Write-Host "便携包：$zipPath（$([math]::Round((Get-Item $zipPath).Length / 1MB, 1)) MB）" -ForegroundColor Green
}

# MSIX 放在最后：它把 Rest.exe 打进去，必须等签名回填之后才能收包，
# 否则商店里的安装包内层 exe 还是未签名的那份
if ($Msix) {
    Write-Host "== 打 MSIX（应用商店）==" -ForegroundColor Cyan
    # 身份默认由 build-msix.ps1 从 packaging/msix/store-identity.json 读取；
    # 只有显式传值时才覆盖，避免这里的空默认把 JSON 里的真实身份冲掉。
    $msixArgs = @{
        SourceDir = $outDir
        OutFile   = (Join-Path $distDir "Rest-$Version-x64.msix")
        Version   = $Version
    }
    if ($MsixIdentityName)         { $msixArgs.IdentityName = $MsixIdentityName }
    if ($MsixPublisher)            { $msixArgs.Publisher = $MsixPublisher }
    if ($MsixPublisherDisplayName) { $msixArgs.PublisherDisplayName = $MsixPublisherDisplayName }

    & (Join-Path $root 'packaging/msix/build-msix.ps1') @msixArgs
    if ($LASTEXITCODE -ne 0) { throw "MSIX 打包失败" }
}

if ($SelfTest) {
    Write-Host "== 自检 ==" -ForegroundColor Cyan
    # Rest.exe 是 GUI 子系统程序，& 调用不会等它结束，必须取 Process 的退出码
    $p = Start-Process -FilePath $exe -ArgumentList '--self-test' -Wait -PassThru -NoNewWindow
    Write-Host "自检退出码：$($p.ExitCode)"
    if ($p.ExitCode -ne 0) { throw "自检失败" }
}

if ($Preview) {
    Start-Process $exe -ArgumentList '--preview'
}
