#!/bin/zsh -f
# Prints a marker and exits with the code given as the first argument.
echo "EXIT ${1:-0}"
exit ${1:-0}
