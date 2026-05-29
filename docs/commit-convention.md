# 커밋 규칙 (Conventional Commits)

커밋 메시지는 [Conventional Commits](https://www.conventionalcommits.org) 형식을 따른다. **타입 접두사는 영어, 요약과 본문은 한국어**로 작성한다.

## 형식

```
<type>: <한국어 요약>

<선택: 한국어 본문 — "왜" 변경했는지 설명>
```

- 요약은 50자 이내, 마침표로 끝내지 않는다.
- 본문은 무엇(what)보다 **왜(why)** 를 적는다. 코드만 보면 알 수 있는 내용은 생략.

## 타입 목록

| 타입 | 용도 |
|------|------|
| `feat` | 새 기능 추가 |
| `fix` | 버그 수정 |
| `docs` | 문서 변경 (CLAUDE.md, docs/ 등) |
| `refactor` | 동작 변화 없는 코드 구조 개선 |
| `test` | 테스트/검증 스크립트 추가·수정 |
| `chore` | 빌드/설정/잡무 (settings.json, .gitignore 등) |
| `style` | 포맷·들여쓰기 등 비기능 변경 |

## 예시

```
feat: 사용자 파일 백업 카테고리 추가

Desktop/Documents/Pictures 등을 경로 토큰으로 저장하도록 구현.
새 PC 사용자명이 달라도 복원되도록 %USERPROFILE% 기준으로 기록한다.
```

```
fix: 경로 토큰 치환 시 대소문자 비교 오류 수정
```

```
docs: 아키텍처 문서에 manifest 스키마 추가
```

```
chore: PowerShell/git 명령 권한 allowlist 구성
```

## 스코프(선택)

필요 시 `type(scope):` 형태로 범위를 명시할 수 있다.

```
feat(backup): winget export 연동 추가
fix(restore): 드라이런에서 실제 복사가 일어나던 문제 수정
```
