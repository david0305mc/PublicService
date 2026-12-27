import hashlib
import importlib.util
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
                           workflowRunId='123', certificateSha256=module.CERTIFICATE)
        (self.folder / 'SHA256SUMS.txt').write_text(f"{self.report['sha256']}  {self.apk}\n")
        self.run = dict(id=123, conclusion='success', event='workflow_dispatch', head_branch='main',
                        path='.github/workflows/mobile.yml', head_sha='abcdef12',
                        repository=dict(full_name=module.REPOSITORY),
                        head_repository=dict(full_name=module.REPOSITORY))

    def test_same_verified_apk_is_selected(self):
        self.assertEqual(module.validate_report(self.report, self.run, self.folder), self.folder / self.apk)

    def test_failed_foreign_or_non_manual_build_is_rejected(self):
        for mutation in [dict(conclusion='failure'), dict(event='push'), dict(head_branch='other'),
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
