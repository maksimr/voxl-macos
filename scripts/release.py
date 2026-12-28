"""Tag the published main commit and push only that tag to origin."""

import argparse
import subprocess

from version import latest_tag


def next_tag(tag, bump):
    """
    >>> next_tag('v0.0.0', 'minor')
    'v0.1.0'
    >>> [next_tag('v1.2.9', bump) for bump in ('patch', 'minor', 'major')]
    ['v1.2.10', 'v1.3.0', 'v2.0.0']
    """
    major, minor, patch = map(int, tag[1:].split('.'))
    if bump == 'major':
        return f'v{major + 1}.0.0'
    if bump == 'minor':
        return f'v{major}.{minor + 1}.0'
    return f'v{major}.{minor}.{patch + 1}'


def git(*args):
    return subprocess.check_output(['git', *args], text=True).strip()


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('bump', choices=['patch', 'minor', 'major'])
    args = parser.parse_args()

    if git('branch', '--show-current') != 'main' or git('status', '--porcelain'):
        raise SystemExit('Release from a clean main branch.')
    git('fetch', '--tags', 'origin', 'main')
    head = git('rev-parse', 'HEAD')
    if head != git('rev-parse', 'FETCH_HEAD'):
        raise SystemExit('Sync main with origin/main before releasing.')

    previous = latest_tag()
    if previous and git('rev-list', '-1', f'refs/tags/{previous}') == head:
        raise SystemExit(f'HEAD already has tag {previous}.')
    tag = next_tag(previous or 'v0.0.0', args.bump)
    git('tag', '-a', tag, '-m', f'Voxl {tag[1:]}', head)
    if subprocess.call(['git', 'push', '--no-follow-tags', 'origin', f'refs/tags/{tag}']):
        raise SystemExit(f'Kept local tag {tag}. Retry with git push origin refs/tags/{tag}')
