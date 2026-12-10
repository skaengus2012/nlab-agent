# 요구사항 분석: [Feature] Auto-enable the Claude design plugin in _design worktrees (#41)

- Issue: https://github.com/skaengus2012/nlab-agent/issues/41
- 상위 issue: 없음
- Labels: platform, configuration
- 생성일: 2026-12-11
- 최종 수정일: 2026-12-11
- Analysis Baseline: 2026-12-10T16:10:02Z

## 배경 및 문제
일부 worktree는 디자인 작업에만 사용하며, Claude Code의 `design@knowledge-work-plugins` plugin은 그곳에서만 활성화해야 한다. 현재는 worktree마다 수동으로 설정해야 한다.

- `claude plugin install --scope local`이 `.claude/settings.local.json`을 worktree가 아닌 main checkout 루트에 쓰는 경우가 있어, 이후 파일을 옮겨야 한다 (Claude Code 2.1.341에서 관찰).
- 수동 설정을 모든 worktree와 모든 머신에서 반복해야 한다.
- 이 절차를 공용 `create-worktree` skill에 넣으면 Claude 전용 지침이 다른 agent에게도 노출된다.

## 목표
`_design`으로 끝나는 새 worktree에서 design plugin이 수동 작업 없이 활성화되도록 한다. 대상 프로젝트의 커밋 파일과 다른 agent platform에는 영향을 주지 않는다.

## 범위
### In Scope
- `platforms/claude/` 하위의 git `post-checkout` hook.
- `platforms/claude/setup.sh`에 hook 설치 옵션 추가.
- `README.md` 등 설명란에 해당 옵션 문서화.

### Out of Scope
- 새 clone에서의 동작 (사용자 결정, 2026-12-11).
- 다른 agent platform(`antigravity`, `codex`) 변경.
- 대상 프로젝트의 커밋된 파일 변경.

## 기능 요구사항
| ID | 요구사항 | 출처 |
|----|----------|------|
| FR-1 | `platforms/claude/` 하위에 git `post-checkout` hook을 추가한다. | Body |
| FR-2 | hook은 디렉터리 이름이 `_design`으로 끝나는 새 worktree에서만 동작한다. | Body; 사용자 결정으로 clone 제외 (2026-12-11) |
| FR-3 | hook은 해당 디렉터리에 plugin을 활성화한 `.claude/settings.local.json`을 작성한다. | Body |
| FR-4 | `.claude/settings.local.json`이 이미 있으면 덮어쓰지 않는다. | Body |
| FR-5 | 설정 파일은 대상 프로젝트의 커밋 파일을 바꾸지 않고 untracked 상태를 유지한다 (예: `.git/info/exclude`). | Body |
| FR-6 | 머신에 plugin이 설치되어 있지 않으면, hook은 설치하고 user scope에서는 비활성화 상태로 두는 명령어를 출력한다. 이 경우에도 설정 파일은 작성한다. | Body; 권장안 승인 (2026-12-11) |
| FR-7 | `platforms/claude/setup.sh`에 지정한 프로젝트에 hook을 설치하는 옵션을 추가한다. | Body |
| FR-8 | 설치 옵션은 기존 `post-checkout` hook을 덮어쓰지 않는다. 건너뛰고, 직접 추가할 호출 방법을 안내한다. 이 옵션이 설치한 hook(표식 주석으로 식별)만 재실행 시 갱신한다. | Body; 권장안 승인 (2026-12-11) |
| FR-9 | `README.md`에 해당 옵션을 문서화한다. | Body |
| FR-10 | 사용자나 다른 LLM이 setup할 때 잘 사용할 수 있도록 설명을 충실히 작성한다. 위치는 `README.md`(용도, 설치 명령, 이름 조건, 기기·프로젝트별 설치, 기존 worktree 미적용, plugin 미설치 시 절차, 제거 방법), `setup.sh --help`(옵션, 경로 인자, 예시), `AGENTS.md`의 Claude Code 항목(한 줄 안내)이며, hook의 출력에는 무엇이 없고 어떤 명령을 실행할지 적는다. | 대화 중 사용자 요청 (2026-12-11); 권장안 승인 (2026-12-11) |
| FR-11 | 프로젝트의 `core.hooksPath`가 기본 hook 디렉터리를 벗어나면 `post-checkout`을 설치하지 않는다. 대신 hook을 기본 hook 디렉터리에 `nlab-agent-design-hook`으로 복사하고, 경고와 그 경로, 직접 추가할 호출 줄을 출력한다. 기본 디렉터리를 가리키는 값이면 평소대로 설치한다. | 권장안 승인 (2026-12-11); PR #42 리뷰 |
| FR-12 | 설치 옵션은 `--design-hook <PROJECT_PATH>`이며 경로는 필수다. `--all`과 기본 실행에는 포함하지 않는다. | 권장안 승인 (2026-12-11) |
| FR-14 | plugin 설치 여부는 `claude plugin list --json`에 `design@knowledge-work-plugins`의 `user` scope 항목이 있는지로 판별한다. | 권장안 승인 (2026-12-11) |
| FR-15 | `claude` CLI가 없거나 확인에 실패해도 hook은 성공(exit 0)으로 끝난다. | 권장안 승인 (2026-12-11) |

