<#
.SYNOPSIS
    카테고리별 백업과 manifest 생성.
.DESCRIPTION
    Common.psm1 의 헬퍼(로깅/토큰화/안전복사)에 의존한다.
    경로 기반 카테고리는 공통 함수로, 앱 목록은 winget/레지스트리로 처리한다.
#>

Set-StrictMode -Version Latest

function Import-MigrationConfig {
    <# config\migration.config.psd1 을 읽어 해시테이블로 반환한다. #>
    param([Parameter(Mandatory)][string]$ConfigPath)
    if (-not (Test-Path -LiteralPath $ConfigPath)) {
        throw "설정 파일을 찾을 수 없습니다: $ConfigPath"
    }
    return Import-PowerShellDataFile -LiteralPath $ConfigPath
}

function ConvertTo-BundleRelName {
    <# 토큰 경로를 번들 내 고유 파일/폴더명으로 환산한다. #>
    param([Parameter(Mandatory)][string]$TokenPath)
    $name = $TokenPath -replace '%', '' -replace '[:\\/]', '_'
    return ($name -replace '__+', '_').Trim('_')
}

function Backup-PathCategory {
    <# Paths 배열을 가진 카테고리(userFiles/devEnv/ssh/browser)를 백업한다. 새 manifest item 들을 반환. #>
    param(
        [Parameter(Mandatory)][string]$CategoryKey,
        [Parameter(Mandatory)][hashtable]$CategoryDef,
        [Parameter(Mandatory)][string]$BackupRoot,
        [switch]$DryRun
    )
    $items = @()
    $catDir = Join-Path $BackupRoot $CategoryKey
    $exclude = @()
    if ($CategoryDef.ContainsKey('Exclude')) { $exclude = $CategoryDef.Exclude }

    foreach ($tokenPath in $CategoryDef.Paths) {
        try {
            $source = ConvertFrom-PathToken $tokenPath
            if (-not (Test-Path -LiteralPath $source)) {
                Write-Log -Level WARN -Message "원본 없음, 건너뜀: $tokenPath ($source)"
                continue
            }
            $relName = ConvertTo-BundleRelName $tokenPath
            $dest = Join-Path $catDir $relName
            Copy-MigrationItem -Source $source -Destination $dest -OverwritePolicy Overwrite -DryRun:$DryRun -ExcludePatterns $exclude
            Write-Log -Level INFO -Message "백업: $tokenPath"
            $items += [ordered]@{
                category   = $CategoryKey
                tokenPath  = $tokenPath
                bundlePath = (Join-Path $CategoryKey $relName)
            }
        } catch {
            Write-Log -Level ERROR -Message "백업 실패: $tokenPath — $($_.Exception.Message)"
        }
    }
    return $items
}

function Backup-Apps {
    <# winget export + 레지스트리 설치앱 목록 CSV 를 생성한다. #>
    param(
        [Parameter(Mandatory)][string]$BackupRoot,
        [switch]$DryRun
    )
    $items = @()
    $appsDir = Join-Path $BackupRoot 'apps'

    if ($DryRun) {
        Write-Log -Level INFO -Message "[DRYRUN] 앱 목록 export 예정 (winget + 레지스트리)"
        return $items
    }

    if (-not (Test-Path -LiteralPath $appsDir)) {
        New-Item -ItemType Directory -Path $appsDir -Force | Out-Null
    }

    # winget export
    $wingetOut = Join-Path $appsDir 'winget-export.json'
    $winget = Get-Command winget -ErrorAction SilentlyContinue
    if ($winget) {
        try {
            & winget export -o $wingetOut --accept-source-agreements 2>&1 | Out-Null
            if (Test-Path -LiteralPath $wingetOut) {
                Write-Log -Level INFO -Message "winget export 완료: winget-export.json"
                $items += [ordered]@{ category = 'apps'; tokenPath = $null; bundlePath = 'apps\winget-export.json' }
            }
        } catch {
            Write-Log -Level ERROR -Message "winget export 실패: $($_.Exception.Message)"
        }
    } else {
        Write-Log -Level WARN -Message "winget 미설치 — winget export 생략"
    }

    # 레지스트리 Uninstall 키 전체 설치앱 목록
    try {
        $uninstallKeys = @(
            'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
            'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
        )
        $apps = foreach ($k in $uninstallKeys) {
            Get-ItemProperty -Path $k -ErrorAction SilentlyContinue |
                Where-Object { $_.PSObject.Properties.Name -contains 'DisplayName' -and -not [string]::IsNullOrWhiteSpace($_.DisplayName) } |
                Select-Object DisplayName, DisplayVersion, Publisher
        }
        $apps = $apps | Sort-Object DisplayName -Unique
        $csvOut = Join-Path $appsDir 'installed-apps.csv'
        $apps | Export-Csv -Path $csvOut -NoTypeInformation -Encoding UTF8
        Write-Log -Level INFO -Message "설치앱 목록 저장: installed-apps.csv ($($apps.Count)개)"
        $items += [ordered]@{ category = 'apps'; tokenPath = $null; bundlePath = 'apps\installed-apps.csv' }
    } catch {
        Write-Log -Level ERROR -Message "설치앱 목록 생성 실패: $($_.Exception.Message)"
    }

    return $items
}

