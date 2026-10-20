#!/usr/bin/env python3
"""Phase 13 checks: Cyrillic inventory and token comparison after translation.

Run from anywhere in the repository:
  python3 validation/check_translation.py scan                    # Cyrillic left in tracked files
  python3 validation/check_translation.py tokens 732256c 01d023d  # tokens vs the Russian originals

scan    -- every Cyrillic word in `git ls-files` must be in KEEP (test data
           and the documents that quote it).
tokens  -- compares the working tree with BASE. With two bases, the base is
           their merge (`git merge-tree`): phase 13 started at 732256c and
           later merged main (01d023d, PR #1 review fixes, still Russian), so
           the Russian originals are the merge of both. Per changed file:
           Markdown / text -- the sets of IDs, numbers, versions, inline code,
           paths, URLs and link targets must match;
           code-like files (HTML, Python, Swift, shell) -- only lines with
           Cyrillic may change, one new line per old line, keeping the code
           around the Cyrillic text and the numbers; added or removed lines
           fail. Deleted files and text that turned binary fail; added files
           are left to `scan`. Changes in INTENDED and REPLACED were reviewed
           by hand; added tokens are printed for review.
Python 3.9 compatible; the script itself contains no Cyrillic literals.
"""
import difflib
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
CYR = re.compile('[\u0400-\u04ff]+')

# Cyrillic that stays. Keys are paths, values are allowed words
# (None = the whole file is test data).
KADR = '\u043a\u0430\u0434\u0440'  # the drop path "<kadr> 1.png"
SAMPLE = '\u0441\u044a\u0435\u0448\u044c \u0436\u0435 \u0435\u0449\u0451'
PRIVET = '\u041f\u0440\u0438\u0432\u0435\u0442'
KEEP = {
    'app/AIDeskTests/TimelineAppTests.swift': {'\u041a\u042d\u0428', '\u041a\u043e\u0440\u0437\u0438\u043d\u0430', '\u041f\u0440\u043e\u0432\u0435\u0440\u0438\u0442\u044c', '\u041f\u0440\u043e\u0435\u043a\u0442', '\u0438', '\u043a\u043e\u0440\u0437\u0438\u043d\u0430', '\u043a\u044d\u0448', '\u043b\u043e\u0433\u0438'},
    'app/Packages/AIDeskCore/Tests/AIDeskCoreTests/TimelineTests.swift': {'\u041a\u042d\u0428', '\u041f\u0440\u043e\u0432\u0435\u0440\u0438\u0442\u044c', '\u0438', '\u043a\u043e\u0440\u0437\u0438\u043d\u044b', '\u043a\u044d\u0448'},
    'app/Packages/AIDeskCore/Tests/AIDeskStoreTests/NotesStoreTests.swift': {'\u041a\u041e\u0420\u0417\u0418\u041d\u0423', '\u041f\u0440\u043e\u0432\u0435\u0440\u0438\u0442\u044c', '\u0420\u0435\u0432\u044c\u044e', '\u0421\u043f\u0440\u043e\u0441\u0438\u0442\u044c', '\u0434\u0435\u0442\u0430\u043b\u0438', '\u0437\u0430\u0434\u0430\u0447\u0443', '\u0438', '\u043a\u043e\u0440\u0437\u0438\u043d', '\u043a\u043e\u0440\u0437\u0438\u043d\u0443', '\u043a\u043e\u0440\u0437\u0438\u043d\u044b', '\u043a\u044d\u0448', '\u043f\u0440\u043e', '\u043f\u0440\u043e\u0432\u0435\u0440\u0438\u0442\u044c'},
    # Test data that checks Cyrillic / Unicode input.
    'experiments/phase-00/fixtures/unicode.txt': None,
    'app/Fixtures/unicode.txt': None,  # the same fixture, used by the app's PTY tests (phase 02)
    # Phase 03: a Cyrillic project path, title and search query (Unicode test data).
    'app/Packages/AIDeskCore/Tests/AIDeskCoreTests/NavigationTests.swift': {'\u043f\u0440\u043e\u0435\u043a\u0442', '\u041c\u0438\u0433\u0440\u0430\u0446\u0438\u044f', '\u043f\u043b\u0430\u0442\u0435\u0436\u0435\u0439', '\u041f\u0440\u043e\u0435\u043a\u0442', '\u043c\u0438\u0433\u0440\u0430\u0446\u0438\u044f'},
    'app/Packages/AIDeskCore/Tests/AIDeskCoreTests/ProjectStoreTests.swift': {'\u041f\u043e\u0434\u0434\u0435\u0440\u0436\u043a\u0430', '\u043f\u0440\u043e\u0435\u043a\u0442'},
    'experiments/phase-00/tests/test_runtime.py': set(SAMPLE.split()),
    'experiments/phase-00/tests/cli_input.py': {PRIVET, KADR},
    # Phase 05: Cyrillic project paths, titles, groups, event metadata and
    # recorded output in the store, recording and restore tests (Unicode test data).
    'app/AIDeskTests/PersistenceTests.swift': {'\u041c\u043e\u0439', '\u041f\u0440\u043e\u0435\u043a\u0442\u044b', '\u0448\u0435\u043b\u043b'},
    'app/Packages/AIDeskCore/Tests/AIDeskCoreTests/TranscriptTests.swift': {'\u043a\u0440\u0430\u0441\u043d\u044b\u0439', '\u0441\u0435\u0441\u0441\u0438\u044f', '\u0441\u0442\u0440\u043e\u043a\u0430'},
    'app/Packages/AIDeskCore/Tests/AIDeskStoreTests/ProjectListImportTests.swift': {'\u0417\u0432\u0451\u0437\u0434\u044b', '\u043f\u0440\u043e\u0435\u043a\u0442'},
    'app/Packages/AIDeskCore/Tests/AIDeskStoreTests/SQLiteSessionStoreTests.swift': {'\u041a\u043b\u0438\u0435\u043d\u0442\u044b', '\u041f\u0440\u043e\u0435\u043a\u0442', '\u0430\u0431\u0432', '\u0434\u043b\u0438\u043d\u043d\u0430\u044f', '\u043e\u0447\u0435\u043d\u044c', '\u043f\u0430\u043f\u043a\u0430', '\u043f\u0440\u043e\u0431\u0435\u043b\u043e\u043c', '\u043f\u0440\u043e\u0435\u043a\u0442', '\u0440\u0435\u0432\u044c\u044e', '\u0441'},
    'app/Packages/AIDeskCore/Tests/AIDeskStoreTests/StoreMigrationTests.swift': {'\u0414\u0430\u043d\u043d\u044b\u0435', '\u041f\u0440\u043e\u0435\u043a\u0442', '\u043f\u0440\u043e\u0435\u043a\u0442'},
    # Phase 06: a UTF-8 file with a Cyrillic greeting and a UTF-16 one with
    # Cyrillic text, saved back byte for byte (Unicode test data).
    'app/Packages/AIDeskCore/Tests/AIDeskCoreTests/FilesTests.swift': {'\u043f\u0440\u0438\u0432\u0435\u0442', '\u0442\u0435\u043a\u0441\u0442'},
    # Documents that quote this test data.
    'handoffs/00-feasibility.md': {KADR},  # the fixture path of the drop test
    'phases/13-english-translation.md': {KADR},  # names the drop-path test data
}

