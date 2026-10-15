#!/bin/zsh -f
# agent-load.sh [provider]: a busy agent for perf-smoke (phase 04). Its title
# spinner turns ten times a second (OSC 2, as Codex's does), the topic changes
# every 5 s, and every half second it sends a hook event through the real
# "$AIDESK_HOOK" (provider codex by default): a prompt, tool uses, and a Stop
# before the next prompt every 5 s, so the session enters and leaves the
# attention queue. Prints LOAD-READY. Runs until it is stopped.
provider=${1:-codex}
frames=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
print LOAD-READY
tick=0
topic=1
while true; do
  printf '\e]2;%s Task %d | proj\a' "$frames[$(( tick % 10 + 1 ))]" $topic
  if (( tick % 5 == 0 )); then
    case $(( tick % 50 )) in
      0) event=UserPromptSubmit ;;
      45) event=Stop ;;
      *) event=PostToolUse ;;
    esac
    # In the background, so the spinner keeps its pace.
    print -r -- "{\"hook_event_name\":\"$event\"}" | "$AIDESK_HOOK" "$provider" "$event" &!
  fi
  (( tick % 50 == 49 )) && (( topic++ ))
  (( tick++ ))
  sleep 0.1
done
