#!/bin/zsh
# Reports the terminal size at start and after every SIGWINCH.
report() { echo "SIZE $(stty size)"; }
trap report WINCH
report
while true; do sleep 0.2; done
