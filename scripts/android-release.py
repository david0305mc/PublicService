#!/usr/bin/env python3
"""Build Android releases with the upload key kept in the macOS login Keychain.

Only an ephemeral, owner-readable keystore is materialized for Gradle. Passwords
are passed through the child process environment, never command arguments or
key.properties. This script never replaces an existing Keychain item.
"""

import argparse
import base64
import ctypes
import json
import os
from pathlib import Path
import secrets
import shutil
import subprocess
import sys
import tempfile


ROOT = Path(__file__).resolve().parent.parent
SERVICE = b"Smart Gichul Android upload signing"
ACCOUNT = b"kr.smartgichul.app"


def keychain_api():
    if sys.platform != "darwin":
        raise RuntimeError("This helper requires macOS Keychain; on CI use the documented signing environment variables.")
    api = ctypes.CDLL("/System/Library/Frameworks/Security.framework/Security")
    api.SecKeychainFindGenericPassword.argtypes = [
        ctypes.c_void_p, ctypes.c_uint32, ctypes.c_char_p,
        ctypes.c_uint32, ctypes.c_char_p, ctypes.POINTER(ctypes.c_uint32),
        ctypes.POINTER(ctypes.c_void_p), ctypes.c_void_p,
    ]
    api.SecKeychainFindGenericPassword.restype = ctypes.c_int32
    api.SecKeychainAddGenericPassword.argtypes = [
        ctypes.c_void_p, ctypes.c_uint32, ctypes.c_char_p,
        ctypes.c_uint32, ctypes.c_char_p, ctypes.c_uint32,
        ctypes.c_char_p, ctypes.c_void_p,
    ]
    api.SecKeychainAddGenericPassword.restype = ctypes.c_int32
    api.SecKeychainItemFreeContent.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
    return api


