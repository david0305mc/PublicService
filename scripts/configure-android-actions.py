#!/usr/bin/env python3
"""Owner-run setup: copy existing Keychain values to GitHub Secrets via clipboard.

No signing material is printed, written to a persistent file, or passed as an
argument. Only run on the Mac that already owns the upload signing identity.
"""
import importlib.util
from pathlib import Path
import subprocess
import sys
import webbrowser

URL = 'https://github.com/david0305mc/PublicService/settings/secrets/actions/new'


def main():
    if sys.platform != 'darwin':
        raise RuntimeError('Run this setup on the Mac holding the existing signing key.')
    spec = importlib.util.spec_from_file_location('android_release', Path(__file__).with_name('android-release.py'))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    payload = module.existing_key(module.keychain_api())
    if payload is None:
        raise RuntimeError('Existing signing key missing; no new key was created.')
    print('This copies the existing signing key and password to the clipboard in turn.')
    print('Paste only into the Secret field on the GitHub repository settings page.')
    print('Clipboard contents will be cleared when this command finishes. Do not use clipboard history/sync.')
    if input('Type SETUP to continue: ').strip() != 'SETUP':
        return
    try:
        for name, value in [('SMART_GICHUL_UPLOAD_KEYSTORE_BASE64', payload['pkcs12']),
                            ('SMART_GICHUL_UPLOAD_PASSWORD', payload['password'])]:
            subprocess.run(['pbcopy'], input=value.encode(), check=True)
            webbrowser.open(URL)
            print('\nName: ' + name)
            print('Secret: paste from clipboard, then click Add secret.')
            if input('After saving, type SAVED: ').strip() != 'SAVED':
                raise RuntimeError('Setup stopped; finish both GitHub secrets before building.')
    finally:
        subprocess.run(['pbcopy'], input=b'', check=True)
    print('Both values were provided for registration. Run Android APK (manual) in GitHub Actions to verify them.')


if __name__ == '__main__':
    try:
        main()
    except (RuntimeError, subprocess.CalledProcessError, KeyboardInterrupt, EOFError):
        print('Setup stopped. Signing values were not printed or saved to a file.')
        raise SystemExit(1)
