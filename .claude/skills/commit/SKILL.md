---
name: commit
description: 이 프로젝트에서 git 커밋을 만들 때 사용. 변경사항을 분석해 Conventional Commits 규칙(타입 영어 + 한국어 요약/본문)에 맞는 커밋 메시지를 작성한다.
---

# 커밋 작성 (Conventional Commits / 한국어)

이 프로젝트의 커밋 규칙에 맞춰 커밋한다. 전체 규칙은 `docs/commit-convention.md` 참고.

## 절차

1. `git status`, `git diff`(스테이징/언스테이징), 최근 `git log`를 병렬로 확인한다.
2. 변경의 성격을 파악해 타입을 정한다: `feat`(새 기능), `fix`(버그), `docs`(문서), `refactor`(구조 개선), `test`(검증), `chore`(설정/잡무), `style`(포맷).
3. 메시지를 작성한다.
   - 형식: `<type>: <한국어 요약>` (요약 50자 이내, 마침표 없음)
   - 본문은 한국어로 **왜** 변경했는지 설명(필요 시).
4. 관련 파일만 명시적으로 stage 한다(`git add <files>`). `.env`·키 등 민감 파일은 제외.
5. HEREDOC으로 커밋한다.

## 예시

```
feat: 사용자 파일 백업 카테고리 추가

Desktop/Documents/Pictures를 경로 토큰으로 저장해
새 PC 사용자명이 달라도 복원되도록 했다.
```

```
chore: PowerShell/git 명령 권한 allowlist 구성
docs: 아키텍처 문서에 manifest 스키마 추가
fix: 경로 토큰 치환 시 대소문자 비교 오류 수정
```

## 주의

- 사용자가 명시적으로 요청할 때만 커밋한다.
- `git push`/force는 이 프로젝트 권한에서 차단되어 있으므로 사용자에게 확인받는다.
- 민감 데이터(SSH 키, 백업 산출물)는 `.gitignore`로 제외되어 있어야 한다.
