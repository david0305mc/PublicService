// Public metadata for the verified developer-signed, directly installable APK.
const previousRelease = Object.freeze({
  name: '스마트 기출',
  applicationId: 'kr.smartgichul.app',
  version: '0.1.0',
  versionCode: 1,
  releasedAt: '2026-12-26',
  minimumAndroid: '7.0',
  filename: 'smart-gichul-0.1.0.apk',
  path: '/downloads/smart-gichul-0.1.0.apk',
  objectKey: 'android/0.1.0/1/smart-gichul-0.1.0.apk',
  bytes: 70071504,
  sha256: 'c71e26314ca1a1a7f9beedb622344ab6a5993f0a2c93326b24a1c82c78cd8abf',
  certificateSha256: '158bbaf1887fc67011a027a2eca0d97f4d8e7ec6d7e5c975cb6120b9647c7e60',
});

export const androidRelease = Object.freeze({
  ...previousRelease,
  version: '0.2.0',
  versionCode: 2,
  filename: 'smart-gichul-0.2.0.apk',
  path: '/downloads/smart-gichul-0.2.0.apk',
  objectKey: 'android/0.2.0/2/smart-gichul-0.2.0.apk',
  bytes: 71071144,
  sha256: 'f5b9fd449d93765db3a6d78f8bd27494c49a6e1c225f6ba41bec682b4911eea4',
});

export const androidReleases = Object.freeze([androidRelease, previousRelease]);
