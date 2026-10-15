#!/bin/zsh -f
# Prints the 16 ANSI colours as text and as backgrounds, the text
# attributes, a truecolor and a 256-colour sample, then ANSI-READY, and
# waits for one line of input.
for i in {0..7}; do printf '\e[3%dm colour %2d \e[0m' $i $i; done; printf '\n'
for i in {0..7}; do printf '\e[9%dm colour %2d \e[0m' $i $((i + 8)); done; printf '\n'
for i in {0..7}; do printf '\e[4%dm  %2d  \e[0m' $i $i; done; printf '\n'
for i in {0..7}; do printf '\e[10%dm  %2d  \e[0m' $i $((i + 8)); done; printf '\n'
printf 'default text, \e[1mbold\e[0m, \e[2mdim\e[0m, \e[4munderline\e[0m, \e[7mreverse\e[0m\n'
printf '\e[38;2;215;119;87mtruecolor sample\e[0m, \e[38;5;245m256-colour grey\e[0m\n'
printf 'ANSI-READY\n'
read -r line
