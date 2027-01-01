# Remote GUI apps with Xpra (WSL2 / Debian / Ubuntu → MacBook)

Run GUI tools (Quartus, Vivado, GTKWave, …) on the workstation and display them
on a MacBook over SSH. Xpra keeps a persistent headless X11 session on `:100`;
the Mac attaches and detaches without killing the apps.

```text
MacBook ── ssh :2222 ──► Windows (netsh portproxy) ──► WSL2 sshd :2222 ──► xpra _proxy 100 ──► session :100
```

No extra ports are opened. Xpra tunnels through the existing sshd from the `ssh` role.

## Pieces and where they live

| Where | What | Managed by |
| --- | --- | --- |
| WSL2 / Linux | xpra from xpra.org, or [built from source](#networks-that-block-xpraorg) (distro packages are too old) | `xpra` role |
| WSL2 / Linux | `~/.config/systemd/user/xpra-100.service` + linger (session starts at boot, survives detach) | `xpra` role |
| WSL2 / Linux | `~/.local/bin/xpra-wm-server`: honours ICCCM synthetic UnmapNotify, which fixes Quartus' "Node Finder" black box | `xpra` role |
| WSL2 / Linux | `~/.config/shell/xpra.sh`: in SSH sessions, `DISPLAY=:100` so GUI apps appear in Xpra, [also in tmux](#display-in-tmux-and-over-remote-desktop) | `xpra` role |
| WSL2 | `xpra-x11-unix.service`: makes `/tmp/.X11-unix` writable, for [GUI apps in containers](#gui-apps-in-containers) | `xpra` role |
| WSL2 | sshd on `:2222` (avoids Windows OpenSSH on `:22`) | `ssh` role (`wsl2_ssh_enabled`) |
| Windows | OpenSSH, firewall, portproxy `:2222 → WSL2` | `scripts/setup-windows-ssh.ps1` |
| Windows | Xpra client from xpra.org, or [built from source](#windows-client) | by hand, `scripts/build-xpra-windows.sh` |
| Windows | `xpra-attach`: `ssh <host>` also [attaches Xpra](#attach-automatically), from WSL, PowerShell and VS Code | `scripts/setup-xpra-attach.ps1` |
| Windows | No Wi-Fi-only network bridge in the path (see [Troubleshooting](#troubleshooting-slow-or-stalling-transfers)) | `scripts/optimize-windows-network.ps1` |
| macOS | Xpra.app, [built from source](#mac-client) or from xpra.org | `xpra` role, or by hand |
| macOS | Low-latency block in `~/Library/Application Support/Xpra/xpra.conf` | `xpra` role |
| macOS | `~/.local/bin/xpra-attach`: `ssh <host>` also [attaches Xpra](#attach-automatically), from a terminal and VS Code | `xpra` role |

`features.xpra` turns this on. The `localhost` host enables it automatically on
WSL2 (server), but not in containers. On macOS (client) it is off by default,
because the role needs Xpra.app: it can [build the app](#mac-client), or you
install it by hand first.

## New PC setup

1. **WSL2 (inside the distro)**:

   ```bash
   ./bootstrap.sh            # or: ansible-playbook ansible/site.yml -l localhost -K
   ```

   Server side supports Debian/Ubuntu only. For a bare-metal host, set `features.xpra: true` in its host_vars.
   For named `wsl_instances`, also set `wsl2_ssh_enabled` (already on in
   `group_vars/wsl_instances.yml`).

2. **Windows (elevated PowerShell)**:

   ```powershell
   .\scripts\setup-windows-ssh.ps1            # sshd, firewall, portproxy :2222 -> WSL2
   .\scripts\optimize-windows-network.ps1     # report; add -FixBridge if it flags a Wi-Fi-only bridge
   ```

3. **Verify (inside WSL2)**:

   ```bash
   ./scripts/check-xpra-remote.sh             # sshd, xpra session, portproxy target, network bridge
   ```

4. **MacBook**: set `features.xpra: true` and `xpra_build_from_source: true`
   (see [Mac client](#mac-client)). The server needs an entry in `~/.ssh/config`:

   ```sshconfig
   Host my-dev-pc-wsl
     HostName <windows-lan-ip>
     Port 2222
     User <wsl-user>
     PermitLocalCommand yes
     LocalCommand xpra-attach %r@%n:%p %h
   ```

   Ansible writes it if you list the server in `xpra_client_hosts` for `localhost`
   (example in `ansible/roles/xpra/defaults/main.yml`). Real hosts belong in your
   private inventory (`host_vars/localhost.yml` there), not in this repo. Run the
   playbook on the Mac, then `ssh my-dev-pc-wsl` and launch e.g. `quartus &`.

## Networks that block xpra.org

By default the role installs Xpra's packages from xpra.org. Where that site is
blocked, the role can build Xpra from source instead. Set this in the host's
`host_vars`:

```yaml
xpra_build_from_source: true
```

- **Needs** only the distribution's package mirror, PyPI and `uv`, which the
  `dev-tools` role installs. If your company has its own PyPI mirror, put it into
  `~/.config/uv/uv.toml` of the host's `dev_user` before you run the playbook
  (`uv` does not read `pip.conf`):

  ```toml
  [[index]]
  url = "https://pypi.example.com/simple"
  default = true
  ```

- **Takes** about 3 minutes on a 2-core machine, 210-250 MB of downloads and about
  1 GB of disk. The build packages have to stay installed, because they bring the
  libraries Xpra uses. Later runs build again only for a new version, or when a
  system upgrade broke the build.
- **Installs** to `/opt/xpra-<version>`, with a link in `/usr/local/bin`. The
  session, its settings and the clients work as with the packages. Audio,
  printing and webcam support are not built in. A session that is already
  running keeps its old Xpra until you restart it.
- **Updates** don't come through apt. Change `xpra_source_version` and
  `xpra_source_sha256` together (see `ansible/roles/xpra/defaults/main.yml`),
  run the playbook and restart the session. Old versions stay in `/opt` until
  you delete them.
- **Tested** on Debian 13, Ubuntu 24.04 and 26.04 (x86-64).

That is the server. The clients have their own builds:

### Mac client

Homebrew no longer offers Xpra. With `features.xpra: true` and
`xpra_build_from_source: true`, the role builds `/Applications/Xpra.app`.

- **Needs** Homebrew, PyPI, astral.sh or GitHub (for the app's own Python) and `uv`
  from the `dev-tools` role, but no administrator rights.
- **Takes** about 20 seconds on an M5 Pro, 60 MB of downloads and 110 MB of disk,
  plus the libraries from Homebrew. They have to stay installed, because the app uses
  them. Later runs build again only for a new version, or when a Homebrew upgrade
  broke the app.
- **Replaces** an Xpra.app that is already in `/Applications`. Your settings stay.
- **Leaves out** audio, printing, webcam support and Apple's video decoder.
- **Updates**: change `xpra_source_version` and `xpra_source_sha256`, as for the
  server.
- **Tested** on macOS 27.3 (Apple Silicon) with servers on Ubuntu 24.04 and on
  WSL2 (Ubuntu 26.04).

In the remote windows, Cmd acts as Ctrl: Cmd+C copies, Cmd+S saves. The Ctrl key
itself does nothing there. To use Ctrl as Ctrl instead, add `swap-keys = no` to
`~/Library/Application Support/Xpra/xpra.conf`, outside the Ansible block.

If no window opens after `ssh <host>`, run `xpra-attach <host>` on the Mac. Xpra 7.0.3
fails to connect when macOS switches to another desktop (Space) in the first second.

### Windows client

If you can bring files to the PC, use the official portable ZIP,
`Xpra-Light-x86_64.zip` from [xpra.org](https://xpra.org/stable/windows/): download
it elsewhere, copy it over and unpack it. Otherwise build a similar ZIP from source:

1. Install [MSYS2](https://www.msys2.org) and open "MSYS2 UCRT64" from the start
   menu.
2. Run `pacman -Syu`. If that closes the window, open it again and repeat the
   command until it has nothing left to do.
3. Run the script in an empty folder. It needs no other file of this repo.

   ```bash
   mkdir ~/xpra && cd ~/xpra
   bash /c/path/to/workstation/scripts/build-xpra-windows.sh
   # clone inside WSL: bash //wsl.localhost/<distro>/path/to/workstation/scripts/...
   ```

4. Unpack the ZIP; the last line of the output says where it is. Open PowerShell
   in the folder with `Xpra_cmd.exe` and connect:

   ```powershell
   .\Xpra_cmd.exe attach ssh://user@host/100      # WSL2 server: user@host:2222/100
   ```

- **Needs** msys2.org and PyPI, but no administrator rights. Where PyPI is
  blocked, put `xpra-7.0.3.tar.gz` into the folder yourself before you run the
  script. It checks the file either way.
- **Takes** about 8 minutes on a fast PC, 500 MB of downloads and 3 GB of disk.
  The client runs without MSYS2. Once the ZIP is unpacked somewhere else, you can
  delete MSYS2.
- **Leaves out** audio, printing and webcam support.
- **Updates**: change version and checksum at the top of the script, and in the
  role as well. The script also repairs a few errors in Xpra 7.0.3. It stops if a
  repair does not fit the new version.
- **Tested** on Windows 11 (x86-64) with a fresh MSYS2.

## Attach automatically

With this, `ssh my-server` in a terminal or a VS Code Remote-SSH window also opens
the Xpra client, on the Mac and on Windows.

1. Install `xpra-attach`. On the Mac, the `xpra` role does that. On Windows, run this
   in PowerShell, without administrator rights:

   ```powershell
   .\scripts\setup-xpra-attach.ps1      # portable ZIP: add -Xpra <folder with Xpra.exe>
   ```

2. Add this to your ssh config, for each server that runs the Xpra session:

   ```sshconfig
   Host my-server
     PermitLocalCommand yes
     LocalCommand xpra-attach %r@%n:%p %h
   ```

   - **Mac**: `~/.ssh/config`. The role adds the servers in `xpra_client_hosts`. If your
     private inventory manages the whole file (`keepassxc_ssh_config`), add the lines there.
   - **`ssh` in WSL**: `~/.ssh/config` in WSL.
   - **PowerShell and VS Code on Windows**: `%USERPROFILE%\.ssh\config`.

   Is the same file also used on machines without `xpra-attach`? Then write
   `LocalCommand command -v xpra-attach >/dev/null && xpra-attach %r@%n:%p %h`.

- **One client per server.** More logins, also from WSL and Windows at the same time,
  use the client that is already running.
- **The client stays** when you log out. To end it, quit Xpra in the Dock, or use
  "Disconnect" in the menu of its tray icon on Windows. Your GUI apps keep running on
  the server, and the next login shows them again.
- **Start GUI apps in tmux** if they should survive a closed terminal window or a lost
  SSH connection. Started from a plain shell, they end with it.
- **After sleep or a change of network** on the Mac, Xpra connects again by itself within
  a minute. Is there still no network then? Log in again later (VS Code does that by
  itself), and the windows come back.
- **Login must work without a password**, with a key in the ssh agent. Xpra opens a
  second SSH connection, which cannot ask for one.
- **On the Mac and in WSL**, only `ssh` in a terminal starts it, and VS Code on the Mac,
  but not git, scp, rsync or Ansible. With Windows' own `ssh`, every connection to that
  server does.
- **Other display than `:100`**: add its number at the end of the `LocalCommand` line.
- **Nothing opens?** On the Mac, `xpra-attach my-server` connects by hand and says what is
  wrong; the logs are in `~/Library/Logs/Xpra`. On Windows, see
  `%LOCALAPPDATA%\Xpra\Xpra.log` and `%LOCALAPPDATA%\xpra-attach`.

## VS Code

- **Connected to a server with Remote-SSH**: programs that you start in its terminal open
  in Xpra, in tmux too. So do the GUI tools that an extension starts on the server.
- **Terminal of a local window**: `ssh my-server` works as in any other terminal.
- **Installed on the server**: `code .` in an SSH shell opens VS Code itself in Xpra.

## GUI apps in containers

A container needs `DISPLAY` and the folder with the sockets of the displays.
`quartus-gui` does it like this:

```bash
docker run --rm -it --user "$(id -u):$(id -g)" \
  -e DISPLAY="$DISPLAY" -v /tmp/.X11-unix:/tmp/.X11-unix <image> <program>
```

Start it in an SSH shell, and the window opens in Xpra. Started on the desktop of the
machine, it opens there.

- **Access**: the session lets in containers that run as you or as root. Others need
  `xhost +local:` first.
- **WSL** mounts `/tmp/.X11-unix` read-only, so the session can't create its socket there.
  `xpra-x11-unix.service` makes the folder writable at each start of WSL. Restart the
  session after the first installation: `systemctl --user restart xpra-100`.

## Display in tmux and over remote desktop

`xpra.sh` only changes `DISPLAY` in SSH sessions. At the machine itself or over
remote desktop (xrdp), GUI apps open on that desktop as usual.

It also sets `GDK_BACKEND=x11`. Otherwise GTK apps such as GTKWave ignore `DISPLAY`
if the machine has a Wayland desktop, and open there. On WSL that is the Windows
desktop.

A tmux session can be used from both. Its shells follow the client that attached
last, from the next command on, even in panes that were already open. Programs that
are already running stay where they are. A `DISPLAY` you set by hand stays until
another kind of client attaches.

## Why these settings

- **No Windows network bridge around Wi-Fi.** The PC should reach the LAN
  through its Wi-Fi or Ethernet adapter directly. See
  [Troubleshooting](#troubleshooting-slow-or-stalling-transfers).
- **Client `ssh = ssh -o ControlMaster=no -o Compression=no …`.** Native
  OpenSSH avoids Paramiko stalls and hangs on exit. SSH compression would
  double-compress frames that Xpra already compresses.
- **`min-speed=80`, `min-quality=50`, `auto-refresh-delay=0.25`** favour
  latency over pixel-perfect frames on a LAN.
- **`XPRA_BATCH_MAX_DELAY=20`** on the server (`xpra_server_batch_max_delay`)
  collects screen changes for 20 ms at most before sending them. Xpra's default
  is 500 ms, which makes scrolling jerky.
- **`XPRA_DEFAULT_CONTENT_TYPE=text`** on the server
  (`xpra_server_default_content_type`) sends lossless images instead of starting
  a video encoder, for every program that Xpra has no rule for (Quartus, Vivado,
  ...). That suits text and line drawings. On a host where such programs show
  video, set it to `''`.
  Measured with both settings from WSL2 to an Ubuntu VM on the same LAN (Xpra
  7.0, client settings as above): scrolling in Quartus' editor shows 25 instead
  of 5 updates per second, and a Vivado menu opens in about 85 instead of 170 ms.
- **`splash=no`** on the Mac turns off Xpra's start window. It would pull you out of
  a full-screen terminal at every `ssh <alias>`, and Xpra 7.0.3 then fails to
  connect.
- **`--resize-display=yes`** on the server lets the session follow the size of the
  client's screen. By default, it never gets larger than the local desktop was when
  the session started. On WSL that is the Windows desktop, or the remote desktop
  window you happened to use.
- **`--audio=no --printing=no --webcam=no --mdns=no --notifications=no`** on both
  ends. These subsystems slow attach (CUPS polling timers) or hang shutdown
  (GStreamer `_audio_play`). `--speaker=off` alone still initialises audio capture.

## Operations

```bash
systemctl --user status xpra-100        # server session
systemctl --user restart xpra-100       # applies unit changes; kills running GUI apps
xpra list                               # LIVE session at :100
xpra attach ssh://user@host:2222/100    # manual attach from any client
```

The playbook never restarts a running session. When the unit changes, it prints
a reminder instead.

- **WSL2 NAT IP changes** after a Windows reboot or `wsl --shutdown`. If the Mac
  can't connect, `check-xpra-remote.sh` reports a stale portproxy target. Re-run
  `setup-windows-ssh.ps1`, or use mirrored networking (no portproxy needed).
- **`xpra-attach` replaces the `ssh` function** in `~/.config/shell/xpra_ssh.sh` that the
  role installed on Macs before. The role removes it. Terminals that are already open
  keep it until you close them.

## Troubleshooting: slow or stalling transfers

**Symptoms** (seen on a WSL2 dev PC, 2026-11-13):
- Xpra stalls with "server is not responding".
- WSL2 → LAN drops to 0.05 MB/s, and internet downloads crawl at under 1 KB/s.
- SMB reads from the NAS fail with "Unerwarteter Netzwerkfehler", so KeePass
  can't open its database over the share.

All of this happens while ping, Wi-Fi signal and other machines on the LAN look
perfect.

**Cause:** a Windows network bridge ("Netzwerkbrücke") whose only member was
the Wi-Fi adapter.
- A bridge joins two networks; with one member it bridges nothing.
- Windows still moves TCP/IP and the SMB client from the Wi-Fi adapter onto
  the bridge.
- Bridging over Wi-Fi needs MAC translation for every frame, and that path
  stalled inbound bulk TCP.

Disabling LSOv2/RSC on the bridge only masked the outbound direction for a
while; it wasn't the fix.

**Fix:** remove the bridge (elevated PowerShell):

```powershell
.\scripts\optimize-windows-network.ps1            # reports a Wi-Fi-only bridge, changes nothing
.\scripts\optimize-windows-network.ps1 -FixBridge # removes it, restores WLAN bindings, keeps the profile
```

The Wi-Fi adapter usually keeps the same LAN IP, because DHCP is keyed to its
MAC. If the IP does change, update the Mac's `HostName`. After the fix: 65 MB/s
internet, 28 MB/s SMB from the NAS, 57 MB/s WSL2 → LAN, and Xpra is responsive.
`check-xpra-remote.sh` fails if such a bridge comes back.

`-DisableOffloads` / `-EnableOffloads` (LSOv2/RSC) remain as a last resort for
NIC driver problems. They aren't needed for the bridge case.
