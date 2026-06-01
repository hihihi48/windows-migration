<#
.SYNOPSIS
    공통 헬퍼: 색상 출력, 로깅, 경로 토큰화, 확인 프롬프트, 안전 복사.
.DESCRIPTION
    Windows PowerShell 5.1 / PowerShell 7+ 호환. 콘솔 출력과 경로 변환은
    반드시 이 모듈의 함수를 경유한다(개발 가이드 참고).
#>

Set-StrictMode -Version Latest

# 경로 토큰 정의. 가장 구체적인(긴) 경로가 먼저 매칭되도록 순서가 중요하다.
# %LOCALAPPDATA%, %APPDATA% 는 %USERPROFILE% 하위이므로 앞에 둔다.
$script:PathTokens = @(
    @{ Token = '%LOCALAPPDATA%'; EnvName = 'LOCALAPPDATA' }
    @{ Token = '%APPDATA%';      EnvName = 'APPDATA' }
    @{ Token = '%PUBLIC%';       EnvName = 'PUBLIC' }
    @{ Token = '%USERPROFILE%';  EnvName = 'USERPROFILE' }
    @{ Token = '%ProgramData%';  EnvName = 'ProgramData' }
)

$script:LogPath = $null

#region 색상 출력

function Write-Header {
    param([Parameter(Mandatory)][string]$Text)
    $line = '=' * ([Math]::Min(60, $Text.Length + 4))
    Write-Host ''
    Write-Host $line -ForegroundColor Cyan
    Write-Host "  $Text" -ForegroundColor Cyan
    Write-Host $line -ForegroundColor Cyan
}

function Write-Ok {
    param([Parameter(Mandatory)][string]$Text)
    Write-Host "  [OK]   $Text" -ForegroundColor Green
}

function Write-Warn {
    param([Parameter(Mandatory)][string]$Text)
    Write-Host "  [경고] $Text" -ForegroundColor Yellow
}

function Write-Err {
    param([Parameter(Mandatory)][string]$Text)
    Write-Host "  [오류] $Text" -ForegroundColor Red
}

function Write-Info {
    param([Parameter(Mandatory)][string]$Text)
    Write-Host "  $Text" -ForegroundColor Gray
}

#endregion

#region 로깅

function Initialize-MigrationLog {
    <# 로그 파일 경로를 설정하고 디렉토리를 만든다. #>
    param(
        [Parameter(Mandatory)][string]$BackupRoot,
        [ValidateSet('backup', 'restore')][string]$Mode = 'backup'
    )
    $logDir = Join-Path $BackupRoot 'logs'
    if (-not (Test-Path $logDir)) {
        New-Item -ItemType Directory -Path $logDir -Force | Out-Null
    }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $script:LogPath = Join-Path $logDir "$Mode-$stamp.log"
    Write-Log -Level INFO -Message "로그 시작: $script:LogPath"
    return $script:LogPath
}

function Write-Log {
    <# 콘솔(색상)과 로그 파일에 동시에 기록한다. #>
    param(
        [Parameter(Mandatory)][ValidateSet('INFO', 'WARN', 'ERROR')][string]$Level,
        [Parameter(Mandatory)][string]$Message,
        [switch]$Quiet  # 콘솔 출력 생략, 파일에만 기록
    )
    $stamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = "[$stamp] [$Level] $Message"

    if ($script:LogPath) {
        try {
            Add-Content -Path $script:LogPath -Value $line -Encoding UTF8
        } catch {
            # 로그 기록 실패가 본 작업을 막지 않도록 무시
        }
    }

    if (-not $Quiet) {
        switch ($Level) {
            'INFO'  { Write-Info $Message }
            'WARN'  { Write-Warn $Message }
            'ERROR' { Write-Err  $Message }
        }
    }
}

#endregion

#region 경로 토큰화

