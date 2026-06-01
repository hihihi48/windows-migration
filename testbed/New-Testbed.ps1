<#
.SYNOPSIS
    Windows Sandbox 테스트베드를 위한 sandbox.wsb 를 동적 생성하고 실행한다(호스트 실행).
.DESCRIPTION
    .wsb 의 MappedFolder 는 절대 호스트 경로만 허용하므로, 머신마다 다른 경로 문제를 피하기 위해
    이 스크립트가 현재 위치를 기준으로 .wsb 를 매번 생성한다.
    도구 폴더와 백업 번들을 읽기 전용으로 마운트하고, logon 시 bootstrap.ps1 을 자동 실행한다.
.PARAMETER BackupRoot
    마운트할 백업 번들 경로. 기본값은 testbed\_bundle.
.PARAMETER Launch
    생성 후 즉시 샌드박스를 실행할지 여부. 기본 $true.
.EXAMPLE
    powershell -ExecutionPolicy Bypass -File testbed\New-Testbed.ps1
.EXAMPLE
    powershell -ExecutionPolicy Bypass -File testbed\New-Testbed.ps1 -Launch:$false
#>
[CmdletBinding()]
param(
    [string]$BackupRoot,
    [bool]$Launch = $true
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$testbed = Split-Path -Parent $MyInvocation.MyCommand.Path
$repo    = Split-Path -Parent $testbed

if (-not $BackupRoot) { $BackupRoot = Join-Path $testbed '_bundle' }

# 절대경로로 정규화
$repo       = (Resolve-Path -LiteralPath $repo).Path
$BackupRoot = (Resolve-Path -LiteralPath $BackupRoot -ErrorAction SilentlyContinue).Path

# 사전 점검 1: 번들 존재 여부
if (-not $BackupRoot -or -not (Test-Path -LiteralPath $BackupRoot)) {
    Write-Host '[오류] 백업 번들을 찾을 수 없습니다.' -ForegroundColor Red
    Write-Host '       먼저 다음을 실행하세요:' -ForegroundColor Red
    Write-Host '       powershell -ExecutionPolicy Bypass -File testbed\seed-testdata.ps1' -ForegroundColor Yellow
    exit 1
}
$manifest = Join-Path $BackupRoot 'manifest.json'
if (-not (Test-Path -LiteralPath $manifest)) {
    Write-Host "[오류] manifest.json 이 없습니다: $manifest" -ForegroundColor Red
    Write-Host '       seed-testdata.ps1 로 번들을 다시 생성하세요.' -ForegroundColor Yellow
    exit 1
}

# 사전 점검 2: Windows Sandbox 기능 활성 여부
$feature = Get-WindowsOptionalFeature -Online -FeatureName 'Containers-DisposableClientVM' -ErrorAction SilentlyContinue
if (-not $feature -or $feature.State -ne 'Enabled') {
    Write-Host '[오류] Windows Sandbox 가 활성화되어 있지 않습니다.' -ForegroundColor Red
    Write-Host '       관리자 PowerShell 에서 아래 명령으로 활성화 후 재부팅하세요:' -ForegroundColor Yellow
    Write-Host '       Enable-WindowsOptionalFeature -FeatureName "Containers-DisposableClientVM" -All -Online' -ForegroundColor Yellow
    Write-Host '       (CPU 가상화가 BIOS/UEFI 에서 켜져 있어야 합니다.)' -ForegroundColor Gray
    exit 1
}

# sandbox.wsb 생성 (XML)
$wsbPath = Join-Path $testbed 'sandbox.wsb'
$logon = '& C:\tool\testbed\bootstrap.ps1; Set-Location C:\tool'
$logonCmd = "powershell -NoExit -ExecutionPolicy Bypass -Command `"$logon`""

$xml = @"
<Configuration>
  <Networking>Enable</Networking>
  <MappedFolders>
    <MappedFolder>
      <HostFolder>$repo</HostFolder>
      <SandboxFolder>C:\tool</SandboxFolder>
      <ReadOnly>true</ReadOnly>
    </MappedFolder>
    <MappedFolder>
      <HostFolder>$BackupRoot</HostFolder>
      <SandboxFolder>C:\backup-src</SandboxFolder>
      <ReadOnly>true</ReadOnly>
    </MappedFolder>
  </MappedFolders>
  <LogonCommand>
    <Command>$logonCmd</Command>
  </LogonCommand>
</Configuration>
"@

Set-Content -LiteralPath $wsbPath -Value $xml -Encoding UTF8
Write-Host "sandbox.wsb 생성 완료: $wsbPath" -ForegroundColor Green
Write-Host "  도구 마운트 : $repo -> C:\tool (RO)" -ForegroundColor Gray
Write-Host "  번들 마운트 : $BackupRoot -> C:\backup-src (RO)" -ForegroundColor Gray
Write-Host ''

if ($Launch) {
    Write-Host '샌드박스를 실행합니다...' -ForegroundColor Cyan
    Start-Process -FilePath 'WindowsSandbox.exe' -ArgumentList $wsbPath
} else {
    Write-Host '실행하려면:' -ForegroundColor Cyan
    Write-Host "  WindowsSandbox.exe `"$wsbPath`"" -ForegroundColor Yellow
}
