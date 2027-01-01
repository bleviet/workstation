# Light and dark theme

One theme on every system: GitHub Light in light mode and GitHub Dark Dimmed in
dark mode. The switch of the operating system changes everything at once.

| System | Switch | Terminal | After cloning |
|---|---|---|---|
| macOS | System Settings > Appearance | Ghostty | `./bootstrap.sh` |
| Debian/Ubuntu, GNOME | Quick Settings > Dark Style | Ghostty | `./bootstrap.sh` |
| Debian/Ubuntu, Xfce | Settings > Appearance > Style: Adwaita or Adwaita-dark | Ghostty | `./bootstrap.sh` |
| Debian/Ubuntu, i3 | `gsettings set org.gnome.desktop.interface color-scheme prefer-dark` or `prefer-light` | Ghostty | `./bootstrap.sh` |
| Windows, also for WSL | Settings > Personalization > Colors | Windows Terminal | `.\scripts\setup-windows-terminal.ps1` |

Tested so far in a simulated terminal on macOS, not yet on a Linux desktop or on
Windows.

Why GitHub: it is easy to read in light mode (the weakest code color has a contrast
of 5.4:1, the usual minimum for text is 4.5:1), and it is close to the windows of all
systems, which are white or dark gray with a blue accent.

## How it works

- **The terminal** follows the system and picks the light or dark palette.
- **tmux, yazi, fzf, lazygit, bat, delta, eza, starship and zsh** use the colors
  of the terminal, so they follow without a setting of their own. This also works
  in WSL and over SSH, and in any other terminal with a light and a dark palette.
- **Neovim** asks the terminal for its background and picks the matching version.
  The colors are a small file of this repo, `colors/github.lua`. The plugin
  `projekt0n/github-nvim-theme` loses its colors since Neovim 0.12.2.
- **VS Code** follows the system itself. It reads the dotfile on Linux only; on
  macOS and Windows install the extension `GitHub.github-vscode-theme` and copy the
  settings from `dotfiles/dot_config/Code/User/settings.json`.
- **Linux desktops**: the `gnome` role makes blue the default accent color on
  Ubuntu, which is orange otherwise. The `xfce` role installs the dark style.

## Fonts

| Where | Font | Set in |
|---|---|---|
| Ghostty | JetBrains Mono | built into Ghostty |
| Windows Terminal | JetBrainsMono Nerd Font | `setup-windows-terminal.ps1`, which also installs it |
| VS Code | JetBrainsMono Nerd Font | `dotfiles/dot_config/Code/User/settings.json` |
| Linux desktops: code | JetBrainsMono Nerd Font | `~/.config/fontconfig/fonts.conf` |
| Linux desktops: menus, windows | Inter, close to the font of macOS | `~/.config/fontconfig/fonts.conf` |

JetBrainsMono Nerd Font is JetBrains Mono with the icons that yazi, lazygit and the
prompt use. Write the full name in settings: a font called `JetBrains Mono` is not
installed, and programs then use another one without a message.

On Linux, `fonts.conf` says which fonts "Sans" and "Monospace" are. XFCE asks for these
names, and the `desktop` role makes them the default of GNOME programs too.

macOS and Windows keep their own font for menus and windows. macOS has no setting for
it, and the registry trick for Windows does not reach the Start menu or the Settings.

## Good to know

- **Windows Terminal** does not announce the switch. A running Neovim follows when
  the window gets the focus.
- **Neovim inside tmux** follows at once with tmux 3.8 in Ghostty. With tmux 3.4
  and 3.5, or in Windows Terminal, attach to tmux again and restart Neovim.
- **Alacritty** cannot follow the system and keeps its own dark colors.
- **i3**: window frames, polybar and rofi are not part of this repo and keep their
  colors.

## Colors in new configs

- Use the accent colors (red, green, yellow, blue, magenta, cyan), the default
  colors, or a fixed gray (`colour243`, `#767676`).
- For a colored label use `reverse`, not a fixed text color: the accents are dark
  in light mode and light in dark mode.
- Do not use black, white and their bright versions. Terminals and themes disagree
  on them: white can be a dark gray or nearly invisible in light mode.
