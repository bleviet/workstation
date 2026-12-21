# SSH keys from KeePassXC

Private SSH keys live only in the KeePassXC database. The `keepassxc` role
(`features.keepassxc`, on by default for `localhost`) sets up the rest on macOS,
Debian/Ubuntu and WSL:

```
KeePassXC  →  ssh-agent at ~/.ssh/agent.sock  →  ssh / git
```

| Part | Set up by |
|---|---|
| KeePassXC | role (Homebrew cask, or apt) |
| SSH agent | macOS: role (login item); Linux and WSL: `shell` role (`ssh-agent-sock.service`) |
| Confirm dialog for keys marked "Require user confirmation" (`~/.local/bin/ssh-askpass`) | role, macOS and WSL (Windows message box); not on other Linux, where such keys are refused |
| KeePassXC options: SSH agent on, socket override, optional backup path | role, only while KeePassXC is closed |
| `~/.ssh/config` and the `.pub` files | role, from your private inventory |
| Git hooks of listed repos (`workspace_githooks`) | `workspace` role |
| Database, key file, master password, `direnv allow` | you, by hand |

## New machine

```bash
# 1. macOS: install Homebrew first. Clone this repo, then:
./bootstrap.sh --host <name in your private inventory>

# 2. Copy the KeePass database (and key file) to this machine, open a new terminal:
kp-unlock

# 3. Clone your private repo and apply its settings:
./bootstrap.sh --private-repo <url>

# 4. Check the whole chain:
kp-doctor [ssh-host...]
```

The name is remembered in `~/.config/workstation/host`; later runs are just
`./bootstrap.sh`. The private repo is expected at `~/workspace/nas/homelab`
(`WORKSTATION_PRIVATE_DIR` changes that) with `inventory/hosts.yml` in it.

Or provision a Linux machine from another one, over SSH:

```bash
ansible-playbook ansible/site.yml -i ansible/inventory/hosts.yml \
  -i ~/workspace/nas/homelab/inventory/hosts.yml -l <name> -K
```

## Private inventory

`hosts.yml`: the machine under `workstations`, with `ansible_connection: local`,
or `ansible_host`/`ansible_user` when it is provisioned over SSH (`bootstrap.sh`
always works locally). `ansible_python_interpreter` below is for macOS only.
`host_vars/<name>.yml`:

```yaml
ansible_python_interpreter: "{{ ansible_playbook_python }}"
profile: headless
features:
  editor: { neovim: true, lazyvim: false, vscode: false }
  fpga: { vivado: false, quartus: false, oss: false }
  xrdp: false
  xpra: false
  keepassxc: true

keepassxc_ssh_config: "{{ inventory_dir }}/../ssh/config"
keepassxc_ssh_pubkeys: "{{ query('ansible.builtin.fileglob', inventory_dir ~ '/../ssh/keys/*.pub') | sort }}"
keepassxc_backup_pattern: "backup/{DB_FILENAME}.{TIME:yyyyMMdd-HHmmss}.old.kdbx"

workspace_repos:
  - git@github.com:owner/repo.git
workspace_githooks:          # only repos you trust: hooks run on every commit
  - github.com/owner/repo
```

Create a `.pub` file from a loaded key: `ssh-add -L | grep <name> > <name>.pub`.
In the ssh config use `IdentityFile ~/.ssh/<name>.pub`, `IdentitiesOnly yes`
and `IdentityAgent ~/.ssh/agent.sock`.

## Problems

| Message | Do |
|---|---|
| `UNPROTECTED PRIVATE KEY FILE` for a `.pub` file, `Permission denied` | The agent has no such key: `kp-unlock` |
| Playbook: "KeePassXC is running, not set" | Quit KeePassXC, run the playbook again |
| Playbook: "takes effect at the next login" / "when WSL starts next" | Nothing; the running agent is kept so its keys stay loaded |
