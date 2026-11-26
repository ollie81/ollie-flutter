// Which store this build is for. The Google Play bundle is built with
// --dart-define=PLAY_STORE=true (see .github/workflows/main.yml); the
// APK that's shared directly is built without it.
const bool isPlayStoreBuild = bool.fromEnvironment('PLAY_STORE');

// Voice -- hold-to-talk messages and hearing Ollie's replies -- isn't
// on the Play Store yet. There the mic shows "coming soon" and the
// reply speakers are hidden; the directly shared APK keeps full voice.
const bool voiceComingSoon = isPlayStoreBuild;

// Google Play Billing isn't available to Ollie yet, so no build sells
// anything in-app: Premium is bought on the website, and the app reads
// the same account's Premium from the backend (see premium.py). The
// Play purchase code stays (services/purchase_service.dart) -- set
// this to true once a Play merchant account and its products exist.
const bool playBillingEnabled = false;
