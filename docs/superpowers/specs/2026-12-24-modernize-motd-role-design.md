# Modernize the motd role

**Status:** Implemented in [PR #1](https://github.com/michaelrigart/ansible-role-motd/pull/1)
**Sign-off:** Michael, 2026-12-24: "I follow your recommendations", asked whether he signs off on this
spec, including the added `cryptography` 50.0.1 dependency for CI
**Size:** about 110 lines of non-test code, added plus deleted: `tasks/`, `defaults/` and `meta/`
(about 60), the workflow and lint configuration (about 50). Tests add about 80. One increment.

## Summary

- **Goal.** The role works on current Ansible and current systems, with the same variables.
- **Today.** It passes `--syntax-check` on ansible-core 2.21.3 but fails every real run on Ubuntu
  24.04 and Debian 13, in its last step: `No filter named 'changed'`.
- **Done when.** The role passes a real run on both systems, syntax check and `ansible-lint` are
  clean, and GitHub Actions runs all of that on every PR.
- **Michael's choices.** Keep the last step, as a check run the way login does. Support only Ubuntu
  24.04 and Debian 13. Run the role for real in CI. Use the CI dependencies named below, which now
  include a fourth: `cryptography`, pinned because its newest release prints a deprecation warning.

## Mandate

- **Goal.** Bring the role up to date with ansible 14.2 / ansible-core 2.21, correct on Ubuntu 24.04
  and Debian 13, keeping its public variables and behaviour unless the current systems force a change.
- **Done when.**
  1. `tests/run.sh` passes in an `ubuntu:24.04` and a `debian:13` container (the cases under Tests).
  2. `ansible-playbook -i tests/inventory tests/test.yml --syntax-check` and `ansible-lint` exit 0,
     and neither prints a deprecation warning, from Ansible or from a Python library.
  3. A GitHub Actions workflow runs 1 and 2 on every pull request, and is green on this one.
- **May touch.** This repository, on `feat/modernize`. No other repository, and not `master`.
- **Increments.** One.
- **Dependencies.** For CI only; the role itself needs no collection. Each was looked up at its
  registry, is the intended project and is more than seven days old.
  - `ansible-core` 2.21.3, the version in ansible 14.2.0: https://pypi.org/project/ansible-core/
  - `ansible-lint` 26.11.1: https://pypi.org/project/ansible-lint/
  - `cryptography` 50.0.1, which ansible-core installs anyway. Its newest release, 51.0.1, prints a
    deprecation warning about code in ansible-core 2.21.3: https://pypi.org/project/cryptography/
  - `actions/checkout` v7.0.1, pinned to commit `3d3c42e5aac5ba805825da76410c181273ba90b1`:
    https://github.com/actions/checkout
  - The official `ubuntu:24.04` and `debian:13` images, by tag, so that CI tests the current point
    release: https://hub.docker.com/_/ubuntu and https://hub.docker.com/_/debian
- **Pre-authorised actions.** None.
- **Decisions I expect to make without you.**
  1. `ansible-lint` reports something new: fix the code. No rule is switched off for the repository;
     the one inline exception is the role path in `tests/test.yml`.
  2. GitHub Actions is disabled for the repository, or the token may not open the PR: park that step
     with what to click or run, and finish the rest.
  3. A stock motd script fails in a CI container for a reason unrelated to the role: change the test
     setup, not the role.

## How the motd works on the supported systems

Checked with real SSH logins in containers of both systems:

- `pam_motd` runs `run-parts --lsbsysinit /etc/update-motd.d` at every login and shows the result.
  The path is fixed inside `pam_motd`. No separate step generates the motd.
- It starts that command with `/usr/bin/env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin`,
  so the scripts get no other variable: no `TERM`, `HOME` or `LANG`.
- Login runs file names made of lowercase letters, digits, `-` and `_` that start with a letter or a
  digit. It skips a name with a capital letter or an extension, such as `60-Hello` or `60-hello.sh`.
  With `--lsbsysinit` it also runs LSB names such as `org.example-hello`. A plain `run-parts` skips
  those, and runs names with a capital letter.
- When one script exits non-zero, login keeps showing the previous motd, for every script.
- Files that belong to a package (`10-help-text`, `10-uname`) stay removed when the package is
  reinstalled, so removing them once is enough.

## Design

**`tasks/main.yml`** keeps its three steps, with full module names and a quoted mode. It also keeps
`with_items`: ansible-core 2.21 and `ansible-lint` accept it without a warning, and a plain `loop`
would break callers that pass a nested list or a single name.

1. Copy each of `motd_additional_files` to `motd_path`, owned by root, mode `0755`.
2. Remove each of `motd_remove_files` from `motd_path`.
3. Check that the motd scripts run: `run-parts --lsbsysinit <motd_path>`, started with the same
   `/usr/bin/env -i PATH=...` as login, only when step 1 or 2 changed something, and never reported as
   a change itself.

Steps 1 and 2 skip an empty name, so an unset list means that there is nothing to do.

**`defaults/main.yml`** gains `motd_additional_files: []` and `motd_remove_files: []`, which were
defaults hidden in the tasks. `motd_path` keeps its value.

**`meta/main.yml`** uses `galaxy_tags`, `min_ansible_version: "2.21"` (the only version tested), and
the platforms Ubuntu `noble` and Debian `trixie`. The licence stays as it is.

**`README.md`** documents the three variables with their defaults, the requirements, how to run the
tests, and the points a user can trip over: a file name with a capital letter or an extension is
ignored, `pam_motd` reads only `/etc/update-motd.d`, and a failing script fails the play in the run
that installs it, not in later runs that change nothing.

**`.ansible-lint`** sets the `production` profile, strict mode and offline mode, so that a plain
`ansible-lint` gives the same result locally and in CI. Offline mode fits a role without
dependencies: online, `ansible-lint` first wants to install the role under a Galaxy name, which it
derives from the author's name and the directory name.

**`.github/workflows/ci.yml`** runs on `pull_request` with a read-only token and no secrets, on the
`ubuntu-24.04` runner:

- `static`: installs `tests/requirements.txt`, runs the syntax check and `ansible-lint`, and fails on
  any deprecation warning.
- `role`: one job per system, `docker run` of `tests/run.sh` in its container. The same command works
  locally.

### Behaviour that changes

| Change | Why |
|---|---|
| The last step no longer reports "changed" | It changes nothing on the host |
| The last step passes `--lsbsysinit` | It then runs exactly the scripts that login runs: LSB names are added, names with a capital letter are left out |
| The last step runs the scripts without Ansible's environment, so one that needs `TERM` or `HOME` fails the play | Login runs them that way, and such a script freezes the motd |
| Both lists have a default in this role, which wins over a value in another role's `defaults` | Defaults belong in `defaults/main.yml`, where `motd_path` already is |
| An empty name, or a list left empty in the playbook, is skipped | `motd_remove_files:` without a value deleted the whole of `/etc/update-motd.d` |
| Minimum Ansible is 2.21, platforms are Ubuntu 24.04 and Debian 13 | Only these are tested |

The README names all six.

## Tests

`tests/run.sh` runs inside a container, installs `ansible-core` with the versions pinned in
`tests/requirements.txt`, and runs `tests/test.yml` against the container itself:

0. **Check mode:** the play succeeds, and every motd file keeps its name, content, owner and mode.
1. **First run:** the play succeeds with exactly two changed tasks (copy and remove), and the check
   ran, although `60-hello` fails when it sees a variable that `run.sh` exports. The added files, one of them in a nested list, are in place, owned by root, mode `0755`; the
   removed stock files are gone; the command that login uses, `env -i` included, prints the added scripts' text.
2. **Second run:** no task changed, and the check was skipped.
3. **Only a removal,** of a file the first run added: one task changed, and the check ran.
4. **Only an addition,** `org.example-broken`, a script that exits 1: the play fails, in the check
   step.
5. **Both lists left empty** in the playbook (null): no task changed, and the motd files are still
   there.
6. **An empty name beside a valid one,** in both lists: the valid names are copied and removed, and
   the other motd files are still there.
7. **All runs:** no deprecation warning.

What each case catches: the unmodified role and one with a plain `loop` fail on the first play. A
check that reports a change, or that passes on Ansible's environment, fails case 1. A check without
its condition fails case 2. A check that ignores removals fails case 3, and one that ignores additions
fails case 4. A role without the check fails case 1, and one with a plain `run-parts` fails case 4. A
role that does not skip an unset list fails case 5, and one that does not skip an empty name fails
case 6.

`tests/test.yml` now loads the role from its own checkout. Its old path, `../../ansible-role-motd`,
tests a different copy of the role whenever the checkout has another directory name.

## Rejected alternatives

- **Dropping the last step.** A broken script would then freeze the motd unnoticed.
- **Running the check on every play.** It would report a broken script each time, but a play that
  passes today could start to fail on a script the role never touched.
- **A handler for the check.** It moves the failure to the end of the play, away from its cause.
- **`loop` in place of `with_items`.** It changes which inputs work, and nothing requires it.
- **Molecule.** It adds dependencies for what one short script does.
- **Listing Ubuntu 26.04.** Its login behaves the same, but it was not asked for.

## Risks

- **The `cryptography` pin ages.** It is used only in CI, never on a managed host. It can go once
  CI moves to an ansible-core release that no longer triggers the warning.
- **The system images move.** A new point release can break CI without a change here. That is wanted:
  it shows that the role no longer fits the current system.

## Decisions made without you

1. **Empty names are skipped.** Found before the build: a playbook that leaves `motd_remove_files:`
   without a value, or lists an empty name, makes the role remove `/etc/update-motd.d/` itself. The
   old role does this too, before its last step fails; with that step repaired, the play would
   report success.
   - Options: leave it and report it; fail the play; skip empty names.
   - Taken: skip them, in both lists. An unset list reads as "nothing to do", no working playbook
     changes, and it costs one condition per step.
   - To reverse: remove the condition from both steps, test cases 5 and 6, and the README line.
2. **The check runs in login's empty environment.** Found in the final review: the check ran the
   scripts with Ansible's variables, and login runs them with only `PATH`. A script that ends in
   `tput sgr0` passes the check and then exits 2 at login, which freezes the motd.
   - Options: leave it and document it; start the check with the same `env -i` command as login.
   - Taken: the same command as login. The signed choice is a check "run the way login does", and
     this is the case it exists for. Tried on a copy of the role: the extended test case 1 fails
     without the change and passes with it.
   - To reverse: remove the three `env` arguments from the check, the condition in `60-hello`, the
     exported variable in `run.sh`, and the README line.
