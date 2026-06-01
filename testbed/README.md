# 테스트베드 — Windows Sandbox 복원 검증

물리 노트북 2대 없이 한 대에서 "새 PC 복원"을 현실적으로 검증한다.
Windows Sandbox(Win11 Pro 내장, 일회용 격리 환경)를 쓰므로 사용자명이 `WDAGUtilityAccount`가 되어
**경로 리매핑**(`%USERPROFILE%` → `C:\Users\WDAGUtilityAccount`)이 실제로 검증되고, 실제 환경을 오염시키지 않는다.

## 범위

- **파일/환경 복원만** 검증한다(`userFiles`, `devEnv`). winget import 는 네트워크·버전 의존이라 제외.
- **더미 데이터 시드**를 쓴다. 개인 파일을 건드리지 않고 안전·반복 가능하다.

## 전제조건 — Windows Sandbox 활성화

CPU 가상화(BIOS/UEFI)가 켜져 있어야 하며, 관리자 PowerShell 에서 기능을 활성화하고 재부팅한다.

```powershell
Enable-WindowsOptionalFeature -FeatureName "Containers-DisposableClientVM" -All -Online
```

`New-Testbed.ps1` 이 활성 여부를 자동 점검하고, 비활성이면 위 명령을 안내한 뒤 중단한다.

## 흐름

```
[호스트] seed-testdata.ps1   → 더미 프로필로 백업 번들 생성 (testbed\_bundle)
[호스트] New-Testbed.ps1     → sandbox.wsb 동적 생성 + 샌드박스 실행 (도구/번들 RO 마운트)
[샌드박스] bootstrap.ps1      → 번들 복사 → 드라이런 복원 → (확인) → 실제 복원 → 결과 확인
```

## 단계별 사용법

### 1. 백업 번들 생성 (호스트)

```powershell
powershell -ExecutionPolicy Bypass -File testbed\seed-testdata.ps1
```

- `testbed\_fakeprofile\` 에 더미 데이터(Desktop\hello.txt, Documents\memo.txt, data.csv, .gitconfig)를 만든다.
- 환경변수를 이 가짜 프로필로 오버라이드한 뒤 `userFiles`, `devEnv` 를 `testbed\_bundle` 로 백업한다.
- 결과: tokenPath 가 `%USERPROFILE%\...` 로 저장되어 어느 PC 에서도 복원 가능한 번들이 된다.
- 확인: `testbed\_bundle\manifest.json` 과 더미 파일 번들 생성.

### 2. 샌드박스 실행 (호스트)

```powershell
powershell -ExecutionPolicy Bypass -File testbed\New-Testbed.ps1
```

- `sandbox.wsb` 를 현재 경로 기준으로 생성한다(머신별 절대경로 문제 회피).
- 마운트: 도구 `D:\windows_migration` → `C:\tool` (RO), 번들 `testbed\_bundle` → `C:\backup-src` (RO).
- 샌드박스 부팅 후 logon 시 `bootstrap.ps1` 이 자동 실행된다.
- 생성만 하고 직접 실행하려면 `-Launch:$false`.

### 3. 샌드박스 내 자동 복원 (자동)

`bootstrap.ps1` 이 순서대로:

1. `C:\backup-src` → `C:\backup` 복사(쓰기 영역; 로그가 여기 쌓이고 호스트 번들은 무오염).
2. **드라이런 복원** — 경로 리매핑 미리보기.
3. Y/N 확인 후 **실제 복원**(`-OverwritePolicy Overwrite`).
4. 복원 결과(Desktop/Documents/.gitconfig)와 내용 출력.
5. 대화형 셸 유지(`-NoExit`).

### 4. 검증 (샌드박스)

```powershell
Get-ChildItem C:\Users\WDAGUtilityAccount\Desktop, C:\Users\WDAGUtilityAccount\Documents
Get-Content C:\Users\WDAGUtilityAccount\.gitconfig
Get-Content C:\backup\logs\*.log   # %USERPROFILE% -> C:\Users\WDAGUtilityAccount 치환 확인
```

샌드박스 창을 닫으면 모든 흔적이 소멸한다. 호스트 번들·도구는 RO 라 오염되지 않는다.

## 생성물 (git 무시)

- `testbed\sandbox.wsb` — New-Testbed.ps1 가 생성
- `testbed\_bundle\` — seed-testdata.ps1 가 생성한 백업 번들
- `testbed\_fakeprofile\` — 더미 원본 프로필

## 비고

- winget import 검증은 이번 범위에서 제외. 추후 bootstrap 에 App Installer 설치 단계를 옵션으로 추가 가능.
- `.wsb` 의 MappedFolder 는 절대 호스트 경로만 허용하므로 정적 파일 대신 `New-Testbed.ps1` 로 생성한다.
