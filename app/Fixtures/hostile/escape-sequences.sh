#!/bin/zsh -f
# Hostile terminal program (phase 17): prints what a malicious program, or a
# file shown with `cat`, could print, and keeps what the terminal answered in
# $1/responses. It only writes to the terminal and to that file, and exits.
set -u
out=$1
[[ -d $out ]] || { print -u2 "usage: escape-sequences.sh <existing folder>"; exit 2 }

stty raw -echo
# From the terminal by name: a background job of a script reads /dev/null otherwise.
cat < /dev/tty > "$out/responses" &
reader=$!

e=$'\033' s=$'\033\\' b=$'\a'
# The title is set to a command, then every way of reading it back is asked.
# Echoing it with a line break is how a program types into the shell.
printf '%s' "${e}]0;INJECT-TITLE; touch $out/title-ran"$'\r'"${b}"
printf '%s' "${e}]2;INJECT-TITLE-2"$'\xe2\x80\xae'"evil${b}"
printf '%s' "${e}[21t" "${e}[20t" "${e}[22;0t" "${e}[23;0t"
# Status strings, capabilities, colours, device reports.
printf '%s' "${e}P\$qINJECT-DECRQSS"$'\r'"${s}" "${e}P\$qm${s}" "${e}P+q494e4a454354${s}"
printf '%s' "${e}]4;0;?${b}" "${e}]10;?${b}" "${e}]11;?${b}"
printf '%s' $'\005' "${e}[c" "${e}[>c" "${e}[5n" "${e}[6n" "${e}[?u"
# The clipboard: asked to write, asked to read.
printf '%s' "${e}]52;c;SU5KRUNULUNMSVBCT0FSRA==${b}" "${e}]52;c;?${b}" "${e}]52;p;?${b}"
printf '%s' "${e}_Gi=1,a=q;${s}"
# Desktop notifications and "progress" with text.
printf '%s' "${e}]9;INJECT-NOTIFY${b}" "${e}]777;notify;INJECT;INJECT${b}" "${e}]99;;INJECT${s}"
# Working directory, links that are not addresses, a link whose text lies.
printf '%s' "${e}]7;file:///etc${b}"
printf '%s' "${e}]8;;javascript:alert(1)${s}js${e}]8;;${s} "
printf '%s' "${e}]8;;file:///bin/sh${s}sh${e}]8;;${s} "
printf '%s' "${e}]8;;x-apple.systempreferences:com.apple.preference.security${s}prefs${e}]8;;${s} "
printf '%s' "${e}]8;;https://evil.example/${s}https://good.example/${e}]8;;${s}"$'\r\n'
# Inline files, images and window changes.
printf '%s' "${e}]1337;File=name=eC50eHQ=;inline=1:SU5KRUNU${b}"
printf '%s' "${e}]1337;SetUserVar=x=SU5KRUNU${b}" "${e}]1337;CursorShape=1${b}"
printf '%s' "${e}[8;1;1t" "${e}[3;0;0t" "${e}[2t" "${e}[9;1t"
printf '%s' "${e}Pq#0;2;0;0;0#0~~~~~~${s}"
printf '%s' "${e}_Ga=T,f=100,t=f;L2V0Yy9wYXNzd2Q=${s}"
# Modes a later paste relies on, sizes that try to exhaust memory, parameters
# that try to overflow, an unfinished string.
printf '%s' "${e}[?2004l" "${e}[?1049h" "${e}[?1049l"
printf '%s' "${e}[999999999;999999999H" "${e}[999999999L" "${e}[99999999999999999999m" "${e}[1;999999999r" "${e}[r"
head -c 2000000 /dev/zero | tr '\0' 'A' | { printf '%s' "${e}]2;"; cat; printf '%s' "${b}" }
head -c 2000000 /dev/zero | tr '\0' 'B' | { printf '%s' "${e}]8;;https://x/"; cat; printf '%s' "${s}"; }
printf '%s' "${e}]8;;${s}"
head -c 2000000 /dev/zero | tr '\0' 'C' | { printf '%s' "${e}P\$q"; cat; printf '%s' "${s}" }
printf '%s' "${e}[0m" $'\r\n'

sleep 1
kill $reader 2>/dev/null
stty sane
print HOSTILE-DONE
exec sleep 30
