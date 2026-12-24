# Modernize the motd role: implementation plan

**Status:** In progress. Tasks 1 to 3 are built; do not run them again. Open: decision 2 of the spec (the
check starts with login's `env -i` command, `60-hello` exits 1 when it sees `MOTD_TEST_ENVIRONMENT`, and
`run.sh` exports that variable and runs its own login command with `env -i` too; case 0 also compares
content, owner and mode), and Task 3 step 4.

**Goal:** The role passes real runs, syntax check and lint on current Ansible, and CI proves it.

**Architecture:** One shell script, `tests/run.sh`, runs the role for real inside a system container
and holds every behavioural assertion. The workflow and a local run both call that script. Syntax
check and lint run separately, from versions pinned in `tests/requirements.txt`.

**Tech stack:** ansible-core 2.21.3, ansible-lint 26.11.1, cryptography 50.0.1, bash, Docker, GitHub
Actions with `actions/checkout` v7.0.1.

**Spec:** `docs/superpowers/specs/2026-12-24-modernize-motd-role-design.md`

**Execution:** inline by the line's own session: the tasks are small and build on each other.

## Global constraints

- Variables stay `motd_path` (`/etc/update-motd.d`), `motd_additional_files` and `motd_remove_files`.
- `with_items` stays. No lint rule is switched off for the repository; the one inline exception is
  `role-name[path]` in `tests/test.yml`.
- No deprecation warning from Ansible or a Python library: neither `DEPRECATION WARNING` nor
  `DeprecationWarning` may appear in any output.
- The licence text in `meta/main.yml` stays `GPLv3`.

## Review focus

- **Check mode.** `ansible-playbook --check` on a fresh host should pass and leave the host as it was.
  Pinned in Task 1, case 0.
- No other uncovered input was found: nested lists, single names, empty names and unset lists are in
  the spec's cases, and both systems ship `/etc/update-motd.d` in `base-files`.

---

### Task 1: The role runs on both systems

**Depends on:** none

**Files:**
- Create: `tests/run.sh` (executable), `tests/requirements.txt`, `tests/files/60-hello`,
  `tests/files/61-nested`, `tests/files/org.example-broken`
- Modify: `tests/test.yml`, `tests/inventory`, `tasks/main.yml`, `defaults/main.yml`

**Interfaces:**
- Produces: `docker run --rm -v "$PWD:/role:ro" <image> /role/tests/run.sh`, exit 0 on success and
  1 with a `FAIL: <reason>` line; `tests/requirements.txt` with the three Python pins.

- [x] **Step 1: Write the test.** `tests/inventory` is `localhost ansible_connection=local`.
  `tests/test.yml` loads the role from `{{ playbook_dir }}/..` with `become: true`, and sets
  `motd_additional_files: [[60-hello], 61-nested]` and `motd_remove_files: [10-help-text, 10-uname]`.
  `60-hello` prints `hello from the motd role`, `61-nested` prints `nested file from the motd role`,
  `org.example-broken` prints `broken script ran` and exits 1. `run.sh` installs `python3-venv`, then `ansible-core` in a virtual
  environment with `tests/requirements.txt` as pip constraints, puts an executable `90-unrelated` that
  the role never names in `/etc/update-motd.d`, and runs `tests/test.yml` for each case.
  "Check" is the task `Check that the motd scripts run`:

  | Case | Extra variables or option | Asserted |
  |---|---|---|
  | 0 | `--check` | exit 0; `/etc/update-motd.d` lists the same files as before |
  | 1 | none | exit 0; recap `changed=2`; check `ok`; both added files `root:root 755`; both stock names absent; `run-parts --lsbsysinit /etc/update-motd.d` prints both texts |
  | 2 | none | exit 0; recap `changed=0`; check `skipping` |
  | 3 | add `[]`, remove `60-hello`, a string and not a list | exit 0; recap `changed=1`; check `ok`; `60-hello` absent |
  | 4 | add `org.example-broken`, a string and not a list, remove `[]` | exit not 0; the last task started is the check; the output has `broken script ran` |
  | 5 | add null, remove null | exit 0; recap `changed=0`; `61-nested` and `90-unrelated` still there |
  | 6 | add `["", 60-hello]`, remove `["", 61-nested, org.example-broken]`, which also clears the broken script of case 4 | exit 0; recap `changed=2`; `60-hello` there, both removed names absent, `90-unrelated` still there |
  | all | | no deprecation warning in the output |

