import hashlib
import importlib.util
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location('publish_apk', ROOT / 'scripts/publish-android-apk.py')
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class PublishApkTests(unittest.TestCase):
    def test_draft_without_git_tag_is_resolved_from_authenticated_list(self):
        draft = dict(tag_name='android-v0.3.1-4-build33', draft=True, assets=[])
        with patch.object(module, 'api', return_value=[draft]):
            self.assertEqual(module.find_release(draft['tag_name']), draft)
            self.assertIsNone(module.find_release('missing'))

    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.folder = Path(self.temporary.name)
        self.apk = 'smart-gichul-0.3.1-4-abcdef12.apk'
        data = b'APK fixture'
        (self.folder / self.apk).write_bytes(data)
        self.report = dict(apk=self.apk, version='0.3.1', versionCode=4, bytes=len(data),
                           sha256=hashlib.sha256(data).hexdigest(), commit='abcdef12',
                           workflowRunId='123', certificateSha256=module.CERTIFICATE,
                           questions=80, images=5, contentVersion='mobile-test')
        (self.folder / 'SHA256SUMS.txt').write_text(f"{self.report['sha256']}  {self.apk}\n")
        self.run = dict(id=123, status='completed', run_number=33, conclusion='success',
                        event='workflow_dispatch', head_branch='main', html_url='https://github.com/run/123',
                        path='.github/workflows/mobile.yml', head_sha='abcdef12',
                        repository=dict(full_name=module.REPOSITORY),
                        head_repository=dict(full_name=module.REPOSITORY))

    def test_same_verified_apk_is_selected(self):
        self.assertEqual(module.validate_report(self.report, self.run, self.folder), self.folder / self.apk)

    def test_failed_foreign_or_non_manual_build_is_rejected(self):
        for mutation in [dict(conclusion='failure'), dict(conclusion='cancelled'), dict(status='in_progress'),
                         dict(event='push'), dict(head_branch='other'), dict(run_number=0),
                         dict(path='.github/workflows/other.yml'),
                         dict(repository=dict(full_name='other/repo')),
                         dict(head_repository=dict(full_name='other/fork'))]:
            with self.subTest(mutation=mutation), self.assertRaises(ValueError):
                module.validate_report(self.report, {**self.run, **mutation}, self.folder)

    def test_wrong_run_commit_certificate_and_paths_are_rejected(self):
        for mutation in [dict(commit='other'), dict(workflowRunId='999'), dict(certificateSha256='other'),
                         dict(apk='../outside.apk'), dict(version='bad'), dict(versionCode=0)]:
            with self.subTest(mutation=mutation), self.assertRaises(ValueError):
                module.validate_report({**self.report, **mutation}, self.run, self.folder)

    def test_modified_apk_checksum_file_or_symlink_is_rejected(self):
        (self.folder / self.apk).write_bytes(b'modified')
        with self.assertRaises(ValueError):
            module.validate_report(self.report, self.run, self.folder)

        (self.folder / self.apk).unlink()
        target = self.folder / 'target'
        target.write_bytes(b'APK fixture')
        (self.folder / self.apk).symlink_to(target)
        with self.assertRaises(ValueError):
            module.validate_report(self.report, self.run, self.folder)
        (self.folder / self.apk).unlink()
        (self.folder / self.apk).write_bytes(b'APK fixture')
        (self.folder / 'SHA256SUMS.txt').write_text('wrong checksum')
        with self.assertRaises(ValueError):
            module.validate_report(self.report, self.run, self.folder)

    def test_failed_or_foreign_build_is_rejected_before_artifact_download(self):
        for mutation in [dict(conclusion='failure'), dict(head_branch='other'),
                         dict(head_repository=dict(full_name='other/fork'))]:
            with self.subTest(mutation=mutation), patch.dict(os.environ, {'BUILD_RUN_ID': '123'}), \
                 patch.object(module, 'api', return_value={**self.run, **mutation}), \
                 patch.object(module, 'gh') as gh:
                with self.assertRaises(ValueError):
                    module.main()
                gh.assert_not_called()

    def test_older_rerun_or_lower_version_cannot_replace_latest(self):
        for tag in ['android-v0.3.1-4-build34', 'android-v0.4.0-5-build32']:
            with self.subTest(tag=tag), patch.object(module, 'api', return_value=[dict(tag_name=tag)]):
                self.assertEqual(module.newer_public_release(self.report, self.run), tag)
        for rows in [[], [dict(tag_name='android-v0.3.1-4-build32')],
                     [dict(tag_name='android-v0.3.1-4-build33')],
                     [dict(tag_name='android-v9.0.0-99-build99', draft=True)],
                     [dict(tag_name='android-v9.0.0-99-build99', prerelease=True)],
                     [dict(tag_name='unrelated-release')]]:
            with self.subTest(rows=rows), patch.object(module, 'api', return_value=rows):
                self.assertIsNone(module.newer_public_release(self.report, self.run))

    def exercise_publication(self, *, current=None, newer=None, modified=False, android_error=False):
        calls = []
        self.publication_calls = calls
        download = []
        def gh(*args):
            calls.append(args)
            if args[:2] == ('run', 'download'):
                folder = Path(args[-1])
                download.append(folder)
                (folder / self.apk).write_bytes(b'changed' if modified else b'APK fixture')
                (folder / 'verification.json').write_text(json.dumps(self.report))
                (folder / 'SHA256SUMS.txt').write_text(f"{self.report['sha256']}  {self.apk}\n")
            return ''
        def find_release(_tag):
            if current == 'published-identical':
                return dict(draft=False, assets=[dict(name=p.name,
                    digest='sha256:' + hashlib.sha256(p.read_bytes()).hexdigest())
                    for p in (download[0] / 'public').iterdir()])
            return current if sum(c[:2] == ('release', 'create') for c in calls) == 0 else dict(draft=True, assets=[])
        summary = self.folder / 'summary.md'
        with patch.dict(os.environ, {'BUILD_RUN_ID': '123', 'GITHUB_STEP_SUMMARY': str(summary)}), \
             patch.object(module, 'api', return_value=self.run), \
             patch.object(module, 'gh', side_effect=gh), \
             patch.object(module, 'verify_android', side_effect=ValueError('signature/package mismatch') if android_error else None) as verify, \
             patch.object(module, 'newer_public_release', return_value=newer), \
             patch.object(module, 'find_release', side_effect=find_release):
            module.main()
            verify.assert_called_once()
        return calls, summary.read_text()

    def test_success_publishes_existing_artifact_and_permanent_filename(self):
        calls, summary = self.exercise_publication()
        uploads = [c for c in calls if c[:2] == ('release', 'upload')]
        self.assertEqual({Path(c[3]).name for c in uploads},
                         {'smart-gichul.apk', 'release.json', 'verification.json', 'SHA256SUMS.txt'})
        edits = [c for c in calls if c[:2] == ('release', 'edit')]
        self.assertEqual(len(edits), 1)
        self.assertIn('--draft=false', edits[0])
        self.assertIn('--latest', edits[0])
        self.assertIn('smart-gichul.apk', summary)

    def test_old_build_keeps_existing_public_release(self):
        calls, summary = self.exercise_publication(newer='android-v0.3.1-4-build34')
        self.assertFalse(any(c[0] == 'release' for c in calls))
        self.assertIn('skipped', summary)

    def test_repeat_of_identical_published_build_does_not_create_or_upload_again(self):
        calls, _ = self.exercise_publication(current='published-identical')
        self.assertFalse(any(c[:2] in [('release', 'create'), ('release', 'upload')] for c in calls))
        self.assertEqual(sum(c[:2] == ('release', 'edit') for c in calls), 1)

    def test_interrupted_draft_keeps_identical_existing_apk_and_uploads_missing_metadata(self):
        calls, _ = self.exercise_publication(current=dict(draft=True,
            assets=[dict(name='smart-gichul.apk', digest='sha256:' + self.report['sha256'])]))
        uploads = [Path(c[3]).name for c in calls if c[:2] == ('release', 'upload')]
        self.assertEqual(set(uploads), {'release.json', 'verification.json', 'SHA256SUMS.txt'})

    def test_bad_apk_or_android_signature_never_reaches_publication(self):
        for flags in [dict(modified=True), dict(android_error=True)]:
            with self.subTest(flags=flags), self.assertRaises(ValueError):
                self.exercise_publication(**flags)
            self.assertFalse(any(c[0] == 'release' for c in self.publication_calls))

    def test_incomplete_or_changed_existing_release_is_not_promoted(self):
        for current in [dict(draft=False, assets=[]),
                        dict(draft=True, assets=[dict(name='smart-gichul.apk', digest='sha256:wrong')])]:
            with self.subTest(current=current), self.assertRaises(ValueError):
                self.exercise_publication(current=current)
