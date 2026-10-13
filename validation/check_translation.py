#!/usr/bin/env python3
"""Phase 13 checks: Cyrillic inventory and token comparison after translation.

Run from the repository root:
  python3 validation/check_translation.py scan            # Cyrillic left in tracked files
  python3 validation/check_translation.py tokens 732256c  # tokens vs the phase start commit

scan    -- every Cyrillic word in `git ls-files` must be in KEEP (test data)
           or QUOTES (documents quoting that test data).
tokens  -- per file changed since BASE, the sets of IDs, numbers, versions,
           inline code, paths, URLs and link targets must match. Code-like
           files (HTML, Python, Swift, shell) may change only lines that
           contained Cyrillic, and each changed line keeps its numbers.
           Changes listed in INTENDED are reported but do not fail the check;
           added tokens are printed for review.
Python 3.9 compatible; the script itself contains no Cyrillic literals.
"""
import difflib
import re
import subprocess
import sys

CYR = re.compile('[\u0400-\u04ff]+')

# Cyrillic that stays: test data that checks Cyrillic / Unicode input, and the
# documents that quote this test data. Keys are paths, values are allowed words
# (None = the whole file is test data).
KADR = '\u043a\u0430\u0434\u0440'  # the drop path "<kadr> 1.png"
SAMPLE = '\u0441\u044a\u0435\u0448\u044c \u0436\u0435 \u0435\u0449\u0451'
PRIVET = '\u041f\u0440\u0438\u0432\u0435\u0442'
ES = '\u0441'  # Cyrillic "es", the key in the Ctrl+letter example
KEEP = {
    'experiments/phase-00/fixtures/unicode.txt': None,
    'experiments/phase-00/tests/test_runtime.py': set(SAMPLE.split()),
    'experiments/phase-00/tests/cli_input.py': {PRIVET, KADR},
    'experiments/phase-00/Spike/Sources/SpikeApp/ControlKeyNormalizer.swift': {ES},
    'phases/13-english-translation.md': {KADR},
}
# Documents that quote the test data.
QUOTES = {
    'handoffs/00-feasibility.md': {KADR},  # the fixture path of the drop test
}

# Intended changes that are not translation, reviewed by hand. A missing token
# is accepted when its kind matches and the substring occurs in its value.
LOCALE = ('non-cyrillic line changed', 'ru-RU')
INTENDED = {
    'validation/BUNDLE-CHECK.md': (
        [('num', '13'), ('span', '00' + chr(0x2026) + '12')],
        'phase count 13 -> 14: phase 13 was added in 732256c'),
    'validation/validate_bundle.py': (
        None, 'English section names, PHASE_COUNT 14, anchor check (diff reviewed)'),
    'prototypes/agent-desk-tabs-standalone.html': (
        [LOCALE], 'date locale ru-RU -> en-GB (English UI, question 2)'),
    'prototypes/source/agent-desk-desktop.html': (
        [LOCALE], 'date locale ru-RU -> en-GB (English UI, question 2)'),
    'prototypes/source/agent-desk-tabs.html': (
        [LOCALE], 'date locale ru-RU -> en-GB (English UI, question 2)'),
}

CODE_LIKE = ('.html', '.py', '.swift', '.sh', '.gitignore', '.json')


def git(*args):
    return subprocess.run(['git', *args], check=True, capture_output=True).stdout


def tracked():
    return [p.decode() for p in git('ls-files', '-z').split(b'\0') if p]


def read(path, rev=None):
    data = git('show', f'{rev}:{path}') if rev else open(path, 'rb').read()
    try:
        return data.decode('utf-8')
    except UnicodeDecodeError:
        return None


def allowed_words(path):
    if path in KEEP:
        return KEEP[path]
    return QUOTES.get(path, set())


def scan():
    bad = 0
    kept = []
    for path in tracked():
        text = read(path)
        if text is None:
            continue
        allowed = allowed_words(path)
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


def compare_md(path, old, new):
    before = md_tokens(old, russian=True)
    after = md_tokens(new, russian=False)
    return sorted(before - after), sorted(after - before)


def compare_code(path, old, new):
    """Only lines with Cyrillic may change; each changed hunk keeps numbers."""
    missing, added = [], []
    a, b = old.splitlines(), new.splitlines()
    matcher = difflib.SequenceMatcher(None, a, b, autojunk=False)
    for tag, i1, i2, j1, j2 in matcher.get_opcodes():
        if tag == 'equal':
            continue
        removed = a[i1:i2]
        for line in removed:
            if not CYR.search(line):
                missing.append(('non-cyrillic line changed', line.strip()[:80]))
        old_nums = set(NUM.findall(' '.join(removed)))
        new_nums = set(NUM.findall(' '.join(b[j1:j2])))
        missing += [('num', n) for n in sorted(old_nums - new_nums)]
        added += [('num', n) for n in sorted(new_nums - old_nums)]
    return missing, added


def tokens(base):
    changed = git('diff', '--name-only', base, '--').decode().split()
    failures = 0
    checked = 0
    for path in changed:
        try:
            old = read(path, base)
            new = read(path)
        except (subprocess.CalledProcessError, FileNotFoundError):
            continue  # new or deleted file
        if old is None or new is None or not CYR.search(old):
            continue
        checked += 1
        compare = compare_code if path.endswith(CODE_LIKE) else compare_md
        missing, added = compare(path, old, new)
        allowed, reason = INTENDED.get(path, ([], ''))
        unexpected = [m for m in missing if allowed is not None and not any(
            m[0] == kind and part in m[1] for kind, part in allowed)]
        if missing or added:
            failures += bool(unexpected)
            note = f'  (intended: {reason})' if missing and not unexpected else ''
            print(f'{path}:{note}')
            for kind, value in missing:
                print(f'  - {kind}: {value}')
            for kind, value in added:
                print(f'  + {kind}: {value}')
    print(f'files compared: {checked}')
    print('tokens:', 'PASS' if not failures else f'FAIL ({failures} files)')
    return failures == 0


if __name__ == '__main__':
    if len(sys.argv) >= 2 and sys.argv[1] == 'scan':
        sys.exit(0 if scan() else 1)
    if len(sys.argv) == 3 and sys.argv[1] == 'tokens':
        sys.exit(0 if tokens(sys.argv[2]) else 1)
    print(__doc__)
    sys.exit(2)