function ConvertTo-PathToken {
    <#
    .SYNOPSIS
        절대경로를 환경변수 토큰 경로로 변환한다.
    .EXAMPLE
        ConvertTo-PathToken 'C:\Users\hjlee\Documents'  # -> %USERPROFILE%\Documents
    #>
    param([Parameter(Mandatory)][string]$Path)

    # 매칭 후보를 실제 경로 길이 내림차순으로 정렬해 가장 구체적인 것을 우선한다.
    $candidates = foreach ($t in $script:PathTokens) {
        $base = [Environment]::GetEnvironmentVariable($t.EnvName)
        if ([string]::IsNullOrWhiteSpace($base)) { continue }
        [PSCustomObject]@{ Token = $t.Token; Base = $base.TrimEnd('\'); Len = $base.TrimEnd('\').Length }
    }
    $candidates = $candidates | Sort-Object -Property Len -Descending

    foreach ($c in $candidates) {
        if ($Path -ieq $c.Base) {
            return $c.Token
        }
        $prefix = $c.Base + '\'
        if ($Path.Length -gt $prefix.Length -and $Path.Substring(0, $prefix.Length) -ieq $prefix) {
            return $c.Token + '\' + $Path.Substring($prefix.Length)
        }
    }
    # 매칭되는 토큰이 없으면 원본 그대로 반환(드라이브 문자 경로 등)
    return $Path
}

function ConvertFrom-PathToken {
    <#
    .SYNOPSIS
        토큰 경로를 현재 PC의 실제 절대경로로 변환한다.
    .EXAMPLE
        ConvertFrom-PathToken '%USERPROFILE%\Documents'  # -> C:\Users\<현재사용자>\Documents
    #>
    param([Parameter(Mandatory)][string]$TokenPath)

    foreach ($t in $script:PathTokens) {
        if ($TokenPath.StartsWith($t.Token, [StringComparison]::OrdinalIgnoreCase)) {
            $base = [Environment]::GetEnvironmentVariable($t.EnvName)
            if ([string]::IsNullOrWhiteSpace($base)) { continue }
            $rest = $TokenPath.Substring($t.Token.Length)
            return ($base.TrimEnd('\') + $rest)
        }
    }
    return $TokenPath
}

#endregion

#region 확인 프롬프트

function Confirm-Action {
    <# 사용자에게 예/아니오를 묻는다. 기본값 지정 가능. #>
    param(
        [Parameter(Mandatory)][string]$Question,
        [switch]$DefaultYes
    )
    $hint = if ($DefaultYes) { '(Y/n)' } else { '(y/N)' }
    while ($true) {
        $ans = Read-Host "  $Question $hint"
        if ([string]::IsNullOrWhiteSpace($ans)) { return [bool]$DefaultYes }
        switch -Regex ($ans.Trim().ToLower()) {
            '^(y|yes|예)$' { return $true }
            '^(n|no|아니오|아니요)$' { return $false }
            default { Write-Warn 'y 또는 n 으로 답해주세요.' }
        }
    }
}

#endregion

#region 안전 복사

function Copy-SingleFile {
    <# 파일 1개를 정책/드라이런을 존중해 복사한다. 내부 헬퍼. #>
    param(
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)][string]$Destination,
        [ValidateSet('Skip', 'Overwrite', 'Rename')][string]$OverwritePolicy,
        [switch]$DryRun
    )
    if ($DryRun) {
        Write-Log -Level INFO -Message "[DRYRUN] 복사 예정: $Source -> $Destination" -Quiet
        return
    }
    $destParent = Split-Path -Parent $Destination
    if ($destParent -and -not (Test-Path -LiteralPath $destParent)) {
        New-Item -ItemType Directory -Path $destParent -Force | Out-Null
    }
    $target = $Destination
    if (Test-Path -LiteralPath $Destination) {
        switch ($OverwritePolicy) {
            'Skip' {
                Write-Log -Level INFO -Message "이미 존재, 건너뜀: $Destination" -Quiet
                return
            }
            'Rename' {
                $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
                $target = "$Destination.$stamp.bak"
            }
            'Overwrite' { }
        }
    }
    Copy-Item -LiteralPath $Source -Destination $target -Force
}

function Copy-MigrationItem {
    <#
    .SYNOPSIS
        파일/폴더를 복사한다. 드라이런과 덮어쓰기 정책을 존중한다.
    .DESCRIPTION
        폴더는 '내용'을 대상 폴더에 병합한다(대상이 이미 있어도 안쪽에 중첩되지 않음).
        파일별로 OverwritePolicy 가 적용된다.
    .PARAMETER OverwritePolicy
        Skip(기본)/Overwrite/Rename. 대상 파일이 이미 있을 때의 동작.
    #>
    param(
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)][string]$Destination,
        [ValidateSet('Skip', 'Overwrite', 'Rename')][string]$OverwritePolicy = 'Skip',
        [switch]$DryRun,
        [string[]]$ExcludePatterns
    )

    if (-not (Test-Path -LiteralPath $Source)) {
        Write-Log -Level WARN -Message "원본 없음, 건너뜀: $Source"
        return
    }

    $sourceItem = Get-Item -LiteralPath $Source
    if (-not $sourceItem.PSIsContainer) {
        Copy-SingleFile -Source $Source -Destination $Destination -OverwritePolicy $OverwritePolicy -DryRun:$DryRun
        return
    }

    # 폴더: 내용을 대상 폴더로 병합 복사
    if ($DryRun) {
        Write-Log -Level INFO -Message "[DRYRUN] 폴더 병합 복사 예정: $Source -> $Destination"
        return
    }
    $srcRoot = $sourceItem.FullName.TrimEnd('\')
    $files = Get-ChildItem -LiteralPath $srcRoot -Recurse -File -ErrorAction SilentlyContinue
    $copied = 0
    foreach ($f in $files) {
        if ($ExcludePatterns) {
            $skip = $false
            foreach ($pat in $ExcludePatterns) { if ($f.Name -like $pat) { $skip = $true; break } }
            if ($skip) { continue }
        }
        $rel = $f.FullName.Substring($srcRoot.Length).TrimStart('\')
        $destFile = Join-Path $Destination $rel
        Copy-SingleFile -Source $f.FullName -Destination $destFile -OverwritePolicy $OverwritePolicy
        $copied++
    }
    Write-Log -Level INFO -Message "폴더 복사: $Source (${copied}개 파일)" -Quiet
}

#endregion

Export-ModuleMember -Function `
    Write-Header, Write-Ok, Write-Warn, Write-Err, Write-Info, `
    Initialize-MigrationLog, Write-Log, `
    ConvertTo-PathToken, ConvertFrom-PathToken, `
    Confirm-Action, Copy-MigrationItem
