<#
    마이그레이션 대상 정의.
    - 경로는 토큰 형태(%USERPROFILE% 등)로 적는다. 복원 시 새 PC 경로로 자동 치환된다.
    - Enabled: 기본 선택 여부. 민감 데이터는 $false 로 둔다.
    - Exclude: 복사 시 제외할 와일드카드 패턴.
#>
@{
    # 카테고리별 설정
    Categories = @{

        userFiles = @{
            DisplayName = '사용자 파일/문서'
            Enabled     = $true
            Sensitive   = $false
            Paths       = @(
                '%USERPROFILE%\Desktop'
                '%USERPROFILE%\Documents'
                '%USERPROFILE%\Pictures'
                '%USERPROFILE%\Downloads'
                '%USERPROFILE%\Videos'
                '%USERPROFILE%\Music'
            )
            Exclude     = @('*.tmp', '~$*', 'Thumbs.db', 'desktop.ini')
        }

        apps = @{
            DisplayName = '설치 프로그램 목록 (winget 재설치)'
            Enabled     = $true
            Sensitive   = $false
            # 경로 없음: winget export + 레지스트리 스캔으로 생성
        }

        devEnv = @{
            DisplayName = '개발 환경 설정'
            Enabled     = $true
            Sensitive   = $false
            Paths       = @(
                '%USERPROFILE%\.gitconfig'
                '%APPDATA%\Code\User\settings.json'
                '%APPDATA%\Code\User\keybindings.json'
                '%LOCALAPPDATA%\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json'
            )
            Exclude     = @()
        }

        ssh = @{
            DisplayName = 'SSH 키 (.ssh) — 민감'
            Enabled     = $false
            Sensitive   = $true
            Paths       = @('%USERPROFILE%\.ssh')
            Exclude     = @()
        }

        browser = @{
            DisplayName = '브라우저 북마크 — 민감'
            Enabled     = $false
            Sensitive   = $true
            Paths       = @(
                '%LOCALAPPDATA%\Google\Chrome\User Data\Default\Bookmarks'
                '%LOCALAPPDATA%\Microsoft\Edge\User Data\Default\Bookmarks'
            )
            Exclude     = @()
        }
    }

    # 복원 시 기본 덮어쓰기 정책: Skip / Overwrite / Rename
    DefaultOverwritePolicy = 'Skip'
}
