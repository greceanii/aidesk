#!/usr/bin/env python3
"""Validate the AIDesk plan: phases, step IDs, links, anchors, STATUS, ACCEPTANCE.

Run from anywhere: python3 validation/validate_bundle.py [root]
Python 3.9 compatible.
"""
from pathlib import Path
import argparse
import functools
import html
import json
import re
import sys
from urllib.parse import unquote

PHASE_COUNT = 22
SKIP_DIRS = {'.git', 'app', 'experiments'}
REPO_PATH = '/Users/macbook/Sites/aidesk'
# Old locations, assembled so this file does not match itself.
STALE = ['brteam-tasks/' + 'aideskdocs', 'aideskdocs-' + 'IMPORTANT']
SECTIONS = [
    '## Goal',
    '## Dependencies',
    '## Inputs',
    '## Steps',
    '## Checks',
    '## Outputs',
    '## Completion criteria',
    '## Out of scope',
]
REQUIRED = [
    'AGENTS.md', 'CLAUDE.md', 'START-HERE.md', 'STATUS.md', 'PRODUCT.md',
    'UX.md', 'DESIGN-SYSTEM.md', 'ARCHITECTURE.md', 'DATA-MODEL.md', 'CLI-INTEGRATION.md',
    'PERFORMANCE.md', 'TESTING.md', 'ROADMAP.md', 'RISKS.md',
    'ACCEPTANCE.md', 'SOURCES.md', 'decisions/INDEX.md',
    'decisions/TEMPLATE.md', 'handoffs/TEMPLATE.md',
    'validation/TEMPLATE.md', 'validation/perf-smoke.md',
    'prompts/RUN-PHASE.txt', '.claude/commands/phase.md',
    'prototypes/agent-desk-tabs-standalone.html',
    'prototypes/screenshots/main.png',
    'prototypes/screenshots/sessions-popup.png',
    'references/phpstorm-workflow.jpg',
]


def plan_files(root):
    result = []
    for path in sorted(root.rglob('*')):
        rel = path.relative_to(root)
        if rel.parts and rel.parts[0] in SKIP_DIRS:
            continue
        if path.is_file():
            result.append(path)
    return result


FENCE = re.compile(r'^[ \t]*(`{3,}|~{3,})(.*)$')
HEADING = re.compile(r'^ {0,3}#{1,6}(?:[ \t]+(.*?))?(?:[ \t]+#+)?[ \t]*$')
CODE_SPAN = re.compile(r'(`+)(.+?)\1')


def heading_text(raw):
    """The text GitHub renders for a heading: no link targets, tags, markup."""
    parts = CODE_SPAN.split(raw)
    text = ''
    # split() yields: text, backticks, code, text, backticks, code, ...
    for index, part in enumerate(parts):
        if index % 3 == 2:
            text += part  # code span content is kept as is
        elif index % 3 == 0:
            part = re.sub(r'!?\[([^\]]*)\]\([^)]*\)', r'\1', part)
            part = re.sub(r'<[^>]+>', '', part)
            part = re.sub(r'(?<!\w)_+|_+(?!\w)', '', part)  # emphasis, not snake_case
            text += html.unescape(part)
    return text.strip()


@functools.lru_cache(maxsize=None)
def heading_anchors(path):
    """GitHub anchors of the Markdown headings in a file (github-slugger)."""
    anchors = set()
    seen = {}
    fence = None
    for line in path.read_text(encoding='utf-8').splitlines():
        match = FENCE.match(line)
        if fence:
            if (match and match.group(1)[0] == fence[0]
                    and len(match.group(1)) >= len(fence) and not match.group(2).strip()):
                fence = None
            continue
        if match and not (match.group(1)[0] == '`' and '`' in match.group(2)):
            fence = match.group(1)
            continue
        heading = HEADING.match(line)
        if not heading:
            continue
        text = heading_text(heading.group(1) or '').lower()
        slug = re.sub(r'[^\w\- ]', '', text).replace(' ', '-')
        anchor = slug
        while anchor in seen:
            seen[slug] += 1
            anchor = f'{slug}-{seen[slug]}'
        seen[anchor] = 0
        anchors.add(anchor)
    return frozenset(anchors)


def check_links(root, files, errors):
    for path in files:
        if path.suffix != '.md':
            continue
        body = path.read_text(encoding='utf-8')
        rel = path.relative_to(root)
        for match in re.finditer(r'\]\(([^)]+)\)', body):
            target, _, anchor = match.group(1).strip('<>').partition('#')
            if re.match(r'^[a-zA-Z]+:', target):
                continue
            linked = (path.parent / unquote(target)).resolve() if target else path
            if not linked.exists():
                errors.append(f'{rel}: missing link {target}')
            elif anchor and linked.suffix == '.md':
                if unquote(anchor) not in heading_anchors(linked):
                    errors.append(f'{rel}: missing anchor {target}#{anchor}')


