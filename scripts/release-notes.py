"""Print GitHub release notes for HEAD, starting after the previous tag."""

import re
import subprocess


def release_notes(messages):
    r"""
    >>> release_notes(['ci: Build', 'fix(menu): Sort hosts', 'feat: Share'])
    '## Features\n\n- Share\n\n## Fixes\n\n- Sort hosts'
    >>> release_notes(['feat(auth)!: Rotate tokens\n\nBREAKING CHANGE: Reconnect.'])
    '## Breaking changes\n\n- Rotate tokens. Reconnect.'
    """
    sections = {'breaking': 'Breaking changes', 'feat': 'Features', 'fix': 'Fixes', 'perf': 'Performance'}
    entries = {key: [] for key in sections}
    for message in messages:
        match = re.match(r'([a-z]+)(?:\([^)]+\))?(!)?: (.+)', message)
        if not match:
            continue
        kind, breaking, subject = match.groups()
        migration = re.search(r'^BREAKING[ -]CHANGE: (.+)', message, re.MULTILINE)
        if breaking or migration:
            kind = 'breaking'
        if migration:
            subject += '. ' + migration[1]
        if kind in entries:
            entries[kind].append('- ' + subject)

    notes = []
    for key, title in sections.items():
        if entries[key]:
            notes.extend(['## ' + title, '\n'.join(entries[key])])
    return '\n\n'.join(notes) or 'Maintenance release.'


if __name__ == '__main__':
    previous = subprocess.run(
        ['git', 'describe', '--tags', '--first-parent', '--abbrev=0', 'HEAD^'],
        capture_output=True, text=True,
    ).stdout.strip()
    revisions = f'refs/tags/{previous}..HEAD' if previous else 'HEAD'
    log = subprocess.check_output(
        ['git', 'log', '--reverse', '--no-merges', '-z', '--format=%B', revisions, '--'],
        encoding='utf-8',
    )
    print(release_notes(log.split('\0')))
