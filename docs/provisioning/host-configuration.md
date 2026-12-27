# Host configuration

## Environment profiles

Each host has a `profile` variable that controls which desktop environment (if
any) is installed. Set it in `ansible/inventory/host_vars/<hostname>.yml`:

| Profile | Description |
|---|---|
| `headless` | No GUI — SSH + X11 forwarding only |
| `desktop-gnome` | GNOME Shell + GDM + Ghostty |
| `desktop-xfce` | XFCE 4 + LightDM + Ghostty |
| `desktop-i3wm` | i3wm + LightDM + polybar/rofi/dunst/picom + Ghostty |

macOS always uses `headless` (no Linux desktop roles); Ghostty is installed there
by the `dev-tools` role as a Homebrew cask.

SSH and X11 forwarding (`X11Forwarding yes`, `AllowAgentForwarding yes`) are
**always configured** on every host regardless of profile.

## Feature flags

Feature flags are set per host in `ansible/inventory/host_vars/<hostname>.yml`
and organised into three groups. All flags default to the conservative option —
enable only what you need.

### Editor

| Flag | Default | Effect |
|---|---|---|
| `features.editor.neovim` | `true` | Install neovim binary (GitHub release) |
| `features.editor.lazyvim` | `false` | Pre-install LazyVim plugins after dotfiles are applied — first launch is instant rather than downloading on entry (implies neovim) |
| `features.editor.vscode` | `false` | Install VS Code via the Microsoft apt repository (Homebrew cask on macOS) |

`neovim` defaults to `true` because the shell dotfiles set `$EDITOR=nvim`. Set
it `false` only if you will install a different editor by hand.

### FPGA toolchain

Vivado and Quartus are commercial tools that require manual installation after
provisioning. The flags below install the **runtime libraries** those tools need
to run, udev rules for hardware programmers, and (for `oss`) the open-source
alternatives.

| Flag | Default | Effect |
|---|---|---|
| `features.fpga.vivado` | `false` | AMD/Xilinx runtime libs + Xilinx/Digilent udev rules |
| `features.fpga.quartus` | `false` | Intel/Altera runtime libs + USB-Blaster udev rules |
| `features.fpga.oss` | `false` | Open-source EDA: iverilog, gtkwave, verilator, ghdl, nvc |

USB/JTAG libraries (`libusb`, `usbutils`, `fxload`) and hardware-access groups
(`plugdev`, `dialout`, `video`, `tty`) are added whenever **any** FPGA
sub-flag is true — they are shared across all tool vendors.

### Remote access

| Flag | Default | Effect |
|---|---|---|
| `features.xrdp` | `false` | Install xrdp — Windows Remote Desktop access on port 3389 |

## Example host\_vars

```yaml
# ansible/inventory/host_vars/my_laptop.yml
profile: desktop-xfce

features:
  editor:
    neovim: true
    lazyvim: true    # pre-install plugins so first launch is instant
    vscode: false
  fpga:
    vivado: false
    quartus: false
    oss: false
  xrdp: false
```

```yaml
# ansible/inventory/host_vars/fpga_workstation.yml
# Quartus-only FPGA workstation with VS Code and RDP
profile: desktop-xfce

features:
  editor:
    neovim: true
    lazyvim: false
    vscode: true
  fpga:
    vivado: false
    quartus: true
    oss: true      # gtkwave, iverilog etc. useful regardless of tool vendor
  xrdp: true
```

```yaml
# ansible/inventory/host_vars/dev_server.yml
profile: headless

features:
  editor:
    neovim: true
    lazyvim: false
    vscode: false
  fpga:
    vivado: false
    quartus: false
    oss: false
  xrdp: false
```

## Shared tunables

Defaults live in `ansible/inventory/group_vars/all.yml` and can be
overridden per group or host:

| Variable | Description |
|---|---|
| `packages` | System packages per package manager |
| `github_binaries` | Base dev tools from GitHub, latest release (eza, fd, rg, bat, fzf, …) |
| `neovim_repo` / `neovim_asset` | Where Neovim is downloaded from (latest release) |
| `node_version` | Node.js version (nvm itself: latest release) |
| `profile` | Default environment profile |
| `keyboard_caps_to_ctrl` | Caps Lock acts as Left Ctrl, default `true` (see [keyboard.md](keyboard.md)) |
| `macos_screenshot_target` | macOS screenshots go to the `clipboard` (default) or a `file`; only this: `ansible-playbook ansible/site.yml -l localhost -t macos` |
| `dev_user` | Developer account to create and provision (default: SSH user) |

See [custom-user.md](custom-user.md) for provisioning a machine for a user
other than the Ansible SSH user.

> **Git identity** (`name`, `email`, `editor`) is a personal dotfile — edit
> `dotfiles/dot_gitconfig` (owner mode) or your own dotfiles repo (shared mode).

## Repository structure

