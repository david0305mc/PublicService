import datetime
from pathlib import Path
import subprocess
import unittest
from scripts import ios_testflight as tf


class TestFlightTests(unittest.TestCase):
    team = 'ABCDEFGHIJ'
    identities = 'A9993E364706816ABA3E25717850C26C9CD0D89D "Apple Distribution: Example"'

    def setUp(self):
        self.profile = dict(TeamIdentifier=[self.team], DeveloperCertificates=[b'abc'],
                            ExpirationDate=datetime.datetime(2099, 1, 1),
                            UUID='417DD007-A1D5-49B8-B87D-D2F40E4753CB',
                            Entitlements={'application-identifier': self.team + '.' + tf.BUNDLE,
                                          'com.apple.developer.applesignin': ['Default'],
                                          'beta-reports-active': True})

    def test_profile(self):
        self.assertEqual(tf.validate(self.profile, self.team, self.identities)[0], self.profile['UUID'])
        for change in [dict(TeamIdentifier=['OTHER']), dict(ProvisionedDevices=[]),
                       dict(ExpirationDate=datetime.datetime(2000, 1, 1)),
                       dict(DeveloperCertificates=[b'other']), dict(ProvisionsAllDevices=True)]:
            with self.subTest(change=change), self.assertRaises(SystemExit):
                tf.validate({**self.profile, **change}, self.team, self.identities)
        for key, value in [('get-task-allow', True), ('beta-reports-active', False),
                           ('com.apple.developer.applesignin', []), ('application-identifier', 'other')]:
            ent = {**self.profile['Entitlements'], key: value}
            with self.subTest(key=key), self.assertRaises(SystemExit):
                tf.validate(dict(self.profile, Entitlements=ent), self.team, self.identities)

    def test_flutter_export_metadata(self):
        info = dict(CFBundleIdentifier=tf.BUNDLE, DTPlatformName='iphoneos',
                    CFBundleShortVersionString='1.0.0', CFBundleVersion='103.1')
        tf.validate_metadata(info, '1.0.0', '103.1')
        for field in info:
            with self.subTest(field=field), self.assertRaises(SystemExit):
                tf.validate_metadata({**info, field: 'other'}, '1.0.0', '103.1')
        with self.assertRaises(SystemExit):
            tf.validate_metadata(info, '1.0', '103.1')

    def test_runner_only(self):
        project = tf.PROJECT.read_text()
        result = tf.configure(project, self.team, 'SmartStudy AppStore')
        self.assertEqual(result.count('CODE_SIGN_STYLE = Manual;'), 3)
        self.assertEqual(result.count('PROVISIONING_PROFILE_SPECIFIER = "SmartStudy AppStore";'), 3)
        self.assertNotIn(self.profile['UUID'], result)
        with self.assertRaises(SystemExit):
            tf.configure(project, self.team, 'bad";')
        self.assertEqual(project.count('CODE_SIGN_STYLE = Automatic;'),
                         result.count('CODE_SIGN_STYLE = Automatic;'))
        with self.assertRaises(SystemExit):
            tf.configure('', self.team, self.profile['UUID'])

    def test_manual_upload_guards(self):
        workflow = Path('.github/workflows/ios-testflight.yml').read_text()
        self.assertEqual(workflow.split('on:\n', 1)[1].split('permissions:')[0].strip(), 'workflow_dispatch:')
        self.assertIn("github.ref == 'refs/heads/main'", workflow)
        self.assertEqual({part.split()[0] for part in workflow.split('secrets.')[1:]}, {
            'IOS_TEAM_ID', 'IOS_CERTIFICATE_PASSWORD', 'IOS_CERTIFICATE_BASE64',
            'IOS_PROVISIONING_PROFILE_BASE64', 'APP_STORE_CONNECT_PRIVATE_KEY_BASE64',
            'APP_STORE_CONNECT_KEY_ID', 'APP_STORE_CONNECT_ISSUER_ID'})
        self.assertNotIn('upload-artifact', workflow)
        order = ['mobile:validate', 'ios_testflight.py prepare', 'flutter build ipa',
                 'ios_testflight.py verify', 'secrets.APP_STORE_CONNECT_PRIVATE_KEY_BASE64',
                 'altool --validate-app', 'altool --upload-app']
        offsets = [workflow.index(step) for step in order]
        self.assertEqual(offsets, sorted(offsets))
        for block in workflow.split('        run: |\n')[1:]:
            lines = []
            for line in block.splitlines():
                if line and not line.startswith('          '):
                    break
                lines.append(line[10:])
            subprocess.run(['bash', '-n'], input='\n'.join(lines), text=True, check=True)
