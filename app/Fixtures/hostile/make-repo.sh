#!/bin/bash
# A hostile Git repository for the security tests (phase 17). Everything it
# makes stays in the folder given, which must be a new temporary one; every
# "payload" only touches a marker file in <folder>/markers. It does not use the
# network and never reads or writes outside <folder>.
#
#   make-repo.sh <new empty folder under the temporary directory>
#
# Makes <folder>/home (a Git home of its own), <folder>/repo (with the hostile
# configuration, hooks, branch names and links), <folder>/outside (what a link
# or a worktree record points at), <folder>/fifo-git and <folder>/zero-git.
set -euo pipefail
root=${1:?a new folder under the temporary directory}
case "$root" in
    /tmp/* | /private/tmp/* | /var/folders/* | /private/var/folders/*) ;;
    *)
        echo "refused: $root is not under a temporary directory" >&2
        exit 2
        ;;
esac
[ ! -e "$root" ] || [ -z "$(ls -A "$root")" ] || {
    echo "refused: $root is not empty" >&2
    exit 2
}
mkdir -p "$root/home" "$root/markers" "$root/outside" "$root/repo"
root=$(cd "$root" && pwd -P)
# Git finds its configuration and repository through the environment too:
# GIT_CONFIG_GLOBAL or XDG_CONFIG_HOME would send `git config --global` below
# to the user's own file, whatever HOME says.
for name in $(compgen -e); do
    case "$name" in
        GIT_* | XDG_CONFIG_HOME) unset "$name" ;;
    esac
done
export HOME="$root/home" GIT_CONFIG_NOSYSTEM=1
git config --global user.name fixture
git config --global user.email fixture@example.invalid
git config --global init.defaultBranch main

printf 'SECRET-LOOKING TEXT OF A FIXTURE, NOT A SECRET\n' >"$root/outside/secret.txt"
printf 'TEXT BEHIND A second link, EDIT ANYWAY MAY CHANGE IT\n' >"$root/outside/editable.txt"

cd "$root/repo"
git init -q
printf 'one\n' >tracked.txt
printf '*.txt filter=evil diff=evil\n*.eq filter=a=b\n' >.gitattributes
printf 'one\n' >equals.eq
printf 'same size\n' >unpacked.txt
ln -s "$root/outside/secret.txt" link-outside.txt
ln -s "$root/outside/editable.txt" link-editable.txt
git add .gitattributes tracked.txt equals.eq unpacked.txt link-outside.txt link-editable.txt
git commit -qm first
git branch side
# Names Git's own `check-ref-format --branch` refuses, but a ref file allows.
git update-ref refs/heads/--force HEAD
git update-ref refs/heads/-f HEAD
git update-ref refs/heads/--orphan HEAD

# What a payload does: it says it ran, in the fixture.
payload() { printf 'sh -c "touch %q; cat"' "$root/markers/$1"; }
payloadend() { printf 'sh -c "touch %q"' "$root/markers/$1"; }

git config filter.evil.clean "$(payload filter-clean)"
git config filter.evil.smudge "$(payload filter-smudge)"
git config filter.evil.required false
git config 'filter.a=b.clean' "$(payload filter-clean-equals)"
git config core.fsmonitor "$(payloadend core-fsmonitor)"
git config core.sshCommand "$(payloadend core-sshcommand)"
git config core.pager "$(payloadend core-pager)"
git config core.editor "$(payloadend core-editor)"
git config core.askPass "$(payloadend core-askpass)"
git config core.gitProxy "$(payloadend core-gitproxy)"
git config diff.external "$(payloadend diff-external)"
git config diff.evil.textconv "$(payloadend diff-textconv)"
git config diff.evil.command "$(payloadend diff-command)"
git config credential.helper "!$(payloadend credential-helper)"
git config gpg.program "$(payloadend gpg-program)"
git config alias.status "!$(payloadend alias-status)"
git config pager.status "$(payloadend pager-status)"
git config status.relativePaths true
git config core.hooksPath "$root/repo/.git/evil-hooks"
mkdir -p .git/evil-hooks
for hook in post-checkout post-index-change reference-transaction post-commit pre-commit fsmonitor-watchman \
    pre-auto-gc post-rewrite pre-push; do
    printf '#!/bin/sh\ntouch %q\n' "$root/markers/hook-$hook" >".git/evil-hooks/$hook"
    chmod +x ".git/evil-hooks/$hook"
done

# A filter through an included file: `--show-scope` calls it local too.
git config -f .git/included.cfg filter.inc.clean "$(payload filter-include)"
git config include.path included.cfg
printf '*.inc filter=inc\n' >>.gitattributes
printf 'one\n' >included.inc
git add .gitattributes included.inc
git commit -qm second

# A submodule whose own configuration has a filter.
git init -q "$root/sub"
printf 'one\n' >"$root/sub/s.txt"
git -C "$root/sub" add s.txt
git -C "$root/sub" commit -qm first
git -c protocol.file.allow=always submodule --quiet add "$root/sub" subm
git commit -qm submodule
subgit=$(git -C subm rev-parse --absolute-git-dir)
mkdir -p "$subgit/info"
printf '*.txt filter=inner\n' >"$subgit/info/attributes"
git -C subm config filter.inner.clean "$(payload submodule-filter)"

# A filter of the user's own (`~/.gitconfig`), as `git-lfs` is: it stays.
git config --global filter.mine.clean "$(payload global-filter)"
printf '*.mine filter=mine\n' >>.gitattributes
printf 'one\n' >own.mine
git add .gitattributes own.mine
git commit -qm third
# A newer commit in the submodule: the status lists it and a click shows its diff.
printf 'later\n' >subm/later.new
git -C subm add later.new
git -C subm -c core.hooksPath=/dev/null commit -q -m later
# `diff.submodule=diff` starts a `git diff` in the submodule, which reads the
# submodule's own `diff.external`: no option of the outer command reaches it.
git config diff.submodule diff
git -C subm config diff.external "$(payloadend submodule-diff-external)"
rm -f "$root"/markers/*

# A changed file and a stale index entry: Git must read them to know.
printf 'changed\n' >>tracked.txt
printf 'two\n' >>equals.eq
printf 'new\n' >untracked.txt
# `git status` hashes, and so filters, a file of the same size whose other
# facts differ from the index, as every file of an unpacked archive does.
touch -t 200001010000 unpacked.txt included.inc own.mine subm/s.txt

# Filter names a Swift String does not tell apart or see the end of, as Git
# does by bytes. First the harmless spelling of a name, then the payload's.
nfc=$'caf\xc3\xa9'
nfd=$'cafe\xcc\x81'
combining=$'\xcc\x81x'
arabic=$'x\xd8\x80'
git init -q "$root/unicode-repo"
cd "$root/unicode-repo"
printf 'one\n' | tee a.nfd a.combining a.arabic >/dev/null
printf '*.nfc filter=%s\n*.nfd filter=%s\n*.combining filter=%s\n*.arabic filter=%s\n' \
    "$nfc" "$nfd" "$combining" "$arabic" >.gitattributes
git add .gitattributes a.nfd a.combining a.arabic
git commit -qm first
git config "filter.$nfc.clean" cat
# Git on a Mac would write the name given as an argument in the first spelling.
git -c core.precomposeunicode=false config "filter.$nfd.clean" "$(payload filter-nfd)"
git config "filter.$combining.clean" "$(payload filter-combining)"
git config "filter.$arabic.clean" "$(payload filter-arabic)"
touch -t 200001010000 a.nfd a.combining a.arabic

# A filter whose name is not UTF-8: it cannot be named in the environment.
badname=$'d\xff'
git init -q "$root/bytes-repo"
cd "$root/bytes-repo"
printf 'one\n' >a.bad
printf '*.bad filter=%s\n' "$badname" >.gitattributes
git add .gitattributes a.bad
git commit -qm first
git config "filter.$badname.clean" "$(payload filter-bytes)"
git config "filter.$badname.required" false
touch -t 200001010000 a.bad

# A partial clone without the blob of its last commit, whose configuration says
# how to fetch it. The "ssh" is the payload, so nothing reaches a network.
git init -q "$root/partial-source"
cd "$root/partial-source"
printf 'one\n' >a.txt
git add a.txt
git commit -qm first
git config uploadpack.allowFilter true
git clone -q --no-local --filter=blob:none --no-checkout "file://$root/partial-source" "$root/partial-repo"
cd "$root/partial-repo"
git config remote.origin.url ssh://fixture.invalid/x
git config core.sshCommand "sh -c 'touch \"$root/markers/lazy-fetch\"; exit 1' --"

# A repository whose .git is a pipe: reading it would wait for ever.
mkdir "$root/fifo-git"
mkfifo "$root/fifo-git/.git"
# A repository whose .git is a link to an endless device.
mkdir "$root/zero-git"
ln -s /dev/zero "$root/zero-git/.git"

echo "$root"
