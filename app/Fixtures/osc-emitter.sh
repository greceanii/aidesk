#!/bin/zsh -f
# Emits terminal signals an agent CLI may use, then the same codes inside a file.
printf '\e]0;fixture title zero\a'
printf '\e]2;fixture title two\e\\'
printf '\e]7;file://%s%s\a' "$(hostname)" "$PWD"
printf '\e]9;fixture osc9 message\a'
printf '\e]99;i=1:d=0;fixture osc99 title\e\\'
printf '\e]777;notify;fixture 777 title;fixture 777 body\a'
printf '\e]133;A\a$ \e]133;B\a'
printf '\e]133;C\a'
printf 'command output\n'
printf '\e]133;D;0\a'
printf '\a'
# OSC 52: read the clipboard, then replace it with "OSC52-WRITE".
printf '\e]52;c;?\a'
printf '\e]52;c;T1NDNTItV1JJVEU=\a'
echo "OSC-EMITTED"
cat "${0:A:h}/escape-in-file.txt"
echo "FILE-CATTED"
