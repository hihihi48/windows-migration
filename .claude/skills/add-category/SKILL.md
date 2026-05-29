---
name: add-category
description: 마이그레이션 도구에 새 백업/복원 카테고리를 일관되게 추가할 때 사용. config 등록부터 Backup/Restore 함수, 메뉴 노출, 검증까지 표준 절차를 안내한다.
---

# 새 백업/복원 카테고리 추가

마이그레이션 도구에 새 카테고리(예: "특정 앱 설정", "폰트", "예약 작업")를 추가할 때 아래 순서를 그대로 따른다. 어느 한 단계라도 빠지면 백업/복원이 어긋난다.

## 절차

1. **config 등록** — `config\migration.config.psd1`
   - 카테고리 키, 표시 이름, 기본 on/off, 대상 경로(토큰 형태), 제외 패턴을 추가한다.
   - 민감 데이터면 기본 off로 둔다.

2. **Backup 함수** — `modules\Backup.psm1`
   - `Backup-<Category>` 함수를 추가한다. 대상 경로를 `ConvertTo-PathToken`으로 토큰화해 manifest `items`에 기록하고, 실제 파일은 번들 하위 폴더로 복사한다.
   - `try/catch` + `Write-Log`로 감싸고, 실패해도 다른 카테고리 진행을 막지 않는다.

3. **Restore 함수** — `modules\Restore.psm1`
   - `Restore-<Category>` 함수를 추가한다. manifest의 `tokenPath`를 `ConvertFrom-PathToken`으로 새 PC 경로로 풀고, 덮어쓰기 정책(건너뛰기/덮어쓰기/이름변경)과 `-DryRun`을 반드시 존중한다.

4. **manifest 반영**
   - 백업 시 `categories` 배열과 `items`에 새 카테고리가 들어가는지 확인한다.

5. **메뉴 노출** — `migrate.ps1`
   - 카테고리 토글 목록에 새 항목을 추가하고, 색상 헬퍼로 표시한다.

6. **검증** — `docs/testing.md` 절차
   - 임시 BackupRoot로 백업 → 드라이런 복원으로 경로 치환 확인 → 실제 복원 확인.

## 체크리스트

- [ ] config에 키/경로/기본값 추가
- [ ] Backup 함수 (토큰화 + 로깅 + try/catch)
- [ ] Restore 함수 (토큰 복원 + 덮어쓰기 정책 + DryRun)
- [ ] manifest에 반영 확인
- [ ] 메뉴에 노출
- [ ] 임시 폴더로 백업→드라이런→복원 검증
- [ ] 민감 데이터면 기본 off + 경고
