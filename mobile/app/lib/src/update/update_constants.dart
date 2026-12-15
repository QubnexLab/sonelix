/// Shared updater constants. Keep the version in sync with pubspec.yaml.
const String kSonelixVersion = '1.1.6+10';
const String kSonelixVersionName = '1.1.6';
const int kSonelixVersionCode = 10;

const String kUpdateOwner = 'QubnexLab';
const String kUpdateRepo = 'sonelix-progress';

const String kAndroidPackageId = 'dev.ytmrs.ytm_mobile';
const String kIosPackageId = 'dev.ytmrs.ytmMobile';

/// Fill this with the public TestFlight or App Store URL when available.
/// An empty value keeps the iOS handoff visibly inactive instead of faking it.
const String kIosStoreUrl = '';

const String kUpdateTokenKey = 'sonelix_update_token';
const String kUpdateAutoCheckKey = 'sonelix_update_auto_check';
const String kUpdateWifiOnlyKey = 'sonelix_update_wifi_only';
const String kUpdatePrereleaseKey = 'sonelix_update_prerelease';
const String kUpdateLastCheckKey = 'sonelix_update_last_check_ms';

const Duration kUpdateCheckInterval = Duration(hours: 24);