# Intended changes that are not translation, reviewed by hand: the exact
# missing tokens that are accepted (None = any change in the file).
INTENDED = {
    'validation/BUNDLE-CHECK.md': (
        [('num', '13'), ('span', '00' + chr(0x2026) + '12')],
        'phase count 13 -> 14: phase 13 was added in 732256c'),
    'validation/validate_bundle.py': (
        None, 'English section names, PHASE_COUNT 14, anchor check (diff reviewed)'),
}

# Intended replacements in code, applied to the base text before the
# comparison, so the rest of every changed line must still match.
LOCALE = ('ru-RU', 'en-GB')  # English UI dates (user answer 2)
# The mockups persist widget state with Russian values (catalogueGroup);
# a new schema makes them drop that state instead of restoring it.
TABS_SCHEMA = ('desktop-tabs-v1', 'desktop-tabs-v2')
REPLACED = {
    # Code comments are English (AGENTS.md rule 2): the letter is its code point.
    'experiments/phase-00/Spike/Sources/SpikeApp/ControlKeyNormalizer.swift': [
        ('"\u0441"', 'U+0441')],
    'prototypes/agent-desk-tabs-standalone.html': [LOCALE, TABS_SCHEMA],
    'prototypes/source/agent-desk-desktop.html': [LOCALE, ('desktop-v1', 'desktop-v2')],
    'prototypes/source/agent-desk-editor.html': [LOCALE],
    'prototypes/source/agent-desk-tabs.html': [LOCALE, TABS_SCHEMA],
}

