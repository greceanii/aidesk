#!/usr/bin/env python3
"""Validate documentation links, phase/prompt pairs, and initial package checksums."""
from pathlib import Path
import argparse
import hashlib
import json
import re
import sys
from urllib.parse import unquote


def inspect(root: Path, verify_manifest: bool = False):
    errors = []
    files = sorted(p for p in root.rglob('*') if p.is_file())
    phase_files = sorted((root / 'phases').glob('[0-9][0-9]-*.md'))
    prompt_files = sorted((root / 'prompts').glob('[0-9][0-9]-*.txt'))
    if len(phase_files) != 12:
        errors.append(f'Expected 12 phases, found {len(phase_files)}')
    if {p.stem for p in phase_files} != {p.stem for p in prompt_files}:
        errors.append('Phase/prompt identifiers differ')
    expected = [f'{i:02d}' for i in range(12)]
    if [p.stem[:2] for p in phase_files] != expected:
        errors.append('Phase numbering is not 00..11')
    for path in files:
        if path.suffix != '.md':
            continue
        body = path.read_text(encoding='utf-8')
        for match in re.finditer(r'\]\(([^)]+)\)', body):
            target = match.group(1).split('#', 1)[0].strip('<>')
            if not target or re.match(r'^[a-zA-Z]+:', target):
                continue
            local_path = (path.parent / unquote(target)).resolve()
            if not local_path.exists():
                errors.append(f'{path.relative_to(root)}: missing link {target}')
    sections = ['## Цель', '## Входные материалы', '## Пошаговая работа',
                '## Проверки', '## Выходные материалы', '## Критерии завершения',
                '## Передача следующей сессии']
    for path in phase_files:
        body = path.read_text(encoding='utf-8')
        for section in sections:
            if section not in body:
                errors.append(f'{path.name}: missing section {section}')
        prompt = root / 'prompts' / (path.stem + '.txt')
        if prompt.exists():
            text = prompt.read_text(encoding='utf-8')
            for required in ['STATUS.md', path.name, 'handoffs/', 'validation/',
                             '/Users/macbook/Sites/brteam-tasks/aideskdocs']:
                if required not in text:
                    errors.append(f'{prompt.name}: missing {required}')
    for required in ['AGENTS.md', 'CLAUDE.md', 'START-HERE.md', 'STATUS.md',
                     'PRODUCT.md', 'ARCHITECTURE.md', 'TESTING.md', 'ROADMAP.md',
                     'ACCEPTANCE.md', 'prototypes/agent-desk-tabs-standalone.html',
                     'prototypes/source/agent-desk-tabs.html',
                     'prototypes/screenshots/main.png',
                     'prototypes/screenshots/sessions-popup.png',
                     'references/phpstorm-workflow.jpg']:
        path = root / required
        if not path.is_file() or path.stat().st_size == 0:
            errors.append(f'Missing/empty required file: {required}')
    if verify_manifest:
        manifest_path = root / 'MANIFEST.json'
        if not manifest_path.exists():
            errors.append('MANIFEST.json missing')
        else:
            manifest = json.loads(manifest_path.read_text(encoding='utf-8'))
            for item in manifest['files']:
                path = root / item['path']
                if not path.is_file():
                    errors.append(f'Manifest file missing: {item["path"]}')
                elif hashlib.sha256(path.read_bytes()).hexdigest() != item['sha256']:
                    errors.append(f'Checksum changed: {item["path"]}')
    return {'status': 'PASS' if not errors else 'FAIL', 'phase_count': len(phase_files),
            'prompt_count': len(prompt_files), 'file_count': len(files),
            'total_bytes': sum(p.stat().st_size for p in files), 'errors': errors}


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('root', nargs='?', type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument('--verify-manifest', action='store_true',
                        help='Verify initial snapshot; expected to change after development edits')
    args = parser.parse_args()
    result = inspect(args.root.resolve(), args.verify_manifest)
    print(json.dumps(result, ensure_ascii=False, indent=2))
    sys.exit(0 if result['status'] == 'PASS' else 1)
