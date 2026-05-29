# 윈도우 노트북 마이그레이션 도구

기존 윈도우 노트북의 **물리 파일 + 환경(설치앱, 개발 설정, 브라우저/앱 설정)** 을 새 노트북으로 한 번에 옮기는 PowerShell 도구.

## 동작 모델

하나의 **백업 폴더(`BackupRoot`)** 에 번들을 만들고, 새 PC에서 같은 폴더를 가리켜 복원한다.
`BackupRoot`는 외장 디스크 / 네트워크 공유 / 클라우드 동기화 폴더 어디든 둘 수 있다(경로만 지정).

```
[기존 PC]  ──백업──▶  BackupRoot(번들)  ──복원──▶  [새 PC]
```

## 기술 스택 & 실행법

- Windows PowerShell 5.1 및 PowerShell 7+ 호환
- 실행: `powershell -ExecutionPolicy Bypass -File .\migrate.ps1`

## 디렉토리 구조

```
migrate.ps1                  # 진입점: 색상 콘솔 메뉴(백업/복원/설정보기/종료)
config\migration.config.psd1 # 백업 대상 정의(폴더, 카테고리 on/off, 제외 패턴)
modules\
  Common.psm1                # 색상 출력/로깅/경로 토큰화/확인 프롬프트
  Backup.psm1                # 카테고리별 백업 + manifest 생성
  Restore.psm1               # manifest 읽기 → 경로 치환 → 복원
docs\                        # 상세 문서 (아래 인덱스)
.claude\                     # 프로젝트 설정/스킬/서브에이전트
```

## 핵심 규칙 (요약)

상세는 [docs/development-guide.md](docs/development-guide.md) 참고.

- 함수는 `Verb-Noun` 명명, 모듈별 책임 분리
- 모든 파일 I/O·외부 명령은 `try/catch` + 로깅, 한 항목 실패해도 나머지 진행
- 경로는 항상 토큰화 함수(`ConvertTo/From-PathToken`) 경유 — **절대경로 하드코딩 금지**
- 민감 데이터(SSH 키/브라우저)는 기본 비활성 + 백업 전 경고
- 콘솔 출력은 `Common.psm1` 색상 헬퍼만 사용(가독성 일관성)
- 복원은 기본 비파괴(덮어쓰기 전 정책 적용), **드라이런 우선 검증**

## 커밋 규칙 (요약)

Conventional Commits — **타입 접두사는 영어, 요약/본문은 한국어**. 상세는 [docs/commit-convention.md](docs/commit-convention.md).

```
<type>: <한국어 요약>
```

타입: `feat`, `fix`, `docs`, `refactor`, `test`, `chore`, `style`
예: `feat: 사용자 파일 백업 카테고리 추가`

## 상세 문서 인덱스

- [docs/architecture.md](docs/architecture.md) — 백업/복원 모델, 번들 레이아웃, 경로 토큰 치환, 카테고리 정의, manifest 스키마
- [docs/development-guide.md](docs/development-guide.md) — PowerShell 명명/모듈/에러 처리/로깅/민감데이터 취급 규칙
- [docs/commit-convention.md](docs/commit-convention.md) — Conventional Commits 타입 목록과 한국어 예시
- [docs/testing.md](docs/testing.md) — 임시 BackupRoot 백업 → 드라이런 복원 → 로그 점검 검증 절차

## 알려진 한계

- `winget import`는 winget 저장소 등록 앱만 자동 설치(그 외는 `installed-apps.csv` 참고해 수동)
- 앱 "자체"가 아닌 재설치 목록을 옮김(재설치가 정석)
- 라이선스/로그인 상태·하드웨어 종속 설정은 이전 불가 → 재로그인/선택적 복원