function Start-Backup {
    <#
    .SYNOPSIS
        선택한 카테고리를 백업하고 manifest.json 을 생성한다.
    .PARAMETER SelectedCategories
        백업할 카테고리 키 배열.
    #>
    param(
        [Parameter(Mandatory)][string]$BackupRoot,
        [Parameter(Mandatory)][hashtable]$Config,
        [Parameter(Mandatory)][string[]]$SelectedCategories,
        [switch]$DryRun
    )

    if (-not (Test-Path -LiteralPath $BackupRoot)) {
        New-Item -ItemType Directory -Path $BackupRoot -Force | Out-Null
    }
    Initialize-MigrationLog -BackupRoot $BackupRoot -Mode backup | Out-Null
    Write-Header "백업 시작$(if($DryRun){' (드라이런)'})"

    $allItems = @()
    $total = $SelectedCategories.Count
    $i = 0
    foreach ($key in $SelectedCategories) {
        $i++
        Write-Progress -Activity '백업 진행' -Status $key -PercentComplete (($i / $total) * 100)
        if (-not $Config.Categories.ContainsKey($key)) {
            Write-Log -Level WARN -Message "알 수 없는 카테고리: $key"
            continue
        }
        $def = $Config.Categories[$key]
        Write-Header $def.DisplayName
        if ($key -eq 'apps') {
            $allItems += Backup-Apps -BackupRoot $BackupRoot -DryRun:$DryRun
        } else {
            $allItems += Backup-PathCategory -CategoryKey $key -CategoryDef $def -BackupRoot $BackupRoot -DryRun:$DryRun
        }
    }
    Write-Progress -Activity '백업 진행' -Completed

    # manifest 작성 (드라이런이어도 무엇이 잡혔는지 미리보기로 기록)
    $manifest = [ordered]@{
        sourceComputer = $env:COMPUTERNAME
        sourceUser     = $env:USERNAME
        createdAt      = (Get-Date).ToString('s')
        toolVersion    = '1.0.0'
        dryRun         = [bool]$DryRun
        categories     = $SelectedCategories
        items          = $allItems
    }
    if (-not $DryRun) {
        $manifestPath = Join-Path $BackupRoot 'manifest.json'
        $manifest | ConvertTo-Json -Depth 6 | Set-Content -Path $manifestPath -Encoding UTF8
        Write-Ok "manifest.json 생성 완료 ($($allItems.Count)개 항목)"
    } else {
        Write-Ok "드라이런 완료 — 실제 복사/manifest 생성 없음 ($($allItems.Count)개 항목 예정)"
    }
    Write-Ok "백업 종료. 로그: logs\ 확인"
    return $manifest
}

Export-ModuleMember -Function `
    Import-MigrationConfig, Start-Backup, Backup-PathCategory, Backup-Apps, ConvertTo-BundleRelName
