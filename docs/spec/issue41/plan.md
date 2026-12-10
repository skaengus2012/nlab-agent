# Plan: [Feature] Auto-enable the Claude design plugin in _design worktrees (#41)

- Issue: https://github.com/skaengus2012/nlab-agent/issues/41
- Requirements: docs/spec/issue41/requirements.md
- Created: 2026-12-11
- Last Updated: 2026-12-11

## Context/Goals
이름이 `_design`으로 끝나는 새 worktree에서 `design@knowledge-work-plugins` plugin이 자동으로 켜지도록, git `post-checkout` hook과 설치 옵션 `setup.sh --design-hook <PROJECT_PATH>`를 추가한다.

## Requirements
`requirements.md`의 FR-1~FR-15, NFR-1을 따른다. 핵심은 다음과 같다.
- 새 `_design` worktree에만 설정 파일을 만들고, 기존 파일과 대상 프로젝트의 커밋 파일은 바꾸지 않는다 (FR-2~FR-5).
- 기존 `post-checkout`과 `core.hooksPath`는 건드리지 않는다 (FR-8, FR-11).
- plugin이 없으면 `setup.sh`는 설치 여부를 묻고, hook은 명령어만 출력한다 (FR-6, FR-13, FR-14).
- hook은 어떤 경우에도 `git worktree add`를 실패시키지 않는다 (FR-15).

## Architecture/Design
### 파일
| 파일 | 변경 |
|------|------|
| `platforms/claude/hooks/post-checkout` | 신규. hook 본체 |
| `platforms/claude/setup.sh` | `--design-hook` 옵션, `--help` 설명 |
| `tests/design-hook.test.sh` | 신규. 임시 저장소와 가짜 `claude`로 검증 |
| `README.md`, `AGENTS.md` | 설명 추가 |

### Hook 동작
1. 첫 번째 인자(이전 HEAD)가 모두 0이 아니면 종료한다. `git worktree add`는 0을 넘긴다.
2. worktree 루트의 디렉터리 이름이 `_design`으로 끝나지 않으면 종료한다.
3. `.claude/settings.local.json`이 없을 때만 작성한다.
   ```json
   {
     "enabledPlugins": {
       "design@knowledge-work-plugins": true
     }
   }
   ```
4. 작성한 파일이 ignore되지 않으면 `git rev-parse --git-common-dir`의 `info/exclude`에 추가한다. 이미 ignore되면 아무것도 쓰지 않는다.
5. `claude plugin list --json`에 `user` scope 항목이 없으면 설치 명령어를 출력한다. 확인할 수 없으면 확인하지 못했다고 알리고 명령어를 출력한다.
6. 모든 경로에서 exit 0으로 끝난다.

### 설계 결정
- **설치는 symlink가 아닌 복사**: nlab-agent의 위치가 바뀌거나 worktree가 지워져도 hook이 동작한다. 갱신은 `--design-hook` 재실행으로 한다.
- **식별 표식**: hook 두 번째 줄의 `# nlab-agent:design-hook` 주석으로, 이 옵션이 설치한 파일인지 판별한다.
- **로직 공유**: plugin ID, 설치 판별, 설치 명령어는 hook 파일에 한 번만 정의한다. hook은 직접 실행될 때만 본 동작을 하고, `setup.sh`는 `source`해서 함수만 쓴다.
- **hook 환경 변수**: `claude`를 실행하기 전에 `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`을 unset한다.
- **질문 입력**: `read`가 EOF를 만나면 "N"으로 처리해, 입력이 없는 환경에서 설치가 진행되지 않게 한다.
- **설치 실패**: marketplace 추가, 설치, 비활성화가 실패해도 경고만 하고 hook 설치는 유지한다.

## Tasks
1. ~~설정 파일만으로 plugin이 켜지는지 검증한다.~~ (Dropped: 계획 작성 중 완료. Verification의 사전 검증 참고)
2. `tests/design-hook.test.sh`에 hook 시나리오를 먼저 작성한다: `_design` worktree, 다른 이름, 기존 설정 파일, `git switch`, ignore 처리, plugin 없음, `claude` 없음.
   - **Verify**: `bash tests/design-hook.test.sh`가 hook이 없어서 실패한다.
