#!/bin/bash
set -euo pipefail
[[ ${HYTHEME_TEST:-} == isolated && $XDG_RUNTIME_DIR == /tmp/* && $HYTHEME_HOME == "$XDG_RUNTIME_DIR/data" ]] || exit 2
bin=${HYTHEME_BIN:-./target/release/hytheme}
$bin reset
baseline=$(hyprctl getoption decoration:rounding)
bindings=$(hyprctl -j binds)
$bin doctor
a=fixture-a-$$
b=fixture-b-$$
$bin create "$a"
$bin edit "$a" --set 'shell="classic"' --set edge=left --save-as "$b"
# Notch themes keep one window and report the open panel; classic themes add a layer.
panel_open() {
  if [[ $(jq -r .shell "$dir/theme.json") == notch ]]; then
    [[ -n $(qs ipc --pid "$pid" call island state) ]]
  else
    grep -q "controls, pid: $pid" <<<"$(hyprctl layers)"
  fi
}
for key in stillwater "$a" "$b"; do
  $bin apply "$key"
  [[ $($bin current) == "$key" ]]
  dir=$(jq -r '.stack[-1]' "$HYTHEME_HOME/session.json")
  pid=$(cat "$dir/pid")
  sleep 1.6
  before=$(hyprctl monitors | grep reserved)
  $bin apps
  sleep .3
  panel_open
  [[ $(hyprctl monitors | grep reserved) == "$before" ]]
  $bin apps
  for panel in switcher overview wallpapers notifications; do
    $bin "$panel"
    sleep .4
    panel_open
    [[ $(hyprctl monitors | grep reserved) == "$before" ]]
    qs ipc --pid "$pid" call island close
  done
  qs ipc --pid "$pid" call island feature
  sleep .3
  panel_open
  [[ $(hyprctl monitors | grep reserved) == "$before" ]]
  qs ipc --pid "$pid" call island close
  if grep -q "WARN scene:" "$dir/shell.log"; then cat "$dir/shell.log"; exit 1; fi
  [[ -z $(hyprctl configerrors) ]]
  [[ "$(hyprctl -j binds)" == "$bindings" ]]
  grep -q 'hyprcus-.*-bar, pid: [0-9]' <<<"$(hyprctl layers)"
done
$bin apply "$a" --set rounding=31
grep -q 'int: 31' <<<"$(hyprctl getoption decoration:rounding)"
$bin preview "$b" --live 1
[[ $($bin current) == "$a" ]]
fake=$(mktemp -d "$XDG_RUNTIME_DIR/failure.XXXXXX")
mkdir -p "$fake/.local/bin"
printf '#!/bin/sh\nexit 1\n' > "$fake/.local/bin/qs"
chmod +x "$fake/.local/bin/qs"
if HOME="$fake" "$bin" apply "$b"; then exit 1; fi
grep -q 'int: 31' <<<"$(hyprctl getoption decoration:rounding)"
[[ $($bin current) == "$a" ]]
# Hyprland drops the look when it reads its config again. The shell puts it back.
hyprctl reload
sleep 1
grep -q 'int: 31' <<<"$(hyprctl getoption decoration:rounding)"
# A shell that dies comes back by itself.
dir=$(jq -r '.stack[-1]' "$HYTHEME_HOME/session.json")
pid=$(cat "$dir/pid")
kill -KILL "$pid"
sleep 2
[[ $(cat "$dir/pid") != "$pid" ]]
grep -q 'hyprcus-.*-bar, pid: [0-9]' <<<"$(hyprctl layers)"
# A new login has no shell and the on-disk config. Resume restores the last theme.
pkill -f "hytheme keep $dir"
pid=$(cat "$dir/pid")
kill "$pid"
while kill -0 "$pid" 2>/dev/null; do sleep .05; done
hyprctl reload
sleep 1.2
if grep -q 'hyprcus-.*-bar, pid: [0-9]' <<<"$(hyprctl layers)"; then exit 1; fi
[[ $(hyprctl getoption decoration:rounding) == "$baseline" ]]
$bin resume
grep -q 'int: 31' <<<"$(hyprctl getoption decoration:rounding)"
grep -q 'hyprcus-.*-bar, pid: [0-9]' <<<"$(hyprctl layers)"
[[ $($bin current) == "$a" ]]
$bin rollback
[[ $($bin current) == "$b" ]]
$bin reset
[[ $(hyprctl getoption decoration:rounding) == "$baseline" ]]
echo "Live tests passed"
