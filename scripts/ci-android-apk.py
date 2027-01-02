#!/usr/bin/env python3
"""Build a signed CI APK or Play bundle; keep signing material out of logs and artifacts."""
import base64
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import tempfile
import sys
import zipfile

ROOT = Path(__file__).resolve().parent.parent
CERTIFICATE = '158bbaf1887fc67011a027a2eca0d97f4d8e7ec6d7e5c975cb6120b9647c7e60'


def signing_bytes(environment):
    encoded = environment.get('SMART_GICHUL_UPLOAD_KEYSTORE_BASE64', '')
    if not encoded or not environment.get('SMART_GICHUL_UPLOAD_PASSWORD'):
        raise RuntimeError('Missing Android signing secrets; see mobile/GITHUB_ACTIONS.md.')
    try:
        value = base64.b64decode(encoded, validate=True)
    except ValueError:
        raise RuntimeError('Invalid signing secret encoding.') from None
    if not value:
        raise RuntimeError('Empty Android keystore.')
    return value


def verify_identity(environment):
    # The password is an environment variable, never an argument or file.
    result = subprocess.run([
        'keytool', '-exportcert', '-keystore', environment['SMART_GICHUL_UPLOAD_STORE'],
        '-alias', 'upload', '-storepass:env', 'SMART_GICHUL_UPLOAD_PASSWORD',
    ], env=environment, capture_output=True)
    if result.returncode or hashlib.sha256(result.stdout).hexdigest() != CERTIFICATE:
        raise RuntimeError('The signing key/password does not match the existing app certificate.')


def publish_report():
    apk = ROOT / 'mobile/build/app/outputs/flutter-apk/app-release.apk'
    report = json.loads(subprocess.check_output(
        ['python3', 'scripts/verify-mobile-apk.py'], cwd=ROOT, text=True))
    sdk = Path(os.environ.get('ANDROID_HOME') or os.environ.get('ANDROID_SDK_ROOT', ''))
    signers = sorted((sdk / 'build-tools').glob('*/apksigner'),
                     key=lambda p: tuple(int(n) for n in p.parent.name.split('.') if n.isdigit()))
    if not signers:
        raise RuntimeError('Android apksigner is missing.')
    result = subprocess.run([str(signers[-1]), 'verify', '--print-certs', str(apk)],
                            capture_output=True, text=True, check=True)
    fingerprints = re.findall(r'certificate SHA-256 digest: ([a-fA-F0-9]+)', result.stdout)
    if fingerprints != [CERTIFICATE]:
        raise RuntimeError('APK signer does not match the existing app certificate.')
    version = re.search(r'^version: ([0-9.]+)\+([0-9]+)$',
                        (ROOT / 'mobile/pubspec.yaml').read_text(), re.M)
    if not version:
        raise RuntimeError('App version is not valid.')
    commit = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip()
    output = ROOT / 'mobile/build/ci-apk'
    # This dedicated folder contains only the three files uploaded as artifacts.
    shutil.rmtree(output, ignore_errors=True)
    output.mkdir(parents=True)
    filename = f'smart-gichul-{version[1]}-{version[2]}-{commit[:8]}.apk'
    shutil.copyfile(apk, output / filename)
    report.update(apk=filename, version=version[1], versionCode=int(version[2]),
                  commit=commit, certificateSha256=CERTIFICATE,
                  workflowRunId=os.environ.get('GITHUB_RUN_ID'))
    (output / 'verification.json').write_text(json.dumps(report, indent=2) + '\n')
    (output / 'SHA256SUMS.txt').write_text(f"{report['sha256']}  {filename}\n")
    summary = os.environ.get('GITHUB_STEP_SUMMARY')
    if summary:
        with open(summary, 'a') as stream:
            stream.write(f"## Signed Android APK\n\n- Version: {version[1]} ({version[2]})\n"
                         f"- Commit: `{commit}`\n- Questions: {report['questions']}\n"
                         f"- Images: {report['images']}\n- APK SHA-256: `{report['sha256']}`\n"
                         '\nDownload the artifact below and extract its ZIP to install the APK.\n')
    return report


def verify_bundle():
    bundle = ROOT / 'mobile/build/app/outputs/bundle/release/app-release.aab'
    subprocess.run(['jarsigner', '-verify', str(bundle)], check=True)
    cert = subprocess.check_output(['keytool', '-printcert', '-jarfile', str(bundle), '-rfc'])
    pem = cert.split(b'-----BEGIN CERTIFICATE-----')[1].split(b'-----END CERTIFICATE-----')[0]
    if hashlib.sha256(base64.b64decode(pem)).hexdigest() != CERTIFICATE:
        raise RuntimeError('Unexpected bundle signer.')
    with zipfile.ZipFile(bundle) as archive:
        manifest = archive.read('base/manifest/AndroidManifest.xml')
        if b'app.david.smartstudy' not in manifest:
            raise RuntimeError('Unexpected package.')
        for name in archive.namelist():
            if name.endswith(('/AndroidManifest.xml', '.dex')):
                data = archive.read(name)
                if any(marker in data for marker in (b'com.android.vending.BILLING',
                                                     b'com/android/billingclient', b'inapppurchase/')):
                    raise RuntimeError(f'Billing found in {name}')
    print('Verified billing-free AAB', hashlib.sha256(bundle.read_bytes()).hexdigest())


def main():
    appbundle = sys.argv[1:] == ['--appbundle']
    if sys.argv[1:] and not appbundle:
        raise ValueError('Unexpected build arguments')
    environment = dict(os.environ)
    value = signing_bytes(environment)
    environment.pop('SMART_GICHUL_UPLOAD_KEYSTORE_BASE64', None)
    with tempfile.TemporaryDirectory(prefix='smart-gichul-signing-',
                                     dir=os.environ.get('RUNNER_TEMP')) as folder:
        os.chmod(folder, 0o700)
        keystore = Path(folder) / 'upload.p12'
        descriptor = os.open(keystore, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(descriptor, 'wb') as stream:
            stream.write(value)
        environment.update(SMART_GICHUL_UPLOAD_STORE=str(keystore), SMART_GICHUL_UPLOAD_ALIAS='upload')
        verify_identity(environment)
        if appbundle:
            subprocess.run(['flutter', 'build', 'appbundle', '--release', '--no-pub'],
                           cwd=ROOT / 'mobile', env=environment, check=True)
        else:
            subprocess.run(['node', 'scripts/mobile-apk.mjs'], cwd=ROOT, env=environment, check=True)
    # The keystore is already removed before preparing downloadable files.
    if appbundle:
        verify_bundle()
    else:
        publish_report()


def interrupted(_signum, _frame):
    raise KeyboardInterrupt


if __name__ == '__main__':
    signal.signal(signal.SIGTERM, interrupted)
    try:
        main()
    except (RuntimeError, subprocess.CalledProcessError, KeyboardInterrupt):
        # Never include subprocess payloads or environment values in failures.
        print('Android APK build/signature verification failed. Check signing configuration and preceding build steps.')
        raise SystemExit(1)
