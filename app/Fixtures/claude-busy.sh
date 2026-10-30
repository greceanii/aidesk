#!/bin/zsh -f
# claude-busy.sh [provider]: an agent that works without end, shaped like
# Claude Code 2.1's screen while it works (phase 11.8, F4; measured from a
# real turn in validation/11-beta-acceptance/raw/cli/): a UserPromptSubmit
# hook, then ten frames a second, each a synchronized update (?2026) that
# hides the cursor, moves up seven rows, redraws the spinner glyph in 24-bit
# colour and moves back; every second the status block under the prompt
# (six lines, erase-line, colours: about 1 KB); a PostToolUse hook every
# 5 s. No Stop: the session stays working. About 2 KB/s. The hooks go
# through the real "$AIDESK_HOOK" in the background. Prints AGENT-READY.
# Runs until it is stopped.
zmodload zsh/zselect
provider=${1:-claude}
glyphs=(· ✢ ✳ ✶ ✻ ✽)
hook() {
  [[ -n $AIDESK_HOOK ]] || return 0
  print -r -- "{\"hook_event_name\":\"$1\"}" | "$AIDESK_HOOK" "$provider" "$1" &!
}
print AGENT-READY
hook UserPromptSubmit
printf '\e]0;✳ Busy fixture\a'
print -r -- $'\e[38;2;215;119;87m✳\e[39m Working…'
for (( line = 0; line < 7; line++ )); do print; done
tick=0
while true; do
  printf '\e[?2026h\e[?25l\e[2D\e[4B\r\e[7A\e[38;2;215;119;87m%s\e[39m\r\r\n\r\n\r\n\r\n\r\n\r\n\r\n\e[2C\e[4A\e[?25h\e[?2026l' \
    "$glyphs[$(( tick % 6 + 1 ))]"
  if (( tick % 10 == 9 )); then
    printf '\e[?2026h\e[?25l\e[6A'
    for (( line = 0; line < 6; line++ )); do
      printf '\r\e[2K\e[38;2;153;153;153m  ⎿  step %d line %d \e[38;2;78;186;101m+%d\e[39m \e[2m(%ds · ↓ %d tokens · esc to interrupt)\e[22m\r\n' \
        $(( tick / 10 )) $line $(( tick + line )) $(( tick / 10 )) $(( tick * 7 ))
    done
    printf '\e[?25h\e[?2026l'
  fi
  (( tick % 50 == 49 )) && hook PostToolUse
  (( tick++ ))
  zselect -t 10
done
