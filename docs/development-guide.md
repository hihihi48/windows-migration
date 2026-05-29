# 개발 가이드

PowerShell 마이그레이션 도구의 코딩 규칙을 정의한다.

## 대상 환경

- Windows PowerShell 5.1 및 PowerShell 7+ 양쪽에서 동작하도록 작성한다.
- 5.1 호환을 위해 7 전용 문법(삼항 연산자 `?:`, null 병합 `??`, `-AsHashtable` 등)은 피한다.
- 실행: `powershell -ExecutionPolicy Bypass -File .\migrate.ps1`

## 파일 인코딩 (중요)

- 한글이 포함된 모든 코드 파일(`.ps1`, `.psm1`, `.psd1`)은 **UTF-8 BOM**으로 저장한다.
- Windows PowerShell 5.1은 BOM이 없으면 파일을 시스템 코드페이지로 읽어 한글이 깨지고, 깨진 바이트가 따옴표(`'`)로 오인되면 파싱 자체가 실패한다.
- 새 파일을 BOM 없이 만들었다면 아래로 변환한다.
  ```powershell
  $bom = New-Object System.Text.UTF8Encoding($true)
  $t = [System.IO.File]::ReadAllText($path, [System.Text.UTF8Encoding]::new($false))
  [System.IO.File]::WriteAllText($path, $t, $bom)
  ```

## 명명 규칙

- 함수는 승인된 동사로 `Verb-Noun` 형태를 쓴다: `Backup-UserFiles`, `Restore-DevEnv`, `ConvertTo-PathToken`.
- 변수는 `camelCase` 또는 `PascalCase`, 모듈 공개 함수는 `PascalCase` 동사구.
- 불리언 파라미터는 `[switch]`로 받는다 (`-DryRun`, `-Force`).

## 모듈 구조와 책임 분리

| 파일 | 책임 |
|------|------|
| `Common.psm1` | 색상 출력, 로깅, 경로 토큰화, 확인 프롬프트 등 공통 헬퍼 |
| `Backup.psm1` | 카테고리별 백업 + manifest 생성 |
| `Restore.psm1` | manifest 파싱, 경로 치환, 카테고리별 복원 |
| `migrate.ps1` | 메뉴 UI, 모드 분기, 모듈 import |

- 카테고리 추가 시 `config` 정의 → `Backup.psm1` 함수 → `Restore.psm1` 함수 순으로 일관되게 확장한다(스킬 `add-category` 참고).
- 모듈은 `Export-ModuleMember`로 공개 함수만 노출한다.

## 에러 처리

- 모든 파일 I/O와 외부 명령(winget 등)은 `try/catch`로 감싼다.
- 한 항목이 실패해도 다른 카테고리/항목은 계속 진행한다(전체 중단 금지). 실패는 로그에 기록하고 요약에 누적한다.
- 치명적 입력 오류(존재하지 않는 BackupRoot 등)는 초기에 검증해 명확한 메시지로 중단한다.
- 함수 상단에 `Set-StrictMode -Version Latest`와 `$ErrorActionPreference = 'Stop'` 적용을 기본으로 한다.

## 경로 취급

- 절대경로를 코드에 하드코딩하지 않는다. 항상 `ConvertTo-PathToken` / `ConvertFrom-PathToken`를 경유한다.
- 경로 결합은 `Join-Path`를 쓴다(문자열 `+` 금지).
- 사용자 입력 경로는 사용 전 존재/쓰기 가능 여부를 검증한다.

## 로깅

- 모든 작업은 `<BackupRoot>\logs\`에 타임스탬프 로그로 기록한다.
- 콘솔 출력과 로그 기록을 분리하되, 헬퍼(`Write-Log`)로 동시에 처리한다.
- 로그 레벨: INFO / WARN / ERROR.

## 사용자 출력 (가독성)

- 콘솔 출력은 반드시 `Common.psm1`의 색상 헬퍼만 사용한다: `Write-Header`, `Write-Ok`(초록), `Write-Warn`(노랑), `Write-Err`(빨강), `Write-Info`.
- 진행 상황은 `Write-Progress`로 표시한다.
- 직접 `Write-Host -ForegroundColor`를 곳곳에 흩뿌리지 않는다(일관성 유지).

## 민감 데이터 취급

- SSH 키(`.ssh`), 브라우저 데이터는 기본적으로 **비활성(선택 해제)** 상태로 둔다.
- 이들 카테고리를 켤 때는 백업 전 경고를 출력한다.
- 민감 파일을 로그에 평문으로 남기지 않는다.

## 복원 안전 규칙

- 복원은 기본 **비파괴**: 기존 파일이 있으면 덮어쓰기 전에 정책을 따른다(건너뛰기 기본 / 덮어쓰기 / 이름변경).
- **드라이런(`-DryRun`)** 을 먼저 돌려 무엇이 어디로 가는지 확인하는 흐름을 권장한다.
- 관리자 권한이 필요한 작업(머신 단위 환경변수 등)은 기본적으로 사용자 범위로 한정하고, 필요 시 경고만 한다.

## 검증

변경 후에는 항상 `docs/testing.md`의 절차(임시 BackupRoot 백업 → 드라이런 복원 → 로그 확인)로 검증한다.
