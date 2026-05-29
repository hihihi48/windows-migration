# 테스트 / 검증 절차

마이그레이션 도구는 실제 PC 환경을 건드리므로, 변경 후에는 반드시 아래 비파괴 절차로 검증한다.

## 핵심 원칙

- 실제 사용자 폴더가 아닌 **임시 폴더**를 대상으로 검증한다.
- 복원은 먼저 **드라이런(`-DryRun`)** 으로 확인한 뒤 실제 복원한다.
- 모든 검증은 `<BackupRoot>\logs\`의 로그로 결과를 확인한다.

## 1. 백업 검증

임시 `BackupRoot`로 백업을 실행한다.

```powershell
powershell -ExecutionPolicy Bypass -File .\migrate.ps1
# 메뉴에서 [백업] → BackupRoot를 임시 폴더(예: D:\_mig-test)로 지정 → 카테고리 선택 → 실행
```

확인 항목:
- `manifest.json` 생성 및 `categories`, `items` 채워짐
- `files\`에 선택 폴더 복사됨
- `apps\winget-export.json`, `apps\installed-apps.csv` 생성됨
- `logs\backup-<timestamp>.log` 생성됨

## 2. 경로 토큰 왕복 단위 확인

`Common.psm1`을 import 한 뒤 토큰 변환이 왕복되는지 확인한다.

```powershell
Import-Module .\modules\Common.psm1 -Force
$p = "$env:USERPROFILE\Documents"
$t = ConvertTo-PathToken $p        # → %USERPROFILE%\Documents
$back = ConvertFrom-PathToken $t   # → 원래 절대경로
if ($back -ieq $p) { "OK" } else { "FAIL: $back" }
```

긴 토큰 우선순위(`%LOCALAPPDATA%` vs `%APPDATA%`)와 대소문자 무시 비교도 함께 확인한다.

## 3. 드라이런 복원

실제 덮어쓰기 없이 토큰이 어떤 실제 경로로 풀리는지 확인한다.

```powershell
# 메뉴에서 [복원] → BackupRoot 지정 → 드라이런 선택
```

확인 항목:
- 각 항목의 `tokenPath` → 새 PC 실제 경로 변환 로그 출력
- 실제 파일 복사가 일어나지 않음(로그에 "[DRYRUN]" 표시)

## 4. 실제 복원 (샌드박스)

가능하면 별도 사용자 계정이나 샌드박스 폴더로 실제 복원해 파일/설정이 정착하는지 확인한다.

확인 항목:
- 덮어쓰기 정책(건너뛰기/덮어쓰기/이름변경)이 의도대로 동작
- 환경변수/설정이 새 경로 기준으로 등록됨

## 5. 메뉴 UX

- 메인 메뉴 네비게이션, 카테고리 토글, 색상 출력(초록/노랑/빨강)이 정상인지 확인
- 잘못된 입력에 대한 방어(범위 밖 번호 등)

## 6. 정리

검증용 임시 `BackupRoot`(예: `D:\_mig-test`)와 로그는 검증 후 삭제한다. `.gitignore`가 테스트 산출물을 제외하는지도 확인한다.
