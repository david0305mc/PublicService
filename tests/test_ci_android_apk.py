import base64
import hashlib
import importlib.util
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location('ci_apk', ROOT / 'scripts/ci-android-apk.py')
ci = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ci)


class AndroidApkSigningTests(unittest.TestCase):
    def test_missing_or_malformed_secret_does_not_echo_values(self):
        for environment in [{}, {'SMART_GICHUL_UPLOAD_KEYSTORE_BASE64': 'private-invalid-value',
                                 'SMART_GICHUL_UPLOAD_PASSWORD': 'test-password'}]:
            with self.assertRaises(RuntimeError) as raised:
                ci.signing_bytes(environment)
            self.assertNotIn('private-invalid-value', str(raised.exception))
            self.assertNotIn('test-password', str(raised.exception))

    def test_different_certificate_or_wrong_password_is_rejected(self):
        environment = {'SMART_GICHUL_UPLOAD_STORE': '/tmp/test.p12',
                       'SMART_GICHUL_UPLOAD_PASSWORD': 'test-password'}
        for result in [subprocess.CompletedProcess([], 1, b'', b'password error'),
                       subprocess.CompletedProcess([], 0, b'different certificate')]:
            with patch.object(ci.subprocess, 'run', return_value=result):
                with self.assertRaises(RuntimeError):
                    ci.verify_identity(environment)

    def test_certificate_checked_without_password_argument(self):
        environment = {'SMART_GICHUL_UPLOAD_STORE': '/tmp/test.p12',
                       'SMART_GICHUL_UPLOAD_PASSWORD': 'test-password'}
        certificate = b'test-certificate'
        with patch.object(ci, 'CERTIFICATE', hashlib.sha256(certificate).hexdigest()), \
             patch.object(ci.subprocess, 'run', return_value=subprocess.CompletedProcess([], 0, certificate)) as run:
            ci.verify_identity(environment)
        arguments = run.call_args.args[0]
        self.assertNotIn('test-password', arguments)
        self.assertIn('-storepass:env', arguments)

    def test_temporary_key_removed_on_success_failure_and_cancel(self):
        for failure in [None, subprocess.CalledProcessError(1, ['node']), KeyboardInterrupt()]:
            with self.subTest(failure=type(failure).__name__), tempfile.TemporaryDirectory() as folder:
                environment = {'RUNNER_TEMP': folder,
                               'SMART_GICHUL_UPLOAD_KEYSTORE_BASE64': base64.b64encode(b'test-key').decode(),
                               'SMART_GICHUL_UPLOAD_PASSWORD': 'test-password'}
                def build(_args, **kwargs):
                    child = kwargs['env']
                    key = Path(child['SMART_GICHUL_UPLOAD_STORE'])
                    self.assertEqual(key.read_bytes(), b'test-key')
                    self.assertEqual(key.stat().st_mode & 0o777, 0o600)
                    self.assertEqual(key.parent.stat().st_mode & 0o777, 0o700)
                    self.assertNotIn('SMART_GICHUL_UPLOAD_KEYSTORE_BASE64', child)
                    if failure is not None:
                        raise failure
                # Keep unittest's test selectors out of the simulated APK invocation.
                with patch.object(ci.sys, 'argv', [ci.__file__]), \
                     patch.dict(os.environ, environment, clear=True), \
                     patch.object(ci, 'verify_identity'), \
                     patch.object(ci.subprocess, 'run', side_effect=build), \
                     patch.object(ci, 'publish_report') as report:
                    if failure is None:
                        ci.main()
                        report.assert_called_once()
                    else:
                        with self.assertRaises(type(failure)):
                            ci.main()
                        report.assert_not_called()
                self.assertEqual(list(Path(folder).iterdir()), [])


if __name__ == '__main__':
    unittest.main()