```
bootstrap.sh              # entry point — installs Ansible, runs site.yml
ansible.cfg               # Ansible config (inventory + roles paths)
requirements.yml          # Ansible Galaxy collections

controller/
  Containerfile           # Ansible controller image (Podman/Docker)
  run.sh                  # wrapper: build image + run ansible-playbook remotely

ansible/
  site.yml                # full provisioning playbook (profile-aware)
  inventory/
    hosts.yml             # workstations + servers groups
    group_vars/
      all.yml             # packages, feature flag defaults, dev_user
      workstations.yml    # workstation defaults (profile, features)
    host_vars/
      localhost.yml       # local machine overrides
  roles/
    user/                 # create dev_user account + passwordless sudo
    packages/             # apt / Homebrew system packages (incl. direnv)
    dev-tools/            # base CLI tools + rustup + nvm + uv + optional editors
    shell/                # oh-my-zsh + OS-specific shell snippet
    chezmoi/              # configure chezmoi source, apply dotfiles
    fonts/                # Nerd Fonts
    ssh/                  # openssh-server + X11 forwarding (always on; WSL2 LAN port 2222 when wsl2_ssh_enabled)
    keepassxc/            # KeePassXC, its options, ssh client files (features.keepassxc)
    desktop/              # Xorg base + Ghostty (when profile contains 'desktop')
    gnome/                # GNOME Shell + GDM (desktop-gnome)
    xfce/                 # XFCE 4 + LightDM (desktop-xfce)
    i3wm/                 # i3wm stack + LightDM (desktop-i3wm)
    keyboard/             # Caps Lock acts as Left Ctrl (keyboard_caps_to_ctrl)
    macos/                # macOS preferences: screenshots to the clipboard
    fpga/                 # FPGA runtime libs + udev rules (per sub-flag)
    xrdp/                 # xrdp RDP server (features.xrdp)

### Ansible Role Execution Flow

```mermaid
flowchart TD
    Run([Start ansible-playbook]) --> RoleUser["1. user role (scaffolds dev_user & sudo)"]
    RoleUser --> RolePkg["2. packages role (system packages & libs)"]
    RolePkg --> RoleTools["3. dev-tools role (rustup, nvm, uv, neovim, vscode)"]
    RoleTools --> RoleShell["4. shell role (zsh, oh-my-zsh)"]
    RoleShell --> RoleChezmoi["5. chezmoi role (clones & applies dotfiles)"]
    RoleChezmoi --> RoleFonts["6. fonts role (Nerd Fonts)"]
    RoleFonts --> RoleSsh["7. ssh role (openssh + X11 forwarding)"]
    
    RoleSsh --> CheckProfile{"Is GUI Profile set?"}
    
    CheckProfile -- "headless" --> CheckFpga
    
    CheckProfile -- "desktop-*" --> RoleDesktop["8. desktop role (X11 base + Ghostty)"]
    RoleDesktop --> CheckGnome{"Which desktop profile?"}
    
    CheckGnome -- "desktop-gnome" --> RoleGnome["9a. gnome role (GNOME shell + GDM)"]
    CheckGnome -- "desktop-xfce" --> RoleXfce["9b. xfce role (XFCE4 + LightDM)"]
    CheckGnome -- "desktop-i3wm" --> RoleI3["9c. i3wm role (i3wm + polybar)"]
    
    RoleGnome --> CheckFpga
    RoleXfce --> CheckFpga
    RoleI3 --> CheckFpga
    
    CheckFpga{"Any FPGA flags true?"}
    CheckFpga -- "Yes" --> RoleFpga["10. fpga role (udev rules & target libraries)"]
    CheckFpga -- "No" --> CheckXrdp
    RoleFpga --> CheckXrdp
    
    CheckXrdp{"features.xrdp true?"}
    CheckXrdp -- "Yes" --> RoleXrdp["11. xrdp role (Remote Desktop server)"]
    CheckXrdp -- "No" --> End([Provisioning Complete])
    RoleXrdp --> End
```

dotfiles/                 # chezmoi source — applied to ~/
  dot_config/
    shell/
      exports.sh          # PATH, EDITOR
      aliases.sh          # eza, git, fzf shortcuts
      functions.sh        # nav, yazi, git helpers
      direnv.sh           # direnv shell hook (bash + zsh)
      uv.sh               # UV_PYTHON default + mkvenv function
    uv/
      requirements.txt    # base packages for every new project venv
    nvim/                 # LazyVim configuration

local-vms/
  vm-fpga-dev-debian-13/  # FPGA dev VM (Debian 13)
  vm-fpga-dev-ubuntu-2404/ # FPGA dev VM (Ubuntu 24.04)
  vm-fpga-dev-ubuntu-2604/ # FPGA dev VM (Ubuntu 26.04)
  settings.yml            # Local hypervisor storage settings overrides

tests/
  container/
    Dockerfile.{debian,ubuntu}
  vm/
    machines.yml          # Declarative test machine definitions
  run_container_tests.sh
  run_vm_tests.sh
  run_vm_tests.ps1

```
