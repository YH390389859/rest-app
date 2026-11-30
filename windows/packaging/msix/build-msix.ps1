# Builds an MSIX package from an already-published folder (dist\win-x64).
#
#   .\build-msix.ps1                       # POC identity, for local validation only
#   .\build-msix.ps1 -IdentityName 49123YH390389859.Rest -Publisher "CN=..." -PublisherDisplayName "yanghui"
#
# The output is unsigned on purpose: Partner Center re-signs MSIX packages after
# certification, so no certificate is needed for the Store route.

param(
    [string]$SourceDir = (Join-Path $PSScriptRoot '..\..\dist\win-x64'),
    [string]$OutFile   = (Join-Path $PSScriptRoot '..\..\dist\Rest.msix'),
    [string]$StagingDir = (Join-Path $PSScriptRoot '..\..\dist\msix-stage'),

    # 1.1.2 -> 1.1.2.0 (MSIX wants four numeric parts)
    [string]$Version = '1.1.2',

    # Real values come from Partner Center > Product identity and live in
    # store-identity.json, so switching account means editing one JSON file.
    # Pass these explicitly to override (e.g. a throwaway POC identity).
    [string]$IdentityName = '',
    [string]$Publisher = '',
    [string]$PublisherDisplayName = '',

    # Package/Properties/DisplayName must match the reserved name character for
    # character, otherwise the upload is rejected with "uses the display name you
    # have not reserved". Defaults to reservedName from store-identity.json.
    [string]$DisplayName = ''
)

$ErrorActionPreference = 'Stop'

function Resolve-Tool([string]$Name) {
    # 1) Windows SDK installed on the machine (the case on GitHub-hosted runners)
    $kits = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\bin'
    if (Test-Path $kits) {
        $hit = Get-ChildItem $kits -Filter $Name -Recurse -ErrorAction SilentlyContinue |
               Where-Object { $_.FullName -match '\\x64\\' } |
               Sort-Object FullName |
               Select-Object -Last 1
        if ($hit) { return $hit.FullName }
    }

    # 2) Fallback: the same binaries ship inside Microsoft.Windows.SDK.BuildTools.
    #    Restoring a throwaway project is cheaper than installing the whole SDK.
    $cacheRoot = Join-Path $env:TEMP 'rest-msix-tools'
    $found = Get-ChildItem (Join-Path $env:USERPROFILE '.nuget\packages\microsoft.windows.sdk.buildtools') `
                 -Filter $Name -Recurse -ErrorAction SilentlyContinue |
             Where-Object { $_.FullName -match '\\x64\\' } |
             Select-Object -Last 1
    if ($found) { return $found.FullName }

    Write-Host "== 未找到 $Name，尝试通过 NuGet 还原 SDK.BuildTools ==" -ForegroundColor Yellow
    if (-not (Test-Path $cacheRoot)) { New-Item -ItemType Directory -Path $cacheRoot | Out-Null }
    $proj = Join-Path $cacheRoot 'tools.csproj'
    @"
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <TargetFramework>net8.0</TargetFramework>
    <EnableDefaultCompileItems>false</EnableDefaultCompileItems>
  </PropertyGroup>
  <ItemGroup>
    <PackageReference Include="Microsoft.Windows.SDK.BuildTools" Version="10.0.26100.1742" />
  </ItemGroup>
</Project>
"@ | Set-Content -Path $proj -Encoding UTF8

    dotnet restore $proj | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "还原 Microsoft.Windows.SDK.BuildTools 失败" }

    $found = Get-ChildItem (Join-Path $env:USERPROFILE '.nuget\packages\microsoft.windows.sdk.buildtools') `
                 -Filter $Name -Recurse -ErrorAction SilentlyContinue |
             Where-Object { $_.FullName -match '\\x64\\' } |
             Select-Object -Last 1
    if (-not $found) { throw "仍找不到 $Name" }
    return $found.FullName
}

# ---- 1. 校验输入 ----
# 身份默认取 store-identity.json：这三个值必须与 Partner Center「产品标识」逐字一致，
# 打错了上传阶段会直接拒（报 identity mismatch），所以不放在命令行里手工敲。
$identityFile = Join-Path $PSScriptRoot 'store-identity.json'
if (-not ($IdentityName -and $Publisher -and $PublisherDisplayName)) {
    if (-not (Test-Path $identityFile)) {
        throw "缺少 store-identity.json，也没有用参数指定身份。到 Partner Center「产品标识」页抄三个值。"
    }
    $ident = Get-Content $identityFile -Raw -Encoding UTF8 | ConvertFrom-Json
    if (-not $IdentityName)          { $IdentityName = $ident.identityName }
    if (-not $Publisher)             { $Publisher = $ident.publisher }
    if (-not $PublisherDisplayName)  { $PublisherDisplayName = $ident.publisherDisplayName }
    if (-not $DisplayName)           { $DisplayName = $ident.reservedName }
}
foreach ($pair in @(@('IdentityName', $IdentityName), @('Publisher', $Publisher), @('PublisherDisplayName', $PublisherDisplayName), @('DisplayName', $DisplayName))) {
    if ([string]::IsNullOrWhiteSpace($pair[1])) { throw "身份字段 $($pair[0]) 为空" }
}

