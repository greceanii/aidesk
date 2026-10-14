#!/bin/zsh -f
# Prints what the fixture was started with: the working directory, PATH, one
# variable chosen by the test, and TMPDIR, which every user process on macOS
# has, so "unset" shows that the parent's environment was not inherited.
echo "CWD $(pwd -P)"
echo "PATH $PATH"
echo "VALUE ${FIXTURE_VALUE-unset}"
echo "TMPDIR ${TMPDIR-unset}"