def check_stale_paths(root, files, errors):
    for path in files:
        rel = path.relative_to(root)
        if path.suffix not in ('.md', '.txt', '.py', '.json'):
            continue
        if rel.parts[0] == 'decisions' and path.name.startswith('ADR-'):
            continue  # ADRs record history, including old locations
        body = path.read_text(encoding='utf-8')
        for stale in STALE:
            if stale in body:
                errors.append(f'{rel}: stale path {stale}')


def check_phases(root, errors):
    phases = sorted((root / 'phases').glob('[0-9][0-9]-*.md'))
    ids = [p.name[:2] for p in phases]
    expected = [f'{i:02d}' for i in range(PHASE_COUNT)]
    if ids != expected:
        errors.append(f'Phase numbering {ids} != 00..{PHASE_COUNT - 1:02d}')
    for path in phases:
        body = path.read_text(encoding='utf-8')
        for section in SECTIONS:
            if section not in body:
                errors.append(f'{path.name}: missing section {section}')
        nn = path.name[:2]
        steps = [int(s) for s in re.findall(r'\*\*' + nn + r'\.(\d+)\*\*', body)]
        if not steps:
            errors.append(f'{path.name}: no step IDs **{nn}.k**')
        elif steps != list(range(1, len(steps) + 1)):
            errors.append(f'{path.name}: step IDs not consecutive: {steps}')
        foreign = set(re.findall(r'\*\*(\d\d)\.\d+\*\*', body)) - {nn}
        if foreign:
            errors.append(f'{path.name}: step IDs of other phases {foreign}')
    return phases


def check_status_and_roadmap(root, phases, errors):
    status = (root / 'STATUS.md').read_text(encoding='utf-8')
    roadmap = (root / 'ROADMAP.md').read_text(encoding='utf-8')
    for path in phases:
        link = f'phases/{path.name}'
        if link not in status:
            errors.append(f'STATUS.md: no link to {link}')
        if link not in roadmap:
            errors.append(f'ROADMAP.md: no link to {link}')
    known = {p.name[:2] for p in phases}
    row = re.compile(r'^\| (\d\d) \| \[[^\]]+\]\(phases/[^)]+\) \| ([^|]+) \|', re.M)
    rows = row.findall(status)
    if len(rows) != len(phases):
        errors.append(f'STATUS.md: {len(rows)} phase rows, expected {len(phases)}')
    for nn, deps in rows:
        for dep in re.findall(r'\d\d', deps):
            if dep not in known or int(dep) >= int(nn):
                errors.append(f'STATUS.md: phase {nn} has bad dependency {dep}')


def check_acceptance(root, phases, errors):
    body = (root / 'ACCEPTANCE.md').read_text(encoding='utf-8')
    ids = set(re.findall(r'^\| (A\d\d) \|', body, re.M))
    known = {p.name[:2] for p in phases}
    for aid, cell in re.findall(r'^\| (A\d\d) \| [^|]+ \| ([^|]+) \|', body, re.M):
        for nn in re.findall(r'\d\d', cell):
            if nn not in known:
                errors.append(f'ACCEPTANCE.md: {aid} refers to phase {nn}')
    for path in phases:
        text = path.read_text(encoding='utf-8')
        for aid in set(re.findall(r'\bA\d\d\b', text)) - ids:
            errors.append(f'{path.name}: unknown acceptance {aid}')


def check_launchers(root, errors):
    for rel in ('prompts/RUN-PHASE.txt', '.claude/commands/phase.md'):
        path = root / rel
        if not path.is_file():
            continue
        text = path.read_text(encoding='utf-8')
        for required in ('START-HERE.md', REPO_PATH):
            if required not in text:
                errors.append(f'{rel}: missing {required}')


def inspect(root):
    errors = []
    files = plan_files(root)
    for rel in REQUIRED:
        path = root / rel
        if not path.is_file() or path.stat().st_size == 0:
            errors.append(f'Missing/empty required file: {rel}')
    check_links(root, files, errors)
    check_stale_paths(root, files, errors)
    phases = check_phases(root, errors)
    check_status_and_roadmap(root, phases, errors)
    check_acceptance(root, phases, errors)
    check_launchers(root, errors)
    return {
        'status': 'PASS' if not errors else 'FAIL',
        'phase_count': len(phases),
        'file_count': len(files),
        'errors': errors,
    }


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    default_root = Path(__file__).resolve().parents[1]
    parser.add_argument('root', nargs='?', type=Path, default=default_root)
    args = parser.parse_args()
    result = inspect(args.root.resolve())
    print(json.dumps(result, ensure_ascii=False, indent=2))
    sys.exit(0 if result['status'] == 'PASS' else 1)