CODE_LIKE = ('.html', '.py', '.swift', '.sh', '.gitignore', '.json')


def git(*args):
    return subprocess.run(['git', *args], cwd=ROOT, check=True,
                          capture_output=True).stdout


def tracked():
    return [p.decode() for p in git('ls-files', '-z').split(b'\0') if p]


def read(path, rev=None):
    data = git('show', f'{rev}:{path}') if rev else (ROOT / path).read_bytes()
    try:
        return data.decode('utf-8')
    except UnicodeDecodeError:
        return None


def scan():
    bad = 0
    kept = []
    for path in tracked():
        if not (ROOT / path).is_file():
            continue  # deleted in the working tree
        text = read(path)
        if text is None:
            continue
        allowed = KEEP.get(path, set())
        for number, line in enumerate(text.splitlines(), 1):
            words = CYR.findall(line)
            if not words:
                continue
            if allowed is None or set(words) <= allowed:
                kept.append(f'{path}:{number}')
                continue
            bad += 1
            print(f'CYRILLIC {path}:{number}: {line.strip()[:100]}')
    print(f'kept lines (exceptions): {len(kept)}')
    for item in kept:
        print(f'  keep {item}')
    print('scan:', 'PASS' if not bad else f'FAIL ({bad} lines)')
    return bad == 0


# --- token extraction for Markdown / text -----------------------------------

FENCE = re.compile(r'^```.*?^```', re.M | re.S)
SPAN = re.compile(r'`([^`\n]+)`')
URL = re.compile(r'https?://[^\s)>\]"\'`]+')
LINK = re.compile(r'\]\(([^)]+)\)')
ID = re.compile(r'\b(?:[A-Z]+-)*[A-Z]+\d+[A-Za-z0-9]*\b', re.A)
PATH = re.compile(
    r'(?:~|\.{1,2})?/[\w.$*@-]+(?:/[\w.$*@-]*)*'
    r'|\b[\w.-]+(?:/[\w.-]+)*\.(?:md|txt|py|swift|sh|json|html|png|jpg|toml'
    r'|plist|log|sock|resolved|app)\b', re.A)
NUM = re.compile(r'\d+(?:\.\d+)*')
COMMENT = re.compile(r'\s+(?:#|//)\s.*$')


def code_lines(block):
    result = set()
    for line in block.splitlines()[1:-1]:
        line = COMMENT.sub('', line).rstrip()
        if line and not CYR.search(line):
            result.add(('code', line))
    return result


def md_tokens(text, russian):
    tokens = set()
    for block in FENCE.findall(text):
        tokens |= code_lines(block)
    prose = FENCE.sub(' ', text)
    for span in SPAN.findall(prose):
        if not CYR.search(span):
            tokens.add(('span', span))
    prose = SPAN.sub(' ', prose)
    for target in LINK.findall(prose):
        tokens.add(('link', target.split('#', 1)[0]))
    prose = LINK.sub(' ', prose)
    for url in URL.findall(prose):
        tokens.add(('url', url.rstrip('.,;:')))
    prose = URL.sub(' ', prose)
    for path in PATH.findall(prose):
        tokens.add(('path', path.rstrip('.')))
    for ident in ID.findall(prose):
        tokens.add(('id', ident))
    if russian:  # decimal comma, thin-space thousands
        prose = re.sub(r'(?<=\d),(?=\d)', '.', prose)
        prose = re.sub('(?<=\\d)[ \u00a0\u202f](?=\\d{3}\\b)', '', prose)
    else:  # English thousands separator
        prose = re.sub(r'(?<=\d),(?=\d{3}\b)', '', prose)
    for number in NUM.findall(prose):
        tokens.add(('num', number))
    return tokens


def compare_md(old, new):
    before = md_tokens(old, russian=bool(CYR.search(old)))
    after = md_tokens(new, russian=False)
    return sorted(before - after), sorted(after - before)


# Text with Cyrillic: the whole run between quotes, tags, braces or HTML
# entities (translation may reorder the Latin words in it, "<review> API" ->
# "API review"); the code around it must stay.
PHRASE = re.compile('[^\'"`<>{}&\n]*[\u0400-\u04ff][^\'"`<>{}&\n]*')


