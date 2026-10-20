#!/bin/zsh -f
# workday-agent.sh <provider> <seed> [work seconds] [idle seconds]: an agent
# of the phase 09 workday profile (soak). It repeats a task and a pause:
#   task  — a UserPromptSubmit hook, a spinner line redrawn ten times a
#           second (cursor return, erase line, colours, as the CLIs do), a
#           block of 20 lines of tool output every 2 s with pseudo-random hex
#           (so the recording does not compress to nothing), a PostToolUse
#           hook every 5 s, a file written in ./work/ every 10 s (ten names
#           reused), then a Stop hook and a summary line;
#   pause — silent, like an agent waiting for the user.
# About 1.5 KB/s during a task, nothing during a pause. The hooks go through
# the real "$AIDESK_HOOK" in the background. Prints AGENT-READY. The same
# seed gives the same output. Runs until it is stopped.
zmodload zsh/zselect
provider=${1:-claude}
RANDOM=${2:-1}
work=${3:-90}
idle=${4:-240}
frames=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
mkdir -p work
hook() {
  [[ -n $AIDESK_HOOK ]] || return 0
  print -r -- "{\"hook_event_name\":\"$1\"}" | "$AIDESK_HOOK" "$provider" "$1" &!
}
# 48 hex digits in $hex, without a subshell (no process per line).
hex() {
  local part i
  hex=""
  for (( i = 0; i < 6; i++ )); do
    printf -v part '%04x%04x' $RANDOM $RANDOM
    hex+=$part
  done
}
print AGENT-READY
task=0
while true; do
  (( task++ ))
  hook UserPromptSubmit
  print -r -- $'\e[1m>\e[0m task '$task
  for (( tick = 0; tick < work * 10; tick++ )); do
    printf '\r\e[2K\e[38;5;208m%s\e[0m Working… (%ds · esc to interrupt)' "$frames[$(( tick % 10 + 1 ))]" $(( tick / 10 ))
    if (( tick % 20 == 19 )); then
      printf '\r\e[2K'
      for (( line = 0; line < 20; line++ )); do
        hex
        print -r -- $'\e[2m  │\e[0m '"$hex "$'\e[32m+'"$line"$'\e[0m'
      done
    fi
    (( tick % 50 == 49 )) && hook PostToolUse
    if (( tick % 100 == 99 )); then
      hex
      print -r -- "task $task step $tick $hex" > work/out-$(( tick / 100 % 10 )).txt
    fi
    zselect -t 10
  done
  printf '\r\e[2K'
  print -r -- $'\e[32m●\e[0m task '$task' done'
  hook Stop
  zselect -t $(( idle * 100 ))
done
