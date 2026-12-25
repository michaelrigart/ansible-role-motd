# Standard CI and Galaxy release for the motd role

> **For agentic workers:** the line's own session does these tasks in order (superpowers:executing-plans);
> they are small and build on each other. Steps use checkboxes for tracking.

**Status:** Implemented by the pull request from `feat/standard-ci`; Task 4 runs on that pull request

**Goal:** the motd role runs the standard CI and is ready to publish on Galaxy from a tag.

**Spec:** [One standard CI and Galaxy release for the 26 roles][spec], step 5, in
`michaelrigart/ansible-role-aliases`, signed by Michael in `609a894`.

**Special here:** today's `tests/run.sh` runs inside the container. It becomes `tests/cases.sh`, and a new
`tests/run.sh` starts the container from the host. The tests need only ansible-core, no collections.

[spec]: https://github.com/michaelrigart/ansible-role-aliases/blob/609a894b6ab9e0be755699931f11b58093425dab/docs/superpowers/specs/2026-12-25-standard-ci-design.md

## Global constraints

- `.github/workflows/ci.yml`, `tests/lint.sh` and `.ansible-lint` equal those of
  `ansible-role-aliases` byte for byte: its `main` once merged, `origin/feat/standard-ci` until then.
- Pins, exactly: `ansible-core==2.21.7`, `ansible-lint==26.11.1`, `cryptography==50.0.2`. No other
  dependency.
- `tasks`, `defaults` and the assertions in the tests do not change.
- Every YAML file directly in `tests/` is a playbook.
- No tag is pushed, and nothing here reads the Galaxy key.
- The role's tests in containers run on GitHub only, on the pull request. Locally only checks without a
  container run: `tests/lint.sh`, shell syntax and metadata.

## Review focus

1. A check that fails inside the container: `tests/run.sh` exits non-zero on the host (Task 4).
2. No check of today's workflow or script is lost (the table below).
3. The copied files are still equal to those of aliases right before the pre-merge review (Task 2).

## Task 1: One entry point for the tests

**Depends on:** nothing

**Files:** rename `tests/run.sh` to `tests/cases.sh`; create `tests/run.sh`; modify
`tests/requirements.txt`, `README.md`

**Interfaces:** produces `tests/run.sh <image>`, run on the host, exit 0 only when every check passes in a
fresh container of that image. Without an image it prints `usage: tests/run.sh <image>` and fails.

- [x] **Step 1:** Rename with `git mv`. `cases.sh` keeps its content byte for byte.
- [x] **Step 2:** Write `tests/run.sh` as in aliases: `docker run --rm`, the role mounted read-only at
  `/role`, running `/role/tests/cases.sh`.
- [x] **Step 3:** Set the three pins in `tests/requirements.txt`.
- [x] **Step 4:** `bash -n` accepts both scripts, both are executable, and `run.sh` without an argument
  prints the usage and exits non-zero.
- [x] **Step 5:** Use the new command in the README's Tests section.
- [x] **Step 6:** Commit: `Start the role's tests from the host`

## Task 2: The standard workflow and lint

**Depends on:** Task 1 (the workflow calls `tests/run.sh`)

**Files:** replace `.github/workflows/ci.yml`; create `tests/lint.sh`; `.ansible-lint` is already equal;
modify `README.md`

- [x] **Step 1:** Copy the files from aliases. `git hash-object` prints the same id for each in both
  repositories, and `tests/lint.sh` is executable.
- [x] **Step 2:** `tests/lint.sh` exits 0 with `Profile 'production' was required, and it passed`. With a
  misspelled play key in `tests/test.yml` it exits non-zero. Restore it.
- [x] **Step 3:** Use `tests/lint.sh` in the README's Tests section.
- [x] **Step 4:** Commit: `Run the standard CI and publish from a version tag`

## Task 3: Metadata

**Depends on:** nothing

**Files:** modify `meta/main.yml`, `README.md`

- [x] **Step 1:** Add `namespace: michaelrigart` as the first key of `galaxy_info`, and use
  `michaelrigart.motd` in the README's example. `MichaelRigart.` appears nowhere in `README.md`, `meta` or
  `tests`.
- [x] **Step 2:** Galaxy's importer 0.4.45, in scratch, loads the role from a folder `motd` without an
  error, and its metadata holds the namespace `michaelrigart`. On `origin/main` it holds none.
- [x] **Step 3:** `tests/lint.sh` passes.
- [x] **Step 4:** Commit: `Publish under the michaelrigart namespace`

## Task 4: On GitHub

**Depends on:** Tasks 1 to 3, the final review and Codex's approval

- [ ] **Step 1:** Push the branch and open the PR with the table below and a link to the spec. `lint`, both
  `role` jobs and `ci` are green, the log of each `role` job ends with `PASS`, and `publish` is skipped.
- [ ] **Step 2:** Push one commit in which `cases.sh` expects mode `700` instead of `755`. Both `role` jobs
  fail with `FAIL: owner or mode of 60-hello`, and `ci` is red, not skipped. Then put the branch back on
  the reviewed head with `--force-with-lease`, and wait for green.
- [ ] **Step 3:** The PR waits until aliases `v1.0.0` is published and the copied files still match.

## Old and new

| Today | Where it runs now |
|---|---|
| Syntax check of `tests/test.yml` | `tests/lint.sh`, every playbook in `tests/` |
| `ansible-lint`, profile `production`, strict, offline | `tests/lint.sh`, the same settings |
| No deprecation warning in either | `tests/lint.sh` |
| `tests/run.sh` in `ubuntu:24.04` and `debian:13`: check mode, six real runs, login's own command, no deprecation warning | `tests/cases.sh`, unchanged, started by `tests/run.sh` in both images |
| On pull requests | the same, and on pushes to `main` and version tags |
