"""Register official archives saved through the normal browser download UI.

Offline only: preserve original bytes/provenance and queue drafts, never publish.
"""
import argparse
import hashlib
import json
import re
import zipfile
from pathlib import Path
import pipeline

ROOT = Path(__file__).resolve().parent.parent
STATE_FIELDS = ('status', 'candidateFile', 'candidateQuestions', 'issues', 'images',
                'nativeObjects', 'errorType', 'error')


def read(path):
    return json.loads(path.read_text(encoding='utf8'))


def source_path(root, value):
    relative = Path(value)
    path = (root / relative).resolve()
    if relative.is_absolute() or '..' in relative.parts or not str(value).startswith(('data/originals/', 'data/inbox/')):
        raise ValueError('Originals/inbox project-relative archive path required')
    path.relative_to(root.resolve())
    if path.suffix.lower() != '.zip':
        raise ValueError('ZIP archive required')
    return path


def verify_archive(row, root=ROOT):
    pipeline.official_url(row['sourceUrl'])
    if row.get('collectionMethod') != 'official-browser' or row.get('downloadVerified') is not True:
        raise ValueError('Observed official browser download receipt required')
    if row.get('examType') not in ('national', 'local') or type(row.get('year')) is not int or not 2017 <= row['year'] <= 2100:
        raise ValueError('Exam/year must be reviewed explicitly')
    if not row.get('filename') or not row.get('termsNote') or not re.fullmatch(r'[0-9a-f]{64}', row.get('sha256', '')):
        raise ValueError('Filename, terms review note and SHA-256 required')
    path = source_path(root, row['path'])
    if not 0 < path.stat().st_size <= pipeline.MAX_BYTES or path.stat().st_size != row['bytes']:
        raise ValueError('Archive size mismatch/limit exceeded')
    if hashlib.sha256(path.read_bytes()).hexdigest() != row['sha256']:
        raise ValueError('Archive hash mismatch; original not overwritten')
    with zipfile.ZipFile(path) as archive:
        members = archive.infolist()
        if len(members) > 1000 or sum(m.file_size for m in members) > pipeline.MAX_BYTES * 5:
            raise ValueError('Archive extraction limit exceeded')
        for member in members:
            name = Path(member.filename.replace('\\', '/'))
            if name.is_absolute() or '..' in name.parts:
                raise ValueError('Unsafe archive member')
        if archive.testzip() is not None:
            raise ValueError('Archive CRC failure')
    return path


def inventory(root=ROOT, previous=None, manifest='data/imports/browser-archives.json'):
    relative = Path(manifest)
    if relative.is_absolute() or '..' in relative.parts:
        raise ValueError('Project-relative browser manifest required')
    file = root / manifest
    file.resolve().relative_to(root.resolve())
    if not file.exists():
        return []
    previous = previous or {}
    names = {s['name']: s['id'] for s in read(root / 'data/curriculum.json')['subjects']}
    entries = {}
    for row in read(file)['archives']:
        verify_archive(row, root)
        index = root / 'data/originals/archives' / row['sha256'] / 'index.json'
        if not index.exists():
            raise ValueError('Archive not unpacked; run npm run intake:browser first')
        for member in read(index):
            source = (root / member['path']).resolve()
            source.relative_to((root / 'data/originals/archives' / row['sha256']).resolve())
            if hashlib.sha256(source.read_bytes()).hexdigest() != member['sha256']:
                raise ValueError('Extracted original hash mismatch; not overwritten')
            with zipfile.ZipFile(source_path(root, row['path'])) as archive:
                if hashlib.sha256(archive.read(member['archiveMember'])).hexdigest() != member['sha256']:
                    raise ValueError('Extracted original does not match the archive member')
            name = Path(member['displayName']).name
            matches = [(label, sid) for label, sid in names.items()
                       if re.search(r'(?<![가-힣])' + re.escape(label) + r'(?=[ _.-]|$)', name)]
            label, sid = max(matches, key=lambda v: len(v[0])) if matches else (None, None)
            old = previous.get(member['path'], {})
            state = {k: old[k] for k in STATE_FIELDS if k in old and old.get('sha256') == member['sha256']}
            entry = dict(examType=row['examType'], year=row['year'], sourceUrl=row['sourceUrl'],
                         termsNote=row['termsNote'], reusePermissionConfirmed=row.get('reusePermissionConfirmed', False),
                         collectionMethod='official-browser', browserManifest=manifest, sourceRole=row.get('role','question-original'), archiveSha256=row['sha256'], **member,
                         subjectId=sid, subjectName=label, status='original-preserved')
            entry.update(state)
            for field in ('examVariant','booklet'):
                if row.get(field):entry['source'+field[0].upper()+field[1:]]=row[field]
            if member['path'] in entries and entries[member['path']] != entry:
                raise ValueError('Conflicting archive provenance')
            entries[member['path']] = entry
    return list(entries.values())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--manifest', default='data/imports/browser-archives.json')
    args = parser.parse_args()
    manifest = Path(args.manifest)
    if manifest.is_absolute() or '..' in manifest.parts:
        parser.error('Project-relative manifest required')
    for row in read(ROOT / manifest)['archives']:
        verify_archive(row)
        index = ROOT / 'data/originals/archives' / row['sha256'] / 'index.json'
        if not index.exists():
            pipeline.unzip(row['path'], include_hwpx=True)
    file = ROOT / 'data/expansion/sources.json'
    state = read(file) if file.exists() else dict(schemaVersion=1, entries=[])
    previous = {r['path']: r for r in state['entries']}
    incoming = inventory(ROOT, previous, args.manifest)
    # Keep portal sources and their extraction/review state. Never publish drafts.
    previous.update({r['path']: r for r in incoming})
    state['entries'] = list(previous.values())
    pipeline.write_json(file, state)
    print(f'Official browser originals: {len(incoming)} documents; service registration unchanged')


if __name__ == '__main__':
    main()