# ---- 1b. 自检：Publisher 算出的 PFN 后缀必须与 Partner Center 声明的一致 ----
# PFN = <Name>_<base32(SHA256(Publisher 的 UTF-16LE 字节, 前 8 字节))>。
# 这个后缀对 Publisher 字符串极其敏感，差一个字符就完全不同；手工抄写极易出错，
# 而商店只在上传后才报错。所以这里在打包前先算一遍，把错误拦在本地。
function Get-PfnSuffix([string]$pub) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { $bytes = $sha.ComputeHash([System.Text.Encoding]::Unicode.GetBytes($pub)) } finally { $sha.Dispose() }
    $alphabet = '0123456789abcdefghjkmnpqrstvwxyz'
    $buf = 0; $bits = 0; $sb = New-Object System.Text.StringBuilder
    for ($i = 0; $i -lt 8; $i++) {
        $buf = ($buf -shl 8) -bor $bytes[$i]; $bits += 8
        while ($bits -ge 5) {
            [void]$sb.Append($alphabet[($buf -shr ($bits - 5)) -band 0x1F]); $bits -= 5
        }
    }
    if ($bits -gt 0) { [void]$sb.Append($alphabet[($buf -shl (5 - $bits)) -band 0x1F]) }
    return $sb.ToString()
}

$pfn = "$IdentityName`_$(Get-PfnSuffix $Publisher)"
if ($ident -and $ident.expectedPfn -and $pfn -ne $ident.expectedPfn) {
    throw @"
PFN 校验失败，整包作废：
  算出的 PFN : $pfn
  商店声明   : $($ident.expectedPfn)
Publisher 字符串与 Partner Center 不一致。请到「产品标识」页复制，不要手打。
当前 Publisher: $Publisher
"@
}
Write-Host "PFN 自检通过：$pfn" -ForegroundColor Green

$SourceDir = (Resolve-Path $SourceDir).Path
$exe = Join-Path $SourceDir 'Rest.exe'
if (-not (Test-Path $exe)) { throw "发布目录里没有 Rest.exe：$SourceDir（先跑 build.ps1）" }

$assets = Join-Path $PSScriptRoot 'Assets'
foreach ($a in @('StoreLogo.png', 'Square44x44Logo.png', 'Square150x150Logo.png')) {
    if (-not (Test-Path (Join-Path $assets $a))) { throw "缺少图标资源 $a，先跑 New-MsixAssets.ps1" }
}

# MSIX 版本必须是四段数字
$fourPart = "$Version.0"
if ($fourPart -notmatch '^\d+\.\d+\.\d+\.\d+$') { throw "版本号 '$fourPart' 不是四段数字" }

# ---- 2. 组装 staging ----
Write-Host "== 组装 staging ==" -ForegroundColor Cyan
$StagingDir = [System.IO.Path]::GetFullPath($StagingDir)
if ([System.IO.Directory]::Exists($StagingDir)) { [System.IO.Directory]::Delete($StagingDir, $true) }
New-Item -ItemType Directory -Path $StagingDir | Out-Null
Copy-Item (Join-Path $SourceDir '*') $StagingDir -Recurse -Force
Copy-Item $assets (Join-Path $StagingDir 'Assets') -Recurse -Force

$manifest = Get-Content (Join-Path $PSScriptRoot 'AppxManifest.xml') -Raw -Encoding UTF8
$manifest = $manifest.Replace('__IDENTITY_NAME__', $IdentityName).
                      Replace('__PUBLISHER__', $Publisher).
                      Replace('__PUBLISHER_DISPLAY_NAME__', $PublisherDisplayName).
                      Replace('__DISPLAY_NAME__', $DisplayName).
                      Replace('__VERSION__', $fourPart)
# 用 UTF8 无 BOM 写：清单首行是 XML 声明，带 BOM 会让部分校验器报错
[System.IO.File]::WriteAllText(
    (Join-Path $StagingDir 'AppxManifest.xml'),
    $manifest,
    (New-Object System.Text.UTF8Encoding($false)))

# .pdb 体积不小，商店包不需要。这里刻意不用 Remove-Item 管道写法：
# 有的环境会把 Remove-Item 换成「安全删除」包装函数，它不接管管道输入，
# 空管道会直接抛 "missing path operand"。.NET 的 File.Delete 没有这层不确定性。
Get-ChildItem $StagingDir -Filter *.pdb -Recurse -ErrorAction SilentlyContinue |
    ForEach-Object { try { [System.IO.File]::Delete($_.FullName) } catch { } }

$size = (Get-ChildItem $StagingDir -Recurse -File | Measure-Object Length -Sum).Sum
Write-Host ("   staging {0:N1} MB / {1} files" -f ($size / 1MB), (Get-ChildItem $StagingDir -Recurse -File).Count)

# ---- 3. 打包 ----
$makeappx = Resolve-Tool 'makeappx.exe'
Write-Host "== 打包（$([System.IO.Path]::GetFileName($makeappx))） ==" -ForegroundColor Cyan

if (Test-Path $OutFile) { [System.IO.File]::Delete($OutFile) }
& $makeappx pack /d $StagingDir /p $OutFile /o
if ($LASTEXITCODE -ne 0) { throw "makeappx 失败，退出码 $LASTEXITCODE" }

$msix = Get-Item $OutFile
Write-Host ("产物：{0}  {1:N1} MB" -f $msix.FullName, ($msix.Length / 1MB)) -ForegroundColor Green
Write-Host ""
Write-Host "身份：Name=$IdentityName"
Write-Host "      Publisher=$Publisher"
Write-Host "      PublisherDisplayName=$PublisherDisplayName  Version=$fourPart"
if ($ident -and $ident.storeId) { Write-Host "Store ID：$($ident.storeId)" }
Write-Host ""
Write-Host "包保持未签名。商店认证通过后会用自己的证书重签，提交时不需要任何本地证书。"