3. `platforms/claude/hooks/post-checkout`을 작성한다 (실행 권한 포함).
   - **Verify**: `bash tests/design-hook.test.sh`의 hook 시나리오가 모두 통과한다.
4. 설치 시나리오 테스트를 추가한다: 신규 설치, 재실행 갱신, 기존 hook 보존, `core.hooksPath`, 경로 누락, git 저장소가 아닌 경로, worktree 경로 지정, `--all`과 기본 실행에서 미설치.
   - **Verify**: 새 시나리오가 실패한다.
5. `setup.sh`에 `--design-hook` 옵션을 추가한다. 건너뛸 때는 `"<nlab-agent>/platforms/claude/hooks/post-checkout" "$@"` 호출 줄을 안내한다.
   - **Verify**: `bash tests/design-hook.test.sh`가 통과한다.
6. 설치 확인 질문 테스트를 추가하고 구현한다: `y`, `N`, EOF, 이미 설치됨, 설치 실패.
   - **Verify**: 가짜 `claude`에 기록된 호출이 기대와 같다.
7. `setup.sh --help`, `README.md`, `AGENTS.md`에 설명을 작성한다 (FR-9, FR-10). `README.md`의 제거 방법은 설치된 `post-checkout` 파일 삭제이다. `AGENTS.md`에는 한 줄만 추가한다.
   - **Verify**: `./platforms/claude/setup.sh --help`와 `grep -n design-hook README.md AGENTS.md`로 FR-10의 항목을 대조한다.
8. 실제 `claude`로 end-to-end 확인한다: 임시 저장소에 설치하고 `_design` worktree를 만든 뒤 로드된 plugin을 확인한다.
   - **Verify**: `claude -p`의 init event에 `design:*` skill이 있고, `git status`는 깨끗하다.

## Verification
- 자동: `bash tests/design-hook.test.sh`, `bash tests/permissions-apply.test.sh`. 테스트는 임시 `HOME`을 사용해 실제 설정을 바꾸지 않는다.
- 수동: Task 8. 실제 프로젝트 설치는 사용자가 요청할 때 실행한다.
- 리뷰: 완료 후 `requesting-code-review`.
- 실행하지 않는 것: 실제 plugin의 설치와 삭제. 설치 흐름은 가짜 `claude`로만 검증한다.

### 사전 검증 (2026-12-11, Claude Code 2.1.341, macOS, 임시 저장소)
user scope에서 `design` plugin이 비활성화된 상태에서, `.claude/settings.local.json`만 둔 linked worktree의 `claude -p` init event에는 `design` plugin과 `design:*` skill 7개가 있었다. 같은 저장소의 main checkout에는 없었다.

### 구현 결과 (2026-12-11, git 2.54.0, Claude Code 2.1.341, macOS)
- `bash tests/design-hook.test.sh`: 74개 통과. `bash tests/permissions-apply.test.sh`: 39개 통과 (codex CLI가 없어 execpolicy 검사는 건너뜀).
- Task 4, 6의 설치 테스트는 구현과 함께 추가했다. 이후 원래 `setup.sh`를 둔 사본에서 실행해 25개가 실패하는 것을 확인했다.
- Task 8: 임시 저장소에서 `--design-hook` 설치 후 만든 `feat_design` worktree의 `claude -p` init event에 `design:*` skill 7개가 있었고, `git status`는 깨끗했다.
- 추가 수정: `post-checkout`이 symlink이면 항상 남의 hook으로 본다 (원본을 가리키는 symlink에서 `cp`가 실패).
- 미실행: 실제 plugin 설치 흐름, `requesting-code-review`, 실제 프로젝트 설치.

---

## Change History
| Date | Change | Source |
|------|--------|--------|
| 2026-12-11 | 최초 작성. 활성화 전제를 검증해 Task 1 제외 | requirements.md, 사전 검증 |
| 2026-12-11 | Task 2~8 구현과 검증 결과 기록, symlink 처리 추가 | 구현 |
| 2026-12-11 | PR #42 리뷰 12건 반영. 호출 줄은 원본이 아닌 대상 저장소의 helper 복사본을 사용. `bash tests/design-hook.test.sh` 104개 통과 | PR #42 리뷰 |
