"""Resolve Voxl's version from stable Git tags."""

import os
import re
import subprocess


def is_release_tag(tag):
    """
    >>> is_release_tag('v0.12.3')
    True
    >>> any(map(is_release_tag, ['1.2.3', 'v1.2', 'v1.02.3', 'v1.2.3-rc.1']))
    False
    """
    return re.fullmatch(r'v(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){2}', tag) is not None


def latest_tag(*, skip_head=False):
    # The last field is the target commit for both lightweight and annotated tags.
    refs = subprocess.check_output([
        'git', 'for-each-ref', '--sort=version:refname',
        '--format=%(refname:strip=2) %(objectname) %(*objectname)', 'refs/tags/v*',
    ], text=True)
    tags = {}
    for line in refs.splitlines():
        tag, *objects = line.split()
        if is_release_tag(tag):
            tags[objects[-1]] = tag

    history = subprocess.check_output(['git', 'rev-list', '--first-parent', 'HEAD'], text=True)
    for commit in history.splitlines()[1 if skip_head else 0:]:
        if commit in tags:
            return tags[commit]
    return None


if __name__ == '__main__':
    if os.getenv('GITHUB_REF_TYPE') == 'tag':
        tag = os.environ['GITHUB_REF_NAME']
        if not is_release_tag(tag):
            raise SystemExit('Expected a stable version tag such as v1.2.3')
    else:
        tag = latest_tag() or 'v0.0.0'
    print(tag[1:])
