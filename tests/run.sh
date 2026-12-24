#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
motd=/etc/update-motd.d
check='Check that the motd scripts run'
login=(/usr/bin/env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
  run-parts --lsbsysinit "$motd")
log=$(mktemp)

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

play() {
  local status=0
  /opt/ansible/bin/ansible-playbook -i inventory test.yml "$@" 2>&1 | tee "$log" || status=$?
  if grep -qE 'DEPRECATION WARNING|DeprecationWarning' "$log"; then
    fail "deprecation warning"
  fi
  return "$status"
}

changed() { grep -q "changed=$1 " "$log" || fail "expected $1 changed tasks"; }
checked() { grep -A1 "$check" "$log" | grep -q "^$1:" || fail "expected the check to be '$1'"; }
present() { [[ -f $motd/$1 ]] || fail "$1 is missing"; }
absent() { [[ ! -e $motd/$1 ]] || fail "$1 is still there"; }
files() { stat -c '%n %U:%G %a' "$motd"/* && sha256sum "$motd"/*; }

export DEBIAN_FRONTEND=noninteractive MOTD_TEST_ENVIRONMENT=set
apt-get -qq update
apt-get -qq install -y python3-venv >/dev/null
python3 -m venv /opt/ansible
/opt/ansible/bin/pip -q install -c requirements.txt ansible-core

printf '#!/bin/sh\necho unrelated\n' >"$motd/90-unrelated"
chmod 755 "$motd/90-unrelated"

echo "== 0: check mode changes nothing"
before=$(files)
play --check || fail "check mode failed"
[[ $(files) == "$before" ]] || fail "check mode changed $motd"

echo "== 1: first run"
play || fail "the play failed"
changed 2
checked ok
for file in 60-hello 61-nested; do
  [[ $(stat -c '%U:%G %a' "$motd/$file") == 'root:root 755' ]] || fail "owner or mode of $file"
done
absent 10-help-text
absent 10-uname
shown=$("${login[@]}")
[[ $shown == *'hello from the motd role'* ]] || fail "60-hello is not shown"
[[ $shown == *'nested file from the motd role'* ]] || fail "61-nested is not shown"

echo "== 2: second run"
play || fail "the play failed"
changed 0
checked skipping

echo "== 3: only a removal, given as a string"
play -e '{"motd_additional_files": [], "motd_remove_files": "60-hello"}' || fail "the play failed"
changed 1
checked ok
absent 60-hello

echo "== 4: only an addition, given as a string, that exits 1"
if play -e '{"motd_additional_files": "org.example-broken", "motd_remove_files": []}'; then
  fail "a broken script did not fail the play"
fi
[[ $(grep '^TASK' "$log" | tail -n 1) == *"$check"* ]] || fail "the play failed outside the check"
grep -q 'broken script ran' "$log" || fail "the broken script did not run"

echo "== 5: both lists left empty"
play -e '{"motd_additional_files": null, "motd_remove_files": null}' || fail "the play failed"
changed 0
present 61-nested
present 90-unrelated

echo "== 6: an empty name beside valid ones"
play -e '{"motd_additional_files": ["", "60-hello"],
          "motd_remove_files": ["", "61-nested", "org.example-broken"]}' || fail "the play failed"
changed 2
present 60-hello
absent 61-nested
absent org.example-broken
present 90-unrelated

echo "PASS"
