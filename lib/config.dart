/// Shows the "Testing" tools in Settings (add / remove test memories).
/// Set to false before releasing the app to the public.
const bool kShowTestTools = true;

/// "Watch an ad to open now" on Break the seal.
const int kAdUnlocksPerDay = 1;
const int kAdUnlockMinAgeDays = 182; // about 6 months

/// Google's official TEST ad units: safe to tap, never pay out.
/// Replace with your own AdMob IDs before release (and in setup.sh / Info.plist).
const String kRewardedAdUnitAndroid = 'ca-app-pub-3940256099942544/5224354917';
const String kRewardedAdUnitIos = 'ca-app-pub-3940256099942544/1712485313';

/// Extra plays of today's game, each unlocked by watching a short video.
const int kGameAdReplaysPerDay = 1;

/// Google sign-in (Android) needs the *Web* OAuth client ID from your Google
/// Cloud project: Credentials › OAuth client ID › Web application. Paste it
/// in place of the empty defaultValue below, e.g.
/// defaultValue: '1234-abc.apps.googleusercontent.com'. See docs/google-drive-setup.md.
const String kGoogleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID', defaultValue: '');
