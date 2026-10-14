#!/bin/zsh -f
# Exits with code 0 on the second Ctrl+C, as Claude Code and Codex do with an
# empty input field. In a PTY, Ctrl+C reaches it as SIGINT from the terminal.
count=0
trap '(( count++ )); echo "INTERRUPT $count"; (( count >= 2 )) && exit 0' INT
echo "INTERRUPT-READY"
zmodload zsh/zselect
while true; do zselect -t 100000; done
