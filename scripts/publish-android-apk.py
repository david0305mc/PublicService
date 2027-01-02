#!/usr/bin/env python3
"""Promote an already successful Actions artifact to a public GitHub Release."""
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

REPOSITORY = 'david0305mc/PublicService'
CERTIFICATE = '158bbaf1887fc67011a027a2eca0d97f4d8e7ec6d7e5c975cb6120b9647c7e60'


def gh(*args, **options):
    return subprocess.run(['gh', *args], check=True, capture_output=True,
                          text=True, **options).stdout


def api(path):
    return json.loads(gh('api', f'repos/{REPOSITORY}/{path}'))


def create_draft(tag, commit, title, notes):
    # Use the POST response instead of immediately listing releases: the list
    # can still be stale just after GitHub has successfully created a draft.
    payload = dict(tag_name=tag, target_commitish=commit, name=title, body=notes, draft=True)
    release = json.loads(gh('api', '--method', 'POST', f'repos/{REPOSITORY}/releases',
                            '--input', '-', input=json.dumps(payload)))
    if (type(release.get('id')) is not int or release['id'] < 1
            or release.get('tag_name') != tag or release.get('draft') is not True
            or not isinstance(release.get('assets'), list)):
        raise ValueError('GitHub did not return the expected draft release.')
    return release


def releases():
    # A draft may not have a Git tag yet; the by-tag endpoint can return 404.
    # The authenticated list includes both drafts and published releases.
    for page in range(1, 101):
        rows = api(f'releases?per_page=100&page={page}')
        yield from rows
        if len(rows) < 100:
            return
    raise RuntimeError('Release list is too large to safely resolve the target.')


def find_release(tag):
    return next((row for row in releases() if row['tag_name'] == tag), None)


def validate_run(run):
    if (run.get('status') != 'completed' or run.get('conclusion') != 'success'
            or run.get('event') != 'workflow_dispatch'
            or run.get('head_branch') != 'main' or run.get('path') != '.github/workflows/mobile.yml'
            or run.get('repository', {}).get('full_name') != REPOSITORY
            or run.get('head_repository', {}).get('full_name') != REPOSITORY):
        raise ValueError('Choose a successful manual APK build from this repository main branch.')
    if type(run.get('run_number')) is not int or run['run_number'] < 1:
        raise ValueError('Invalid source APK build number.')


def newer_public_release(report, run):
    # Completion events and reruns can arrive out of order. Never downgrade the
    # permanent /releases/latest APK link, including when versions are equal.
    for release in releases():
        if release.get('draft') or release.get('prerelease'):
            continue
        tag = re.fullmatch(r'android-v[0-9]+\.[0-9]+\.[0-9]+-([0-9]+)-build([0-9]+)',
                           release.get('tag_name', ''))
        if tag and (int(tag[1]) > report['versionCode'] or int(tag[2]) > run['run_number']):
            return release['tag_name']
    return None


def validate_report(report, run, folder):
    validate_run(run)
    if (report.get('commit') != run['head_sha']
            or str(report.get('workflowRunId')) != str(run['id'])
            or report.get('certificateSha256') != CERTIFICATE):
        raise ValueError('Artifact provenance or certificate mismatch.')
    name = report.get('apk', '')
    if not re.fullmatch(r'smart-gichul-[0-9.]+-[0-9]+-[0-9a-f]{8}\.apk', name):
        raise ValueError('Unexpected artifact APK name.')
    if not re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+', report.get('version', '')):
        raise ValueError('Invalid APK version.')
    if type(report.get('versionCode')) is not int or report['versionCode'] < 1:
        raise ValueError('Invalid APK version code.')
    apk = folder / name
    if apk.is_symlink() or not apk.is_file():
        raise ValueError('Missing APK.')
    if apk.stat().st_size != report['bytes'] or hashlib.sha256(apk.read_bytes()).hexdigest() != report['sha256']:
        raise ValueError('APK size/hash does not match successful build verification.')
    if (folder / 'SHA256SUMS.txt').read_text().strip() != f"{report['sha256']}  {name}":
        raise ValueError('Artifact checksum file does not match APK.')
    return apk


def verify_android(apk, report):
    sdk = Path(os.environ.get('ANDROID_HOME') or os.environ['ANDROID_SDK_ROOT'])
    tools = sdk / 'build-tools/36.0.0'
    signature = subprocess.check_output([str(tools / 'apksigner'), 'verify', '--print-certs', str(apk)], text=True)
    if re.findall(r'certificate SHA-256 digest: ([a-fA-F0-9]+)', signature) != [CERTIFICATE]:
        raise ValueError('APK signature mismatch.')
    badging = subprocess.check_output([str(tools / 'aapt'), 'dump', 'badging', str(apk)], text=True)
    package = re.search(r"package: name='([^']+)' versionCode='([^']+)' versionName='([^']+)'", badging)
    if not package or package.groups() != ('app.david.smartstudy', str(report['versionCode']), report['version']):
        raise ValueError('APK package/version differs from verified report.')