## 비기능 요구사항
| ID | 요구사항 | 출처 |
|----|----------|------|
| NFR-1 | 다른 agent platform에는 영향을 주지 않는다. | Body |

## 인수 조건
- [ ] hook이 설치된 프로젝트에서 이름이 `_design`으로 끝나는 새 worktree를 만들면, 그 worktree에 plugin이 활성화된 `.claude/settings.local.json`이 생긴다 (FR-1, FR-2, FR-3).
- [ ] `_design`으로 끝나지 않는 디렉터리, 또는 기존 worktree에서의 checkout에서는 아무것도 바뀌지 않는다 (FR-2).
- [ ] 이미 있는 `.claude/settings.local.json`은 내용이 바뀌지 않는다 (FR-4).
- [ ] 생성된 설정 파일은 `git status`에 나타나지 않고, 대상 프로젝트의 커밋 파일은 변경되지 않는다 (FR-5).
- [ ] plugin이 없는 머신에서는 설치 및 user scope 비활성화 명령어가 출력되고 설정 파일도 작성된다 (FR-6, FR-14).
- [ ] `setup.sh`의 새 옵션으로 hook이 설치되며, 기존 `post-checkout` hook은 보존된다. 재실행하면 이 옵션이 설치한 hook만 갱신된다 (FR-7, FR-8, FR-12).
- [ ] `README.md`에 옵션이 설명되어 있다 (FR-9).
- [ ] 사용자나 LLM이 설명만 보고 올바른 명령으로 setup할 수 있다 (FR-10).
- [ ] `core.hooksPath`가 기본 hook 디렉터리를 벗어난 프로젝트에는 `post-checkout`이 설치되지 않고, helper 복사본의 경로와 호출 줄이 안내된다. 기본 디렉터리를 가리키면 설치된다 (FR-11).
- [ ] 기본 실행과 `--all`은 hook을 설치하지 않는다 (FR-12).
- [ ] `claude` CLI가 없어도 `git worktree add`가 성공한다 (FR-15).
- [ ] `README.md`, `setup.sh --help`, `AGENTS.md`에 FR-10의 설명이 있다 (FR-10).
- [ ] `antigravity`, `codex` 설정의 동작은 바뀌지 않는다 (NFR-1).

## 영향 범위
- `platforms/claude/setup.sh`: 현재 옵션은 `--global`, `--project`, `--all`(기본), `--help`이다. 알 수 없는 첫 번째 인자는 프로젝트 경로로 처리한다.
- `platforms/claude/`: 현재 `setup.sh`, `link_skills.sh`, `skills/`만 있고 git hook은 없다.
- `README.md`: "🤖 Claude Code" 섹션이 setup 옵션을 설명한다.
- `tests/`: 현재 `permissions-apply.test.sh`만 있다.

## Open Questions
N/A (변경 이력 참고).

## 충돌 및 참고 사항
comment와 상위 issue가 없으므로 요구사항은 issue 본문에서 가져왔다. issue 본문은 "새 worktree 또는 clone"을 명시하지만, 사용자가 clone을 범위에서 제외했다. 프로젝트별로 설치한 hook은 `git clone`에서 실행되지 않기 때문이다 (git 2.54.0에서 확인). 나중 결정이 우선한다.

---

## Change History
| Date | Change | Source |
|------|--------|--------|
| 2026-12-11 | 최초 작성 | Body |
| 2026-12-11 | clone을 범위에서 제외 (FR-2 수정, 인수 조건 1개 삭제, clone 관련 Open Question 해결) | 대화 중 사용자 결정 |
| 2026-12-11 | FR-10(설명 충실화)과 인수 조건, 관련 Open Question 추가 | 대화 중 사용자 요청 |
| 2026-12-11 | 권장안 승인: FR-6, FR-8, FR-10 구체화, FR-11~FR-15와 인수 조건 추가, 기존 Open Question 5개 해결, 검증 항목 1개 추가 | 대화 중 사용자 결정 |
| 2026-12-11 | Open Question 해결: user scope에서 비활성화한 plugin이 worktree의 설정 파일만으로 켜지는 것을 확인 (Claude Code 2.1.341) | 임시 저장소 검증 |
| 2026-12-11 | PR #42 리뷰 반영: 수동 호출은 대상 저장소에 복사한 `nlab-agent-design-hook`을 사용 (FR-8, FR-11), `core.hooksPath`는 기본 디렉터리를 벗어날 때만 설치 거부 (FR-11), symlink인 `.claude`와 tracked 설정 파일에는 쓰지 않음 (FR-3, FR-4), ignore할 수 없으면 경고 (FR-5) | PR #42 리뷰 |
| 2026-12-11 | 과잉 구현 정리: FR-13(setup의 plugin 설치 질문) 철회, husky 전용 안내와 `core.hooksPath` 설정 출처 표시 제거 | 사용자 결정 (Opus 검토) |
