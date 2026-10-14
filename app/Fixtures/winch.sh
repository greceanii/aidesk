#!/bin/zsh -f
# Reports the terminal size at start and after every SIGWINCH.
report() { echo "SIZE $(stty size)"; }
trap report WINCH
report
# An external sleep, not zselect: zsh runs the trap between commands.
while true; do sleep 0.2; done
