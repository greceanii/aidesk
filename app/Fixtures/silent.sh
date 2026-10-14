#!/bin/zsh -f
# Waits for one line of input without printing anything else, like an agent
# waiting for the user; echoes it and exits.
echo "SILENT-READY"
read -r line
echo "GOT $line"