def existing_key(api):
    size = ctypes.c_uint32()
    data = ctypes.c_void_p()
    status = api.SecKeychainFindGenericPassword(
        None, len(SERVICE), SERVICE, len(ACCOUNT), ACCOUNT,
        ctypes.byref(size), ctypes.byref(data), None,
    )
    if status == -25300:  # errSecItemNotFound is the only safe create condition.
        return None
    if status != 0:
        raise RuntimeError(f"Keychain read failed ({status}); no key was created or replaced.")
    try:
        payload = json.loads(ctypes.string_at(data, size.value))
        if payload.get("applicationId") != ACCOUNT.decode():
            raise RuntimeError("Unexpected Keychain record; refusing to replace it.")
        base64.b64decode(payload["pkcs12"], validate=True)
        if not payload.get("password"):
            raise RuntimeError("Incomplete Keychain record; refusing to replace it.")
        return payload
    finally:
        api.SecKeychainItemFreeContent(None, data)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--initialize-key", action="store_true", help="Create or verify the Keychain entry without building.")
    parser.add_argument("--require-existing-key", action="store_true", help="Refuse to create a replacement signing identity for an app update.")
    parser.add_argument("--format", choices=["appbundle", "apk"], default="appbundle", help="Build a Play bundle or a directly installable APK.")
    parser.add_argument("--sync-api-url", help="Turn on account sync against this server. Leave out for a build without sync.")
    args = parser.parse_args()
    java_home = os.environ.get("JAVA_HOME")
    keytool = str(Path(java_home) / "bin/keytool") if java_home else shutil.which("keytool")
    jarsigner = str(Path(java_home) / "bin/jarsigner") if java_home else shutil.which("jarsigner")
    flutter = shutil.which("flutter")
    if not keytool or (not args.initialize_key and (not flutter or not jarsigner)):
        raise RuntimeError("Set JAVA_HOME and put the Flutter SDK bin directory on PATH first.")
    api = keychain_api()
    payload = existing_key(api)
    if payload is None and args.require_existing_key:
        raise RuntimeError("Existing upload key is missing; app update stopped without creating a new key.")
    release_dir = ROOT / ".deployment/play"
    release_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="signing-", dir=release_dir) as temporary:
        os.chmod(temporary, 0o700)
        keystore = Path(temporary) / "upload.p12"
        environment = dict(os.environ)
        if payload is None:
            password = secrets.token_urlsafe(48)
            environment["SMART_GICHUL_UPLOAD_PASSWORD"] = password
            subprocess.run([
                keytool, "-genkeypair", "-noprompt", "-storetype", "PKCS12",
                "-keystore", str(keystore), "-alias", "upload", "-keyalg", "RSA",
                "-keysize", "3072", "-validity", "10000", "-dname", "CN=Smart Gichul Upload",
                "-storepass:env", "SMART_GICHUL_UPLOAD_PASSWORD",
                "-keypass:env", "SMART_GICHUL_UPLOAD_PASSWORD",
            ], env=environment, check=True)
            os.chmod(keystore, 0o600)
            payload = {
                "applicationId": ACCOUNT.decode(), "password": password,
                "pkcs12": base64.b64encode(keystore.read_bytes()).decode(),
            }
            encoded = json.dumps(payload).encode()
            status = api.SecKeychainAddGenericPassword(
                None, len(SERVICE), SERVICE, len(ACCOUNT), ACCOUNT,
                len(encoded), encoded, None,
            )
            if status != 0:
                raise RuntimeError(f"Keychain save failed ({status}); release was not built.")
            if existing_key(api) != payload:
                raise RuntimeError("Keychain verification failed; release was not built.")
            print("Upload key created and verified in macOS Keychain.", flush=True)
        else:
            print("Reusing the existing macOS Keychain upload key.", flush=True)
            keystore.touch(mode=0o600)
            keystore.write_bytes(base64.b64decode(payload["pkcs12"], validate=True))
        environment.update({
            "SMART_GICHUL_UPLOAD_STORE": str(keystore),
            "SMART_GICHUL_UPLOAD_PASSWORD": payload["password"],
            "SMART_GICHUL_UPLOAD_ALIAS": "upload",
        })
        subprocess.run([
            keytool, "-exportcert", "-rfc", "-keystore", str(keystore),
            "-alias", "upload", "-storepass:env", "SMART_GICHUL_UPLOAD_PASSWORD",
            "-file", str(release_dir / "upload-certificate.pem"),
        ], env=environment, check=True)
        if args.initialize_key:
            return
        defines = [f"--dart-define=SYNC_API_URL={args.sync_api_url}"] if args.sync_api_url else []
        # Phones use ARM. The Play bundle keeps every ABI because Play splits it.
        platforms = ["--target-platform", "android-arm,android-arm64"] if args.format == "apk" else []
        subprocess.run([flutter, "build", args.format, "--release", *platforms, *defines], cwd=ROOT / "mobile", env=environment, check=True)
        if args.format == "appbundle":
            artifact = ROOT / "mobile/build/app/outputs/bundle/release/app-release.aab"
            verification = subprocess.run([jarsigner, "-verify", str(artifact)], capture_output=True, text=True, check=True)
            if "jar verified." not in verification.stdout:
                raise RuntimeError("The bundle signature was not verified.")
        else:
            artifact = ROOT / "mobile/build/app/outputs/flutter-apk/app-release.apk"
            tools = Path(os.environ.get("ANDROID_HOME", os.environ.get("ANDROID_SDK_ROOT", ""))) / "build-tools"
            signers = sorted(tools.glob("*/apksigner"), key=lambda p: tuple(int(x) for x in p.parent.name.split(".") if x.isdigit()))
            apksigner = str(signers[-1]) if signers else shutil.which("apksigner")
            if not apksigner:
                raise RuntimeError("Set ANDROID_HOME or put apksigner on PATH to verify the APK.")
            subprocess.run([apksigner, "verify", str(artifact)], env=environment, check=True)
        print(f"Verified signed Android artifact: {artifact}", flush=True)


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, subprocess.CalledProcessError) as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