- [x] **Step 2: See it fail on the unmodified role.** Run the command above for `ubuntu:24.04` and
  `debian:13`, both at once. Expected: `FAIL` in case 0 or 1, `No filter named 'changed'`.
- [x] **Step 3: Change the role.** `defaults/main.yml` gains both lists as `[]`. `tasks/main.yml`:
  - `Copy additional files for motd`: `ansible.builtin.copy`, mode `"0755"`, registers
    `motd_added_files`.
  - `Remove files from motd`: `ansible.builtin.file`, registers `motd_removed_files`.
  - Both keep `with_items` and have `when: item is truthy`.
  - `Check that the motd scripts run`: `ansible.builtin.command` with
    `argv: [run-parts, --lsbsysinit, "{{ motd_path }}"]`,
    `when: motd_added_files is changed or motd_removed_files is changed`, `changed_when: false`.
- [x] **Step 4: See it pass** on both systems, both at once. Expected: exit 0, `PASS` for each case.
- [x] **Step 5: Revert checks,** each on a scratch copy, one system is enough: a plain `loop` fails
  case 0; no `changed_when` fails case 1; no `when` on the check fails case 2; the check without its
  removal half fails case 3; without `--lsbsysinit` fails case 4; without `is truthy` on either step fails case 5; null lists
  turned into empty ones, without `is truthy`, fail case 6.
- [x] **Step 6: Commit** `Make the role run on current Ansible`.

### Task 2: Metadata, lint and README

**Depends on:** Task 1

**Files:**
- Create: `.ansible-lint`
- Modify: `meta/main.yml`, `README.md`

- [x] **Step 1: Write the check.** `.ansible-lint` sets `profile: production`, `strict: true` and
  `offline: true`. Run
  in a `python:3.13-slim-trixie` container with `tests/requirements.txt` installed:
  `ansible-lint` and `ansible-playbook -i tests/inventory tests/test.yml --syntax-check`.
  Expected: lint fails on `meta/main.yml` (`categories`).
- [x] **Step 2: Fix the metadata.** `min_ansible_version: "2.21"`; platforms Ubuntu `noble` and
  Debian `trixie`; `galaxy_tags: [system]` in place of `categories`; the rest unchanged.
- [x] **Step 3: See both commands exit 0** with no deprecation warning.
- [x] **Step 4: Update `README.md`:** requirements (ansible-core 2.21, Ubuntu 24.04, Debian 13); a
  table of the three variables with default and meaning; an example with both lists; the pitfalls
  from the spec's Design section; the four behaviour changes; the test and lint commands.
- [x] **Step 5: Commit** `Update metadata, lint configuration and README`.

### Task 3: CI on every pull request

**Depends on:** Task 1, Task 2

**Files:**
- Create: `.github/workflows/ci.yml`

- [x] **Step 1: Write the workflow.** `on: pull_request`, `permissions: contents: read`, every job on
  `ubuntu-24.04`, `actions/checkout` at `3d3c42e5aac5ba805825da76410c181273ba90b1` with
  `persist-credentials: false`, bash with `pipefail`.
  - `static`: installs `tests/requirements.txt` in a virtual environment; runs the syntax check and
    `ansible-lint`; fails when either exits non-zero or prints a deprecation warning.
  - `role`: matrix `ubuntu:24.04` and `debian:13`, `fail-fast: false`, runs Task 1's command.
- [x] **Step 2: Check it locally.** `ansible-lint` checks the workflow only as YAML, so also validate
  it against `https://json.schemastore.org/github-workflow.json` with the `jsonschema` library that
  `ansible-lint` installs; an unknown job key must make that check fail. The `static` job's commands
  pass in the container of Task 2, and fail when the `cryptography` pin is replaced by 51.0.1 (the
  revert check for the deprecation gate).
- [x] **Step 3: Commit** `Add a CI workflow`.
- [ ] **Step 4: After the PR is open,** all three jobs are green on it.
