"""Prepare and verify an internal-only TestFlight export on a disposable runner."""
import base64
import datetime
import hashlib
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import sys
import uuid

BUNDLE = 'app.david.smartstudy'
PROJECT = Path('mobile/ios/Runner.xcodeproj/project.pbxproj')


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def validate(profile, team, identities):
    ent = profile['Entitlements']
    require(re.fullmatch('[A-Z0-9]{10}', team) and profile['TeamIdentifier'] == [team],
            'Incorrect Apple team')
    require(ent['application-identifier'] == f'{team}.{BUNDLE}', 'Wrong App ID')
    require(ent.get('com.apple.developer.applesignin') == ['Default'], 'Missing Apple login')
    require(ent.get('beta-reports-active') and not ent.get('get-task-allow')
            and not profile.get('ProvisionsAllDevices') and 'ProvisionedDevices' not in profile,
            'Expected an App Store profile')
    require(profile['ExpirationDate'] > datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None),
            'Expired provisioning profile')
    # macOS security find-identity reports the SHA-1 certificate identifier.
    cert, = profile['DeveloperCertificates']
    fingerprint = hashlib.sha1(cert).hexdigest().upper()
    require(any(fingerprint in line and 'Apple Distribution:' in line for line in identities.splitlines()),
            'P12 identity does not match the provisioning profile')
    # Preserve Apple's UUID spelling for the installed filename.
    require(str(uuid.UUID(profile['UUID'])) == profile['UUID'].lower(), 'Invalid profile UUID')
    return profile['UUID'], fingerprint


def configure(project, team, profile_name):
    require(re.fullmatch(r'[A-Za-z0-9 ._-]+', profile_name), 'Unsupported profile name')
    marker = 'CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;'
    require(project.count(marker) == 3, 'Unexpected Runner signing settings')
    return project.replace(marker, marker + f'''
                CODE_SIGN_STYLE = Manual;
                CODE_SIGN_IDENTITY = "Apple Distribution";
                "CODE_SIGN_IDENTITY[sdk=iphoneos*]" = "Apple Distribution";
                DEVELOPMENT_TEAM = {team};
                PROVISIONING_PROFILE_SPECIFIER = "{profile_name}";''')


def prepare(root, team):
    raw = base64.b64decode(''.join(os.environ.pop('IOS_PROVISIONING_PROFILE_BASE64').split()), validate=True)
    source = root / 'profile.mobileprovision'
    source.write_bytes(raw)
    profile = plistlib.loads(subprocess.check_output(['security', 'cms', '-D', '-i', source]))
    identities = subprocess.check_output(['security', 'find-identity', '-v', '-p', 'codesigning',
                                          os.environ['SIGNING_KEYCHAIN']], text=True)
    uid, fingerprint = validate(profile, team, identities)
    # Test the same signer as Xcode without opening a GUI or modifying a system binary.
    probe = root / 'signing-probe'
    shutil.copy('/usr/bin/true', probe)
    probe.chmod(0o700)
    try:
        subprocess.run(['codesign', '--force', '--sign', fingerprint, '--timestamp=none',
                        '--keychain', os.environ['SIGNING_KEYCHAIN'], probe], check=True, timeout=45)
    except subprocess.TimeoutExpired:
        raise SystemExit('Non-interactive code signing timed out')
    finally:
        probe.unlink(missing_ok=True)
    print('Non-interactive distribution signing verified')
    folder = Path.home() / 'Library/Developer/Xcode/UserData/Provisioning Profiles'
    folder.mkdir(parents=True, exist_ok=True)
    installed = folder / f'{uid}.mobileprovision'
    require(not installed.exists(), 'Refusing to replace an installed profile')
    (root / 'installed').write_text(str(installed))
    shutil.copyfile(source, installed)
    options = dict(method='app-store-connect', destination='export', signingStyle='manual',
                   teamID=team, provisioningProfiles={BUNDLE: profile['Name']}, signingCertificate=fingerprint,
                   manageAppVersionAndBuildNumber=False, testFlightInternalTestingOnly=True)
    (root / 'export.plist').write_bytes(plistlib.dumps(options))
    PROJECT.write_text(configure(PROJECT.read_text(), team, profile['Name']))


def validate_metadata(info, version, build):
    require(re.fullmatch(r'[0-9]+[.][0-9]+[.][0-9]+', version), 'Use a three-part iOS version')
    expected = dict(CFBundleIdentifier=BUNDLE, DTPlatformName='iphoneos',
                    CFBundleShortVersionString=version, CFBundleVersion=build)
    for field, value in expected.items():
        require(info.get(field) == value, f'Unexpected IPA {field}: {info.get(field)!r}, expected {value!r}')


def verify(root, team):
    app, = (root / 'unpacked/Payload').glob('*.app')
    info = plistlib.loads((app / 'Info.plist').read_bytes())
    validate_metadata(info, os.environ['IOS_VERSION'], os.environ['BUILD_NUMBER'])
    require((app / 'Frameworks/App.framework/flutter_assets/assets/bank/index.json').stat().st_size,
            'Offline question bank missing')
    subprocess.run(['lipo', app / 'Runner', '-verify_arch', 'arm64'], check=True)
    subprocess.run(['codesign', '--verify', '--deep', '--strict', app], check=True)
    ent = plistlib.loads(subprocess.check_output(['codesign', '-d', '--entitlements', '-', '--xml', app]))
    require(ent['application-identifier'] == f'{team}.{BUNDLE}' and not ent.get('get-task-allow')
            and ent.get('com.apple.developer.applesignin') == ['Default'], 'Wrong signed entitlements')
    require((app / 'embedded.mobileprovision').read_bytes() == (root / 'profile.mobileprovision').read_bytes(),
            'Exported with another provisioning profile')
    subprocess.run(['codesign', '-d', f"--extract-certificates={root / 'cert'}", app], check=True)
    options = plistlib.loads((root / 'export.plist').read_bytes())
    require(hashlib.sha1((root / 'cert0').read_bytes()).hexdigest().upper() == options['signingCertificate'],
            'Unexpected signing certificate')


if __name__ == '__main__':
    require(os.environ.get('GITHUB_ACTIONS') == 'true', 'CI only')
    {'prepare': prepare, 'verify': verify}[sys.argv[1]](Path(os.environ['TF_DIR']), os.environ['IOS_TEAM_ID'])
