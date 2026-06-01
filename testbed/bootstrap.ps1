<#
.SYNOPSIS
    Windows Sandbox logon 시 자동 실행되는 부트스트랩(샌드박스 내부 실행).
.DESCRIPTION
    읽기 전용으로 마운트된 백업 번들(C:\backup-src)을 쓰기 가능한 C:\backup 으로 복사한 뒤,
    드라이런 복원으로 경로 리매핑 결과를 먼저 보여주고, 사용자 확인 후 실제 복원을 수행한다.
    복원 대상은 샌드박스 사용자(WDAGUtilityAccount) 프로필이며, 종료 시 모든 흔적이 소멸한다.
.NOTES
    New-Testbed.ps1 이 생성한 sandbox.wsb 의 LogonCommand 로 호출된다.
#>
[CmdletBinding()]
param(
    [string]$ToolRoot = 'C:\tool',
    [string]$BundleSrc = 'C:\backup-src',
    [string]$BackupRoot = 'C:\backup'
)

Set-ExecutionPolicy -Scope Process Bypass -Force
$ErrorActionPreference = 'Stop'

$migrate = Join-Path $ToolRoot 'migrate.ps1'

Write-Host ''
Write-Host '==================================================================' -ForegroundColor Cyan
Write-Host '  Windows 마이그레이션 도구 — 샌드박스 테스트베드' -ForegroundColor Cyan
Write-Host '==================================================================' -ForegroundColor Cyan
Write-Host ''
Write-Host "  도구 경로 : $ToolRoot (읽기 전용 마운트)" -ForegroundColor Gray
Write-Host "  번들 원본 : $BundleSrc (읽기 전용 마운트)" -ForegroundColor Gray
Write-Host "  작업 폴더 : $BackupRoot (쓰기 가능 복사본)" -ForegroundColor Gray
Write-Host "  복원 대상 : $env:USERPROFILE" -ForegroundColor Gray
Write-Host ''

# 사전 점검
if (-not (Test-Path -LiteralPath $migrate)) {
    Write-Host "[오류] migrate.ps1 을 찾을 수 없습니다: $migrate" -ForegroundColor Red
    Write-Host '       New-Testbed.ps1 의 MappedFolder 설정을 확인하세요.' -ForegroundColor Red
    return
}
if (-not (Test-Path -LiteralPath $BundleSrc)) {
    Write-Host "[오류] 백업 번들을 찾을 수 없습니다: $BundleSrc" -ForegroundColor Red
    Write-Host '       호스트에서 seed-testdata.ps1 로 번들을 먼저 생성했는지 확인하세요.' -ForegroundColor Red
    return
}

# 번들을 쓰기 가능한 영역으로 복사 (로그가 여기 쌓이고 호스트 번들은 무오염)
Write-Host "[1/3] 번들 복사: $BundleSrc -> $BackupRoot" -ForegroundColor Yellow
if (Test-Path -LiteralPath $BackupRoot) {
    Remove-Item -LiteralPath $BackupRoot -Recurse -Force
}
Copy-Item -LiteralPath $BundleSrc -Destination $BackupRoot -Recurse -Force
Write-Host '      복사 완료.' -ForegroundColor Green
Write-Host ''

# 드라이런 복원 — 무엇이 어디로 가는지 미리보기
Write-Host '[2/3] 드라이런 복원 (실제 변경 없음, 경로 리매핑 미리보기)' -ForegroundColor Yellow
Write-Host ''
& $migrate -Mode Restore -BackupRoot $BackupRoot -DryRun
Write-Host ''

# 사용자 확인 후 실제 복원
Write-Host '[3/3] 실제 복원' -ForegroundColor Yellow
$ans = Read-Host '      위 드라이런 결과대로 실제 복원을 진행할까요? (Y/N)'
if ($ans -notmatch '^[Yy]') {
    Write-Host '      복원을 건너뜁니다. 대화형 셸에서 수동으로 진행할 수 있습니다.' -ForegroundColor Gray
    Write-Host "      예: & $migrate -Mode Restore -BackupRoot $BackupRoot -OverwritePolicy Overwrite" -ForegroundColor Gray
    return
}
Write-Host ''
& $migrate -Mode Restore -BackupRoot $BackupRoot -OverwritePolicy Overwrite
Write-Host ''

# 복원 결과 확인
Write-Host '==================================================================' -ForegroundColor Cyan
Write-Host '  복원 결과 확인' -ForegroundColor Cyan
Write-Host '==================================================================' -ForegroundColor Cyan

$checkPaths = @(
    (Join-Path $env:USERPROFILE 'Desktop')
    (Join-Path $env:USERPROFILE 'Documents')
    (Join-Path $env:USERPROFILE '.gitconfig')
)
foreach ($p in $checkPaths) {
    if (Test-Path -LiteralPath $p) {
        Write-Host ''
        Write-Host "  [존재] $p" -ForegroundColor Green
        Get-ChildItem -LiteralPath $p -ErrorAction SilentlyContinue |
            Select-Object -First 10 |
            ForEach-Object { Write-Host "         - $($_.Name)" -ForegroundColor Gray }
    } else {
        Write-Host ''
        Write-Host "  [없음] $p" -ForegroundColor Red
    }
}

# .gitconfig 내용 일치 확인
$gitconfig = Join-Path $env:USERPROFILE '.gitconfig'
if (Test-Path -LiteralPath $gitconfig) {
    Write-Host ''
    Write-Host '  .gitconfig 내용:' -ForegroundColor Cyan
    Get-Content -LiteralPath $gitconfig | ForEach-Object { Write-Host "         $_" -ForegroundColor Gray }
}

Write-Host ''
Write-Host "  로그: $BackupRoot\logs\ 에서 경로 치환(%USERPROFILE% -> $env:USERPROFILE) 확인" -ForegroundColor Cyan
Write-Host '  이 셸은 유지됩니다. 추가 검증 후 샌드박스 창을 닫으면 모든 흔적이 사라집니다.' -ForegroundColor Gray
Write-Host ''
