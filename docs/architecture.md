# 아키텍처

윈도우 노트북 마이그레이션 도구의 동작 모델과 데이터 구조를 설명한다.

## 동작 모델

하나의 **백업 폴더(`BackupRoot`)** 에 백업 번들을 만들고, 새 PC에서 같은 폴더를 가리켜 복원한다.

```
[기존 PC]  ──백업──▶  BackupRoot(번들)  ──복원──▶  [새 PC]
```

`BackupRoot`는 다음 어디에 두든 동일하게 동작한다. 전송 방식은 "폴더를 어디에 두느냐"로만 결정된다.

- 외장 디스크 / USB: `E:\migration-backup`
- 네트워크 공유: `\\OLD-PC\share\migration-backup`
- 클라우드 동기화 폴더: `%USERPROFILE%\OneDrive\migration-backup`

## 파일 구조 (소스)

```
migrate.ps1                  # 진입점: 색상 콘솔 메뉴(백업/복원/설정보기/종료)
config\
  migration.config.psd1      # 백업 대상 정의(폴더, 카테고리 on/off, 제외 패턴)
modules\
  Common.psm1                # 색상 출력/로깅/경로 토큰화/확인 프롬프트
  Backup.psm1                # 카테고리별 백업 + manifest 생성
  Restore.psm1               # manifest 읽기 → 경로 치환 → 복원
```

## 백업 번들 레이아웃

```
<BackupRoot>\
  manifest.json              # 메타: 원본 PC명/사용자/날짜/선택 카테고리 + 경로토큰 매핑
  files\                     # 사용자 파일 (Desktop/Documents/Pictures/Downloads/Videos/Music + config 추가 경로)
  apps\
    winget-export.json       # winget export 결과 (복원 시 winget import)
    installed-apps.csv       # 레지스트리 Uninstall 키 기반 전체 설치앱 목록(winget 미지원 앱 수동 참고용)
  devenv\
    gitconfig                # %USERPROFILE%\.gitconfig
    ssh\                     # %USERPROFILE%\.ssh  (민감 — 옵션)
    vscode\
      settings.json
      keybindings.json
      extensions.txt         # code --list-extensions
    powershell-profile.ps1   # $PROFILE
    windows-terminal.json    # Windows Terminal settings.json
    user-env-vars.json       # 사용자 환경변수(PATH 등) 스냅샷
  browser\
    chrome\Bookmarks
    edge\Bookmarks
  appdata\                   # config로 지정한 앱별 %APPDATA% 폴더
  logs\
    backup-<timestamp>.log
```

## 카테고리 (4종)

| 카테고리 | 내용 | 복원 방식 |
|----------|------|-----------|
| 사용자 파일 | Desktop/Documents/Pictures/Downloads/Videos/Music + config 추가 경로 | 파일 복사(경로 토큰 치환) |
| 설치 프로그램 | winget export 목록 + 전체 설치앱 CSV | `winget import` 자동 재설치, 미지원 앱은 수동 안내 |
| 개발 환경 | gitconfig, ssh, vscode, PowerShell 프로파일, Windows Terminal, 사용자 환경변수 | 파일 복사 + 환경변수 등록 |
| 브라우저/앱 | 브라우저 북마크, 지정 앱의 %APPDATA% | 파일 복사(경로 토큰 치환) |

## 경로 변수 치환 (핵심 설계)

새 PC는 사용자 이름·드라이브 문자·폴더 구조가 다를 수 있다. 절대경로를 그대로 저장하면 복원 시 깨진다. 따라서:

1. **백업 시**: 원본 절대경로를 알려진 환경변수 토큰으로 환산해 `manifest.json`에 기록한다.
   - 예: `C:\Users\hjlee\Documents` → `%USERPROFILE%\Documents`
2. **복원 시**: 새 PC의 실제 환경변수로 expand 하여 목적지 경로를 만든다.
   - 예: 새 PC 사용자가 `kim`이면 → `C:\Users\kim\Documents`

지원 토큰: `%USERPROFILE%`, `%APPDATA%`, `%LOCALAPPDATA%`, `%PUBLIC%`, `%ProgramData%`

구현은 `Common.psm1`의 `ConvertTo-PathToken`(절대경로→토큰), `ConvertFrom-PathToken`(토큰→절대경로) 함수가 담당한다. 긴 토큰부터 먼저 매칭하고(예: `%LOCALAPPDATA%`가 `%APPDATA%`보다 우선), 대소문자 무시 비교한다.

## manifest.json 스키마(개요)

```json
{
  "sourceComputer": "OLD-PC",
  "sourceUser": "hjlee",
  "createdAt": "2026-05-29T13:00:00",
  "toolVersion": "1.0.0",
  "categories": ["userFiles", "apps", "devEnv", "browser"],
  "items": [
    { "category": "userFiles", "tokenPath": "%USERPROFILE%\\Documents", "bundlePath": "files\\Documents" }
  ]
}
```

## 알려진 한계

- `winget import`는 winget 저장소에 ID가 등록된 앱만 자동 설치된다. 그 외는 `installed-apps.csv`를 참고해 수동 설치.
- 앱 "자체"가 아니라 재설치 목록을 옮긴다(앱은 재설치가 정석).
- 라이선스/로그인 상태, 하드웨어 종속 설정은 이전되지 않는다 → 재로그인/선택적 복원 권장.
