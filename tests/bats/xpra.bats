#!/usr/bin/env bats
# The xpra role's choice of DISPLAY, with a real tmux and a fake xpra

setup() {
  TEST_TEMP_DIR="$(mktemp -d)"
  mkdir "$TEST_TEMP_DIR/bin"
  printf '#!/bin/sh\nexit 0\n' | tee "$TEST_TEMP_DIR/bin/xpra" > "$TEST_TEMP_DIR/bin/systemctl"
  chmod +x "$TEST_TEMP_DIR"/bin/*
  XPRA_SH="$TEST_TEMP_DIR/xpra.sh"
  sed 's/{{ xpra_display }}/100/g' \
    "$BATS_TEST_DIRNAME/../../ansible/roles/xpra/templates/xpra.sh.j2" > "$XPRA_SH"
  # The dotfiles replace grep with rg, which has other options. tmux starts bash
  # as a login shell, for which Debian's /etc/profile resets the PATH.
  { echo "alias grep=false; PATH=$TEST_TEMP_DIR/bin:\$PATH"; cat "$XPRA_SH"; } | tee "$TEST_TEMP_DIR/.zshrc" > "$TEST_TEMP_DIR/.bash_profile"
  # Everything runs in this environment: own home, own tmux server
  CLEAN=(env -i "HOME=$TEST_TEMP_DIR" "PATH=$TEST_TEMP_DIR/bin:$PATH" TERM=xterm LANG=C.UTF-8
    "TMUX_TMPDIR=$TEST_TEMP_DIR")
  SSH=(SSH_CONNECTION="192.0.2.1 50000 192.0.2.2 22")
  DESKTOP=(DISPLAY=:10.0 XAUTHORITY=/desktop/auth)
}

teardown() {
  "${CLEAN[@]}" tmux kill-server 2>/dev/null || true
  rm -rf "$TEST_TEMP_DIR"
}

wait_for() {
  local i
  for i in $(seq 100); do
    "$@" && return 0
    sleep 0.1
  done
  echo "gave up waiting for: $*"
  return 1
}

clients() { [ "$("${CLEAN[@]}" tmux list-clients 2>/dev/null | wc -l)" = "$1" ]; }

# attach <shell> VAR=value...: a terminal that opens or attaches the session "t"
attach() {
  local shell="$1"
  shift
  "${CLEAN[@]}" "SHELL=$shell" "$@" script -qfc "tmux new-session -A -s t" /dev/null \
    < <(exec sleep 30 2> /dev/null 3>&-) > /dev/null 2>&1 3>&- &
  wait_for clients 1
}

detach() {
  "${CLEAN[@]}" tmux detach-client -s t
  wait_for clients 0
}

# in_pane <command>: runs it in the open pane and prints its output
in_pane() {
  rm -f "$TEST_TEMP_DIR/out"
  "${CLEAN[@]}" tmux send-keys -t t "{ $1; } > $TEST_TEMP_DIR/part && mv $TEST_TEMP_DIR/part $TEST_TEMP_DIR/out" Enter
  wait_for test -e "$TEST_TEMP_DIR/out"
  cat "$TEST_TEMP_DIR/out"
}

moves_between_ssh_and_desktop() {
  local show='echo "$DISPLAY ${XAUTHORITY-none} ${SSH_CONNECTION:+ssh}"'
  attach "$1" "${SSH[@]}" DISPLAY=:100
  [ "$(in_pane "$show")" = ":100 none ssh" ]
  detach
  attach "$1" "${DESKTOP[@]}"
  [ "$(in_pane "$show")" = ":10.0 /desktop/auth " ]
  detach
  # "ssh host tmux attach" has no DISPLAY yet
  attach "$1" "${SSH[@]}"
  [ "$(in_pane "$show")" = ":100 none ssh" ]
  # A DISPLAY set by hand stays
  in_pane 'export DISPLAY=:5'
  [ "$(in_pane 'echo $DISPLAY')" = ":5" ]
}

@test "xpra: SSH shells use the xpra display" {
  run "${CLEAN[@]}" "${SSH[@]}" DISPLAY=localhost:10.0 WAYLAND_DISPLAY=w bash -c ". $XPRA_SH; echo \$DISPLAY\${WAYLAND_DISPLAY-} \$GDK_BACKEND"
  [ "$output" = ":100 x11" ]
}

@test "xpra: desktop shells keep their display" {
  run "${CLEAN[@]}" "${DESKTOP[@]}" bash -c ". $XPRA_SH; echo \$DISPLAY \$XAUTHORITY\${GDK_BACKEND-}"
  [ "$output" = ":10.0 /desktop/auth" ]
}

@test "xpra: open tmux pane follows the last client (bash)" {
  moves_between_ssh_and_desktop "$(command -v bash)"
}

@test "xpra: open tmux pane follows the last client (zsh)" {
  command -v zsh > /dev/null || skip "no zsh"
  moves_between_ssh_and_desktop "$(command -v zsh)"
}