def main():
    run_id = os.environ.get('BUILD_RUN_ID', '')
    if not re.fullmatch(r'[0-9]+', run_id):
        raise ValueError('Build run ID must contain digits only.')
    run = api(f'actions/runs/{run_id}')
    # Validate origin before downloading any artifact.
    validate_run(run)
    with tempfile.TemporaryDirectory(prefix='publish-apk-') as temporary:
        folder = Path(temporary)
        artifact = f"smart-gichul-android-{run['run_number']}"
        gh('run', 'download', run_id, '--repo', REPOSITORY, '--name', artifact, '--dir', str(folder))
        report = json.loads((folder / 'verification.json').read_text())
        apk = validate_report(report, run, folder)
        if set(p.name for p in folder.iterdir()) != {apk.name, 'verification.json', 'SHA256SUMS.txt'}:
            raise ValueError('Unexpected files in APK artifact.')
        verify_android(apk, report)
        newer = newer_public_release(report, run)
        if newer:
            message = f'Skipped older APK build; newer public release exists: {newer}'
            print(message)
            summary = os.environ.get('GITHUB_STEP_SUMMARY')
            if summary:
                with open(summary, 'a') as stream:
                    stream.write(f'## APK publication skipped\n\n{message}\n')
            return
        tag = f"android-v{report['version']}-{report['versionCode']}-build{run['run_number']}"
        base = f'https://github.com/{REPOSITORY}/releases/download/{tag}'
        release = dict(schemaVersion=1, name='스마트 기출', version=report['version'],
                       versionCode=report['versionCode'], filename='smart-gichul.apk',
                       bytes=report['bytes'], sha256=report['sha256'], certificateSha256=CERTIFICATE,
                       questions=report['questions'], images=report['images'],
                       contentVersion=report['contentVersion'], sourceCommit=run['head_sha'],
                       sourceRun=run['html_url'], tag=tag, downloadUrl=base+'/smart-gichul.apk')
        public = folder / 'public'
        public.mkdir()
        shutil.copyfile(apk, public / 'smart-gichul.apk')
        (public / 'release.json').write_text(json.dumps(release, ensure_ascii=False, indent=2)+'\n')
        (public / 'verification.json').write_text(json.dumps({**report, 'originalArtifactName': apk.name,
                                                            'apk': 'smart-gichul.apk'}, indent=2)+'\n')
        (public / 'SHA256SUMS.txt').write_text(f"{report['sha256']}  smart-gichul.apk\n")
        current = find_release(tag)
        if current is None:
            notes = (f"검증된 Actions APK를 다시 빌드하지 않고 공개합니다.\n\n"
                     f"- 앱: {report['version']} ({report['versionCode']})\n"
                     f"- 콘텐츠: {report['questions']}문항 / 이미지 {report['images']}개\n"
                     f"- 원본 빌드: {run['html_url']}\n- 소스: `{run['head_sha']}`\n"
                     f"- APK SHA-256: `{report['sha256']}`\n\n"
                     'Android용 직접 설치 APK입니다. 업데이트 전 학습 기록을 백업해 주세요.\n')
            current = create_draft(tag, run['head_sha'],
                f"스마트 기출 {report['version']} · APK build {run['run_number']}", notes)
        release_id = current.get('id')
        if type(release_id) is not int or release_id < 1:
            raise ValueError('Invalid GitHub release ID.')
        wanted = {p.name: p for p in public.iterdir()}
        assets = {a['name']: a for a in current['assets']}
        for name, path in wanted.items():
            digest = 'sha256:'+hashlib.sha256(path.read_bytes()).hexdigest()
            if name in assets:
                if assets[name].get('digest') != digest:
                    raise ValueError('Existing release file differs; refusing overwrite.')
            elif not current['draft']:
                raise ValueError('Published release is incomplete; refusing mutation.')
            else:
                content_type = ('application/vnd.android.package-archive' if name.endswith('.apk')
                                else 'application/json' if name.endswith('.json') else 'text/plain')
                gh('api', '--method', 'POST',
                   f'https://uploads.github.com/repos/{REPOSITORY}/releases/{release_id}/assets?name={name}',
                   '--header', f'Content-Type: {content_type}', '--input', str(path))
        # Address the release by its returned ID for uploads and publication as
        # well; no CLI tag lookup or stale release-list response is needed.
        gh('api', '--method', 'PATCH', f'repos/{REPOSITORY}/releases/{release_id}',
           '--input', '-', input=json.dumps(dict(draft=False, make_latest='true')))
        summary = os.environ.get('GITHUB_STEP_SUMMARY')
        if summary:
            with open(summary, 'a') as stream:
                stream.write(f"## Published APK\n\n[Download APK]({base}/smart-gichul.apk)\n\n"
                             f"[Release](https://github.com/{REPOSITORY}/releases/tag/{tag})\n")
        print('Published verified APK:', base+'/smart-gichul.apk')


if __name__ == '__main__':
    main()
