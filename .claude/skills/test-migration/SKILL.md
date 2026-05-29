---
name: test-migration
description: 마이그레이션 도구를 변경한 뒤 비파괴로 검증할 때 사용. 임시 BackupRoot로 백업 → 경로 토큰 왕복 확인 → 드라이런 복원 → 로그 점검 표준 플로우를 실행한다.
---

# 마이그레이션 도구 검증

실제 사용자 환경을 건드리지 않고, 임시 폴더 기반으로 백업/복원을 검증한다. 상세 절차는 `docs/testing.md` 참고.

## 표준 플로우

1. **임시 BackupRoot 백업**
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\migrate.ps1
   # [백업] → BackupRoot를 임시 폴더(예: D:\_mig-test) 지정 → 카테고리 선택 → 실행
   ```
   확인: `manifest.json`(categories/items 채워짐), `files\`, `apps\winget-export.json`, `logs\backup-*.log`

2. **경로 토큰 왕복 단위 확인**
   ```powershell
   Import-Module .\modules\Common.psm1 -Force
   $p = "$env:USERPROFILE\Documents"
   $t = ConvertTo-PathToken $p
   $back = ConvertFrom-PathToken $t
   if ($back -ieq $p) { "OK" } else { "FAIL: $back" }
   ```

3. **드라이런 복원** — 실제 덮어쓰기 없이 토큰→실제경로 변환만 로그로 확인. 로그에 `[DRYRUN]` 표시가 보여야 한다.

4. **실제 복원(샌드박스)** — 별도 폴더로 복원해 덮어쓰기 정책과 정착 확인.

5. **정리** — 임시 BackupRoot와 로그 삭제.

## 주의

- 사용자 실제 폴더를 대상으로 테스트하지 않는다.
- 복원은 항상 드라이런을 먼저 돌린다.
- 모든 결과는 `<BackupRoot>\logs\` 로그로 교차 확인한다.
