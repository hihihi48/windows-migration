<#
.SYNOPSIS
    manifest 기반 복원. 토큰 경로를 새 PC 경로로 치환해 복원한다.
.DESCRIPTION
    Common.psm1 의 헬퍼에 의존한다. 기본 비파괴(덮어쓰기 정책 적용),
    -DryRun 으로 실제 복사 없이 미리보기 가능.
#>

Set-StrictMode -Version Latest

function Import-Manifest {
    <# BackupRoot\manifest.json 을 읽어 PSCustomObject 로 반환한다. #>
    param([Parameter(Mandatory)][string]$BackupRoot)
    $path = Join-Path $BackupRoot 'manifest.json'
    if (-not (Test-Path -LiteralPath $path)) {
        throw "manifest.json 을 찾을 수 없습니다: $path"
    }
    return (Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json)
}

function Restore-Apps {
    <# winget-export.json 으로 앱을 재설치한다. 미지원 앱은 CSV 안내. #>
    param(
        [Parameter(Mandatory)][string]$BackupRoot,
        [switch]$DryRun
    )
    $wingetFile = Join-Path $BackupRoot 'apps\winget-export.json'
    if (-not (Test-Path -LiteralPath $wingetFile)) {
        Write-Log -Level WARN -Message "winget-export.json 없음 — 앱 복원 생략"
        return
    }
    if ($DryRun) {
        Write-Log -Level INFO -Message "[DRYRUN] winget import 예정: $wingetFile"
        return
    }
    $winget = Get-Command winget -ErrorAction SilentlyContinue
    if (-not $winget) {
        Write-Log -Level WARN -Message "winget 미설치 — 앱 자동 재설치 불가. installed-apps.csv 참고해 수동 설치."
        return
    }
    try {
        Write-Info 'winget import 실행 중... (시간이 걸릴 수 있습니다)'
        & winget import -i $wingetFile --accept-package-agreements --accept-source-agreements --ignore-unavailable 2>&1 |
            ForEach-Object { Write-Log -Level INFO -Message "winget: $_" -Quiet }
        Write-Ok 'winget import 완료'
    } catch {
        Write-Log -Level ERROR -Message "winget import 실패: $($_.Exception.Message)"
    }
    $csv = Join-Path $BackupRoot 'apps\installed-apps.csv'
    if (Test-Path -LiteralPath $csv) {
        Write-Info "winget 미지원 앱은 다음 목록을 참고해 수동 설치하세요: apps\installed-apps.csv"
    }
}

function Start-Restore {
    <#
    .SYNOPSIS
        manifest 의 항목을 새 PC 경로로 치환해 복원한다.
    .PARAMETER OverwritePolicy
        Skip(기본)/Overwrite/Rename.
    #>
    param(
        [Parameter(Mandatory)][string]$BackupRoot,
        [string[]]$SelectedCategories,
        [ValidateSet('Skip', 'Overwrite', 'Rename')][string]$OverwritePolicy = 'Skip',
        [switch]$DryRun
    )

    if (-not (Test-Path -LiteralPath $BackupRoot)) {
        throw "백업 폴더를 찾을 수 없습니다: $BackupRoot"
    }
    Initialize-MigrationLog -BackupRoot $BackupRoot -Mode restore | Out-Null
    Write-Header "복원 시작$(if($DryRun){' (드라이런)'})"

    $manifest = Import-Manifest -BackupRoot $BackupRoot
    Write-Info "원본: $($manifest.sourceComputer) / 사용자 $($manifest.sourceUser) / 생성 $($manifest.createdAt)"
    Write-Info "현재: $env:COMPUTERNAME / 사용자 $env:USERNAME"

    # 카테고리 미지정 시 manifest 의 전체 카테고리 사용
    $cats = if ($SelectedCategories) { $SelectedCategories } else { @($manifest.categories) }

    # 앱 카테고리는 별도 처리(한 번만)
    if ($cats -contains 'apps') {
        Write-Header '설치 프로그램 복원'
        Restore-Apps -BackupRoot $BackupRoot -DryRun:$DryRun
    }

    # 경로 기반 항목 복원
    $pathItems = @($manifest.items | Where-Object { $_.tokenPath -and ($cats -contains $_.category) })
    $total = [Math]::Max(1, $pathItems.Count)
    $i = 0
    foreach ($item in $pathItems) {
        $i++
        Write-Progress -Activity '복원 진행' -Status $item.category -PercentComplete (($i / $total) * 100)
        try {
            $source = Join-Path $BackupRoot $item.bundlePath
            $dest = ConvertFrom-PathToken $item.tokenPath
            Write-Info "$($item.tokenPath)  ->  $dest"
            Copy-MigrationItem -Source $source -Destination $dest -OverwritePolicy $OverwritePolicy -DryRun:$DryRun
        } catch {
            Write-Log -Level ERROR -Message "복원 실패: $($item.tokenPath) — $($_.Exception.Message)"
        }
    }
    Write-Progress -Activity '복원 진행' -Completed

    if ($DryRun) {
        Write-Ok "드라이런 완료 — 실제 복사 없음 (경로 치환 결과는 위 로그 확인)"
    } else {
        Write-Ok "복원 종료. 로그: logs\ 확인"
    }
}

Export-ModuleMember -Function Import-Manifest, Start-Restore, Restore-Apps
