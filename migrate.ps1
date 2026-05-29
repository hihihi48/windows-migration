<#
.SYNOPSIS
    윈도우 노트북 마이그레이션 도구 — 진입점(색상 콘솔 메뉴).
.DESCRIPTION
    기존 PC에서 백업 폴더로 백업하고, 새 PC에서 같은 폴더를 가리켜 복원한다.
    인자 없이 실행하면 대화형 메뉴, 인자를 주면 자동 실행한다.
.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\migrate.ps1
.EXAMPLE
    .\migrate.ps1 -Mode Backup -BackupRoot D:\_mig-test -Categories userFiles,apps -DryRun
.EXAMPLE
    .\migrate.ps1 -Mode Restore -BackupRoot D:\_mig-test -OverwritePolicy Skip -DryRun
#>
[CmdletBinding()]
param(
    [ValidateSet('Backup', 'Restore')][string]$Mode,
    [string]$BackupRoot,
    [string[]]$Categories,
    [ValidateSet('Skip', 'Overwrite', 'Rename')][string]$OverwritePolicy = 'Skip',
    [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Import-Module (Join-Path $root 'modules\Common.psm1')  -Force
Import-Module (Join-Path $root 'modules\Backup.psm1')  -Force
Import-Module (Join-Path $root 'modules\Restore.psm1') -Force

$configPath = Join-Path $root 'config\migration.config.psd1'
$config = Import-MigrationConfig -ConfigPath $configPath

#region 메뉴 헬퍼

function Read-BackupRoot {
    param([string]$Purpose)
    $default = if ($Purpose -eq 'backup') { 'D:\migration-backup' } else { '' }
    $hint = if ($default) { " (기본: $default)" } else { '' }
    while ($true) {
        $val = Read-Host "  백업 폴더 경로$hint"
        if ([string]::IsNullOrWhiteSpace($val) -and $default) { $val = $default }
        if (-not [string]::IsNullOrWhiteSpace($val)) { return $val.Trim('"').Trim() }
        Write-Warn '경로를 입력해주세요.'
    }
}

function Select-Categories {
    <# config 의 카테고리를 토글로 선택하게 한다. 선택된 키 배열 반환. #>
    $keys = @($config.Categories.Keys)
    $state = @{}
    foreach ($k in $keys) { $state[$k] = [bool]$config.Categories[$k].Enabled }

    while ($true) {
        Write-Header '백업할 항목 선택'
        for ($i = 0; $i -lt $keys.Count; $i++) {
            $k = $keys[$i]
            $def = $config.Categories[$k]
            $mark = if ($state[$k]) { '[x]' } else { '[ ]' }
            $color = if ($def.Sensitive) { 'Yellow' } else { 'Gray' }
            Write-Host ("   {0}. {1} {2}" -f ($i + 1), $mark, $def.DisplayName) -ForegroundColor $color
        }
        Write-Host ''
        Write-Info '번호=토글  a=전체  n=해제  r=실행  q=취소'
        $in = (Read-Host '  선택').Trim().ToLower()
        switch -Regex ($in) {
            '^\d+$' {
                $idx = [int]$in - 1
                if ($idx -ge 0 -and $idx -lt $keys.Count) {
                    $k = $keys[$idx]
                    if ($config.Categories[$k].Sensitive -and -not $state[$k]) {
                        Write-Warn "$($config.Categories[$k].DisplayName) 은(는) 민감 데이터입니다. 백업에 포함하시겠습니까?"
                        $state[$k] = Confirm-Action -Question '포함할까요?'
                    } else {
                        $state[$k] = -not $state[$k]
                    }
                } else { Write-Warn '범위를 벗어난 번호입니다.' }
            }
            '^a$' { foreach ($k in $keys) { $state[$k] = $true } }
            '^n$' { foreach ($k in $keys) { $state[$k] = $false } }
            '^q$' { return @() }
            '^r$' {
                $sel = @($keys | Where-Object { $state[$_] })
                if ($sel.Count -eq 0) { Write-Warn '최소 1개 이상 선택하세요.'; continue }
                return $sel
            }
            default { Write-Warn '알 수 없는 입력입니다.' }
        }
    }
}

function Invoke-BackupFlow {
    $br = Read-BackupRoot -Purpose 'backup'
    $sel = Select-Categories
    if ($sel.Count -eq 0) { Write-Info '백업 취소됨.'; return }
    $dry = Confirm-Action -Question '드라이런(미리보기)으로 먼저 실행할까요?' -DefaultYes
    Start-Backup -BackupRoot $br -Config $config -SelectedCategories $sel -DryRun:$dry | Out-Null
}

function Invoke-RestoreFlow {
    $br = Read-BackupRoot -Purpose 'restore'
    try { $manifest = Import-Manifest -BackupRoot $br }
    catch { Write-Err $_.Exception.Message; return }

    Write-Header '복원할 항목'
    foreach ($c in $manifest.categories) { Write-Info "- $c" }

    Write-Info '덮어쓰기 정책: 1=건너뛰기(기본)  2=덮어쓰기  3=이름변경'
    $p = (Read-Host '  선택').Trim()
    $policy = switch ($p) { '2' { 'Overwrite' } '3' { 'Rename' } default { 'Skip' } }

    $dry = Confirm-Action -Question '드라이런(미리보기)으로 먼저 실행할까요?' -DefaultYes
    Start-Restore -BackupRoot $br -OverwritePolicy $policy -DryRun:$dry
}

function Show-Settings {
    Write-Header '현재 설정 (config\migration.config.psd1)'
    foreach ($k in $config.Categories.Keys) {
        $d = $config.Categories[$k]
        $en = if ($d.Enabled) { '기본 켜짐' } else { '기본 꺼짐' }
        $sv = if ($d.Sensitive) { ' / 민감' } else { '' }
        Write-Info ("[{0}] {1} ({2}{3})" -f $k, $d.DisplayName, $en, $sv)
        if ($d.ContainsKey('Paths')) {
            foreach ($pth in $d.Paths) { Write-Host "       - $pth" -ForegroundColor DarkGray }
        }
    }
    Write-Info "기본 덮어쓰기 정책: $($config.DefaultOverwritePolicy)"
}

function Show-MainMenu {
    while ($true) {
        Write-Header '윈도우 마이그레이션 도구'
        Write-Host '   1. 백업 (현재 PC)' -ForegroundColor White
        Write-Host '   2. 복원 (새 PC)'   -ForegroundColor White
        Write-Host '   3. 설정 보기'       -ForegroundColor White
        Write-Host '   4. 종료'            -ForegroundColor White
        $in = (Read-Host '  선택').Trim()
        switch ($in) {
            '1' { Invoke-BackupFlow }
            '2' { Invoke-RestoreFlow }
            '3' { Show-Settings }
            '4' { Write-Info '종료합니다.'; return }
            default { Write-Warn '1~4 중에서 선택하세요.' }
        }
    }
}

#endregion

# 인자가 주어지면 자동 실행, 아니면 대화형 메뉴
if ($Mode) {
    if (-not $BackupRoot) { throw '-BackupRoot 가 필요합니다.' }
    switch ($Mode) {
        'Backup' {
            $cats = if ($Categories) { $Categories } else { @($config.Categories.Keys | Where-Object { $config.Categories[$_].Enabled }) }
            Start-Backup -BackupRoot $BackupRoot -Config $config -SelectedCategories $cats -DryRun:$DryRun | Out-Null
        }
        'Restore' {
            Start-Restore -BackupRoot $BackupRoot -SelectedCategories $Categories -OverwritePolicy $OverwritePolicy -DryRun:$DryRun
        }
    }
} else {
    Show-MainMenu
}
