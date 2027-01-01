###############################################################################
# exports.sh
# Purpose: environment variables and exports used by shell configs
###############################################################################

###############################################################################
## Git prompt settings
###############################################################################
export GIT_PS1_SHOWDIRTYSTATE=1
export GIT_PS1_SHOWUNTRACKEDFILES=1

###############################################################################
## Colors + Editor
###############################################################################
# Standard ANSI colors (follow the terminal's active light/dark scheme)
export LS_COLORS='di=35:ln=36:ex=32:bd=33;44:cd=33;41:pi=35:so=33:*.tar=31:*.gz=31:*.zip=31:*.jpg=35:*.jpeg=35:*.png=35:*.gif=35:*.bmp=35'

# Use the terminal's ANSI palette for bat (also picked up by git delta)
export BAT_THEME="ansi"

# Use the terminal's 16-color ANSI palette for fzf. Current line inverted: its
# default grays are unreadable in some light schemes.
export FZF_DEFAULT_OPTS="--color=16,fg+:-1:reverse,bg+:-1,hl+:-1:reverse:underline,gutter:244"

# One place for the lazygit config; its default on macOS is ~/Library
export LG_CONFIG_FILE="$HOME/.config/lazygit/config.yml"

export EDITOR=nvim

###############################################################################
## PATH
###############################################################################
export PATH="$HOME/.local/bin:$PATH"

if [ -d "$HOME/.opencode/bin" ]; then
  export PATH="$HOME/.opencode/bin:$PATH"
fi

###############################################################################
## Quartus Lite (Intel/Altera) — $HOME/tools/altera_lite
###############################################################################
_ALTERA_ROOT="$HOME/tools/altera_lite/25.1std"
if [ -d "$_ALTERA_ROOT" ]; then
  export QUARTUS_ROOTDIR="$_ALTERA_ROOT/quartus"
  export PATH="$_ALTERA_ROOT/quartus/bin:$PATH"
  export PATH="$_ALTERA_ROOT/questa_fse/bin:$PATH"
  export PATH="$_ALTERA_ROOT/nios2eds/bin:$PATH"
fi
unset _ALTERA_ROOT

###############################################################################
## Vivado (AMD/Xilinx) — $HOME/tools/Xilinx/Vivado
###############################################################################
if [ -f "$HOME/tools/Xilinx/Vivado/2024.2/settings64.sh" ]; then
  . "$HOME/tools/Xilinx/Vivado/2024.2/settings64.sh"
fi
