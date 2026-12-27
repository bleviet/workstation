# Caps Lock as Left Ctrl

On by default on every system (`keyboard_caps_to_ctrl: true`, role `keyboard`).

| System | After cloning | How it works | Active |
|---|---|---|---|
| macOS | `./bootstrap.sh` | login item `local.caps-to-ctrl` runs `hidutil`, re-checks every minute for newly plugged keyboards | at once |
| Debian/Ubuntu | `./bootstrap.sh` | `ctrl:nocaps` in `/etc/default/keyboard` (console, Xorg, login screen) and as the GNOME default (dconf) | after the next login |
| Windows, also for WSL | `.\scripts\remap-caps-lock.ps1` | `Scancode Map` in the registry (HKLM), asks for administrator rights | after a restart |

WSL has no keyboard of its own: `bootstrap.sh` checks the Windows setting and
prints the command if it is missing. VMs, RDP and SSH sessions get Ctrl from the
machine you type on.

If PowerShell refuses to run scripts:
`powershell -ExecutionPolicy Bypass -File .\scripts\remap-caps-lock.ps1`

## Only this setting

```bash
ansible-playbook ansible/site.yml -l localhost -t keyboard      # macOS
ansible-playbook ansible/site.yml -l localhost -t keyboard -K   # Linux
```

## Good to know

- **macOS**: replaces other `hidutil` key mappings (`UserKeyMapping`). Changes
  made in System Settings > Keyboard > Modifier Keys are separate; leave Caps
  Lock at its default there.
- **Linux**: other XKB options in `/etc/default/keyboard` are kept. In GNOME,
  options a user has set win over the default; to go back to it:
  `gsettings reset org.gnome.desktop.input-sources xkb-options`
- **Windows**: other entries in `Scancode Map` are kept.

## Turn it off

Set `keyboard_caps_to_ctrl: false` for the host, then undo what is in place:

```bash
# macOS
launchctl bootout gui/$(id -u)/local.caps-to-ctrl
rm ~/Library/LaunchAgents/local.caps-to-ctrl.plist ~/.local/bin/caps-to-ctrl
hidutil property --set '{"UserKeyMapping":[]}'

# Linux: remove ctrl:nocaps from XKBOPTIONS in /etc/default/keyboard, then
sudo rm -f /etc/dconf/db/local.d/10-keyboard && sudo dconf update   # GNOME only
```

```powershell
.\scripts\remap-caps-lock.ps1 -Remove    # Windows, then restart
```
