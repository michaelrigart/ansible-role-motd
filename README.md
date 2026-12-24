Ansible motd Role
==================

An ansible role for configuring motd.

Requirements
------------

- ansible-core 2.21 or later
- Ubuntu 24.04 or Debian 13

Role Variables
--------------

| Variable | Default | Meaning |
|---|---|---|
| `motd_additional_files` | `[]` | Motd scripts to copy to the remote host, found in the playbook's `files` directory |
| `motd_remove_files` | `[]` | Names of motd scripts to remove from the remote host |
| `motd_path` | `/etc/update-motd.d` | Existing directory that holds the motd scripts |

Example Playbook
----------------

```yaml
- hosts: servers
  roles:
    - role: MichaelRigart.motd
      become: true
      motd_additional_files:
        - 60-welcome
      motd_remove_files:
        - 10-help-text
```

Good to know
------------

- Login ignores a script with a capital letter or an extension in its name, such as `60-Welcome` or
  `60-welcome.sh`. Use lowercase letters, digits, `-` and `_`, and start with a letter or a digit.
- Login reads only `/etc/update-motd.d`. Scripts in another `motd_path` are not shown.
- When one script fails, login keeps showing the old motd. The role therefore runs all scripts after
  it changed one, and fails when a script fails. A later run that changes nothing does not repeat
  this check.

Changes from earlier versions
-----------------------------

- ansible-core 2.21 is the minimum, and only Ubuntu 24.04 and Debian 13 are supported.
- The last task only checks the scripts and no longer reports a change.
- That check runs exactly the scripts that login runs: names such as `org.example-hello` are now
  included, and names with a capital letter no longer are. Like login, it gives the scripts no
  variables such as `TERM` or `HOME`. A script that needs one fails the play.
- Both lists have a default in this role, which wins over a value in another role's `defaults`. Set
  them in the inventory, in the playbook or in that role's `vars`.
- An empty name, or a list left without a value, is skipped. An empty `motd_remove_files:` used to
  remove the whole directory.

Tests
-----

Run the role in a container, once for each supported system:

```sh
docker run --rm -v "$PWD:/role:ro" ubuntu:24.04 /role/tests/run.sh
docker run --rm -v "$PWD:/role:ro" debian:13 /role/tests/run.sh
```

Check the syntax and lint, in a virtual environment:

```sh
python3 -m venv /tmp/motd-tools
. /tmp/motd-tools/bin/activate
pip install -r tests/requirements.txt
ansible-playbook -i tests/inventory tests/test.yml --syntax-check
ansible-lint
```

License
-------

GPLv3

Author Information
------------------

Michaël Rigart <michael@netronix.be>