def keeps_code(old, new):
    """True when NEW keeps, in order, every part of OLD outside Cyrillic."""
    parts = PHRASE.split(old)
    if not new.startswith(parts[0]) or not new.endswith(parts[-1]):
        return False
    pos, end = len(parts[0]), len(new) - len(parts[-1])
    for part in parts[1:-1]:
        pos = new.find(part, pos, end)
        if pos < 0:
            return False
        pos += len(part)
    return pos <= end


def compare_code(old, new):
    """Each changed line had Cyrillic and keeps its code; hunks keep numbers."""
    missing, added = [], []
    a, b = old.splitlines(), new.splitlines()
    matcher = difflib.SequenceMatcher(None, a, b, autojunk=False)
    for tag, i1, i2, j1, j2 in matcher.get_opcodes():
        if tag == 'equal':
            continue
        removed, inserted = a[i1:i2], b[j1:j2]
        if len(removed) != len(inserted):
            missing.append(('line count changed',
                            f'lines {i1 + 1}-{i2} -> {j1 + 1}-{j2}'))
            added += [('line', line) for line in inserted]
        for line, new_line in zip(removed, inserted):
            if not CYR.search(line):
                missing.append(('non-cyrillic line changed', line))
            elif not keeps_code(line, new_line):
                missing.append(('code around cyrillic changed', line))
        old_nums = set(NUM.findall(' '.join(removed)))
        new_nums = set(NUM.findall(' '.join(inserted)))
        missing += [('num', n) for n in sorted(old_nums - new_nums)]
        added += [('num', n) for n in sorted(new_nums - old_nums)]
    return missing, added


def base_tree(bases):
    if len(bases) == 1:
        return bases[0]
    result = subprocess.run(['git', 'merge-tree', '--write-tree', *bases],
                            cwd=ROOT, capture_output=True, text=True)
    if result.returncode != 0:
        print(f'bases {" ".join(bases)} do not merge cleanly:')
        print(result.stdout or result.stderr)
        sys.exit(2)
    return result.stdout.split()[0]


def changed_files(base):
    fields = git('diff', '--name-status', '--no-renames', '-z', base, '--')
    fields = fields.decode().split('\0')
    return list(zip(fields[0::2], fields[1::2]))


def compare_file(path, base):
    """Returns (missing, added, notes) for a file changed since BASE."""
    old, new = read(path, base), read(path)
    if old is None and new is None:
        return None  # binary in both versions (screenshots)
    if old is None or new is None:
        return [('file', 'text <-> binary')], [], []
    notes = []
    for before, after in REPLACED.get(path, []):
        count = old.count(before)
        if not count:
            return [('replacement not in base', before)], [], []
        old = old.replace(before, after)
        notes.append(f'replaced {before} -> {after} ({count}x)')
    compare = compare_code if path.endswith(CODE_LIKE) else compare_md
    missing, added = compare(old, new)
    return missing, added, notes


def tokens(bases):
    base = base_tree(bases)
    failures = checked = binary = added_files = 0
    for status, path in changed_files(base):
        if status == 'A':
            added_files += 1
            continue  # no original; new Cyrillic is caught by scan
        if status != 'M':
            failures += 1
            print(f'{path}: {"deleted" if status == "D" else "status " + status}')
            continue
        result = compare_file(path, base)
        if result is None:
            binary += 1
            continue
        checked += 1
        missing, added, notes = result
        allowed, reason = INTENDED.get(path, ([], ''))
        unexpected = [] if allowed is None else [m for m in missing if m not in allowed]
        if not (missing or added or notes):
            continue
        failures += bool(unexpected)
        intended = f'  (intended: {reason})' if missing and not unexpected else ''
        print(f'{path}:{intended}')
        for note in notes:
            print(f'  = {note}')
        for kind, value in missing:
            print(f'  - {kind}: {value.strip()[:100]}')
        for kind, value in added:
            print(f'  + {kind}: {value.strip()[:100]}')
    print(f'files compared: {checked}; binary skipped: {binary}; '
          f'added (left to scan): {added_files}')
    print('tokens:', 'PASS' if not failures else f'FAIL ({failures} files)')
    return failures == 0


if __name__ == '__main__':
    if len(sys.argv) == 2 and sys.argv[1] == 'scan':
        sys.exit(0 if scan() else 1)
    if len(sys.argv) in (3, 4) and sys.argv[1] == 'tokens':
        sys.exit(0 if tokens(sys.argv[2:]) else 1)
    print(__doc__)
    sys.exit(2)
