<#
.SYNOPSIS
    Windows Sandbox 테스트용 더미 백업 번들을 만든다(호스트 실행).
.DESCRIPTION
    개인 파일을 건드리지 않도록 가짜 프로필(testbed\_fakeprofile)에 더미 데이터를 만들고,
    환경변수를 그 프로필로 오버라이드한 뒤 Start-Backup 으로 testbed\_bundle 번들을 생성한다.
    생성된 번들은 tokenPath(%USERPROFILE% 등)로 저장되어 샌드박스의 다른 사용자 프로필로 복원된다.
.EXAMPLE
    powershell -ExecutionPolicy Bypass -File testbed\seed-testdata.ps1
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$testbed = Split-Path -Parent $MyInvocation.MyCommand.Path
$repo    = Split-Path -Parent $testbed
$fake    = Join-Path $testbed '_fakeprofile'
$bundle  = Join-Path $testbed '_bundle'

# 이전 산출물 정리
foreach ($d in @($fake, $bundle)) {
    if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Recurse -Force }
}

# 더미 데이터 생성
$desktop = Join-Path $fake 'Desktop'
$docs    = Join-Path $fake 'Documents'
New-Item -ItemType Directory -Path $desktop, $docs -Force | Out-Null

Set-Content -Path (Join-Path $desktop 'hello.txt')       -Value 'sandbox 테스트 - 바탕화면 더미 파일' -Encoding UTF8
Set-Content -Path (Join-Path $docs    'memo.txt')        -Value 'sandbox 테스트 - 문서 더미 파일'     -Encoding UTF8
Set-Content -Path (Join-Path $docs    'data.csv')        -Value "a,b,c`n1,2,3"                         -Encoding UTF8
Set-Content -Path (Join-Path $fake    '.gitconfig')      -Value "[user]`n  name = Testbed User`n  email = test@example.com" -Encoding UTF8

Write-Host "더미 프로필 생성: $fake" -ForegroundColor Green

# 환경변수를 가짜 프로필로 오버라이드 (이 프로세스 한정)
$env:USERPROFILE  = $fake
$env:APPDATA      = Join-Path $fake 'AppData\Roaming'
$env:LOCALAPPDATA = Join-Path $fake 'AppData\Local'

# 백업 실행
Import-Module (Join-Path $repo 'modules\Common.psm1') -Force
Import-Module (Join-Path $repo 'modules\Backup.psm1') -Force
$config = Import-MigrationConfig -ConfigPath (Join-Path $repo 'config\migration.config.psd1')

Start-Backup -BackupRoot $bundle -Config $config -SelectedCategories @('userFiles', 'devEnv') | Out-Null

Write-Host ''
Write-Host "테스트 번들 생성 완료: $bundle" -ForegroundColor Green
Write-Host "다음 단계: powershell -ExecutionPolicy Bypass -File testbed\New-Testbed.ps1" -ForegroundColor Cyan
