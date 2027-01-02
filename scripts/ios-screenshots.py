"""Capture native-resolution screenshots from fresh, disposable CI simulators."""
import json
import os
from pathlib import Path
import struct
import subprocess
import time
import traceback

BUNDLE = 'app.david.smartstudy'
APP = 'mobile/build/ios/iphonesimulator/Runner.app'
ROOT = Path('screenshots')


def sim(*args, timeout=120):
    return subprocess.check_output(['xcrun', 'simctl', *args], text=True, timeout=timeout).strip()


def capture(device, folder, accepted):
    folder.mkdir(parents=True, exist_ok=True)
    sim('boot', device)
    sim('bootstatus', device, '-b', timeout=300)
    sim('ui', device, 'appearance', 'light')
    sim('status_bar', device, 'override', '--time', '9:41', '--batteryState',
        'charged', '--batteryLevel', '100', '--wifiBars', '3')
    sim('install', device, APP)
    data = Path(sim('get_app_container', device, BUNDLE, 'data')) / 'tmp'
    print(sim('launch', device, BUNDLE, '-AppleLanguages', '(ko)', '-AppleLocale', 'ko_KR'))
    limit = time.monotonic() + 240
    while not (data / 'done').exists():
        if time.monotonic() > limit:
            sim('io', device, 'screenshot', str(folder / 'timeout.png'))
            raise TimeoutError('Simulator did not complete the screen sequence')
        for marker in data.glob('*.ready'):
            png = folder / (marker.stem + '.png')
            sim('io', device, 'screenshot', '--type=png', str(png))
            with png.open('rb') as image:
                image.seek(16)
                size = struct.unpack('>II', image.read(8))
            print(png, size, flush=True)
            if size not in accepted:
                raise ValueError(f'Unexpected dimensions: {size}')
            marker.unlink()
        time.sleep(0.25)


def run(label, models, accepted):
    devices = json.loads(sim('list', 'devices', 'available', '--json'))['devices']
    options = [(runtime, d) for runtime, group in devices.items()
               if '.iOS-' in runtime for d in group if d['name'] in models]
    runtime, model = min(options, key=lambda item: models.index(item[1]['name']))
    device = sim('create', 'SmartStudy-' + label, model['deviceTypeIdentifier'], runtime)
    print(label, model['name'], runtime, flush=True)
    folder = ROOT / label
    try:
        capture(device, folder, accepted)
    finally:
        try:
            tmp = Path(sim('get_app_container', device, BUNDLE, 'data')) / 'tmp'
            errors = tmp / 'issues.txt'
            if errors.exists():
                (folder / 'issues.txt').write_bytes(errors.read_bytes())
                print(errors.read_text()[:3000])
        finally:
            sim('shutdown', device)
            sim('delete', device)
    if (folder / 'issues.txt').exists() or len(list(folder.glob('*.png'))) != 12:
        raise RuntimeError(f'{label} failed layout or screenshot checks')


if __name__ == '__main__':
    if os.environ.get('GITHUB_ACTIONS') != 'true':
        raise SystemExit('Use the disposable macOS Actions runner')
    failed = False
    for config in [
        ('iPhone', ['iPhone 17 Pro Max', 'iPhone 16 Pro Max', 'iPhone 15 Pro Max'],
         {(1320, 2868), (1290, 2796)}),
        ('iPad', ['iPad Pro 13-inch (M5)', 'iPad Pro 13-inch (M4)', 'iPad Air 13-inch (M4)',
                  'iPad Air 13-inch (M3)', 'iPad Air 13-inch (M2)'],
         {(2064, 2752), (2048, 2732)}),
    ]:
        try:
            run(*config)
        except Exception:
            failed = True
            traceback.print_exc()
    raise SystemExit(int(failed))
