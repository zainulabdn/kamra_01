/// Compile-time switches for screenshots and debugging. All are empty in a
/// normal build.
///
/// `--dart-define=KAMRA_POSE=yawDeg,pitchDeg,explode` skips the boot and
/// freezes the engine test screen on one pose.
const String kFixedPose = String.fromEnvironment('KAMRA_POSE');

/// `--dart-define=KAMRA_BOOT_T=1.0` freezes the boot at that many seconds.
const String kBootFreeze = String.fromEnvironment('KAMRA_BOOT_T');

/// `--dart-define=KAMRA_HUD=true` starts with the HUD showing.
const bool kShowHud = bool.fromEnvironment('KAMRA_HUD');

/// `--dart-define=KAMRA_CARD=1` starts Home on that card (0, 1 or 2).
const int kStartCard = int.fromEnvironment('KAMRA_CARD');

/// `--dart-define=KAMRA_PRODUCT=true` opens the product page straight away.
const bool kOpenProduct = bool.fromEnvironment('KAMRA_PRODUCT');

/// `--dart-define=KAMRA_HOTSPOT=1` opens that hotspot's label on arrival.
const int kOpenHotspot = int.fromEnvironment('KAMRA_HOTSPOT', defaultValue: -1);

/// `--dart-define=KAMRA_SCRUB=0.5` scrolls the product page to that point of
/// the exploded-lens scrub (0 to 1) on arrival.
const String _scrubTo = String.fromEnvironment('KAMRA_SCRUB');
final double kScrubTo = _scrubTo.isEmpty ? -1 : double.parse(_scrubTo);

/// `--dart-define=KAMRA_FOCUS=3,0.5` scrolls the product page to the focus
/// playground on arrival and sets the aperture stop (0-7) and the focus
/// ruler (0-1).
const String kFocusPreset = String.fromEnvironment('KAMRA_FOCUS');

/// `--dart-define=KAMRA_SPECS=true` scrolls the product page to the specs.
const bool kShowSpecs = bool.fromEnvironment('KAMRA_SPECS');

/// `--dart-define=KAMRA_BAG=2` puts that many cameras in the bag and opens
/// the bag sheet on Home.
const int kOpenBag = int.fromEnvironment('KAMRA_BAG');

/// `--dart-define=KAMRA_FINISH=1` starts with that finish (0-2).
const int kStartFinish = int.fromEnvironment('KAMRA_FINISH');

/// `--dart-define=KAMRA_LENS=2` starts with that lens fitted (0-2; 1 is the
/// 35 the camera comes with).
const int kStartLens = int.fromEnvironment('KAMRA_LENS', defaultValue: 1);

/// `--dart-define=KAMRA_VIEW=2` opens the product page in that view
/// (0 solid, 1 X-ray, 2 wireframe).
const int kStartView = int.fromEnvironment('KAMRA_VIEW');

/// `--dart-define=KAMRA_CONFIG=true` scrolls the product page to the finish
/// and lens choices on arrival.
const bool kShowConfig = bool.fromEnvironment('KAMRA_CONFIG');

/// `--dart-define=KAMRA_OPEN=shoot` opens a screen over Home on arrival:
/// shoot, roll, how, shop, menu, or `item:` and an item id (item:lens-90).
const String kOpenScreen = String.fromEnvironment('KAMRA_OPEN');

/// `--dart-define=KAMRA_SHOTS=6` puts that many frames on the roll, taken
/// with a spread of settings.
const int kStartShots = int.fromEnvironment('KAMRA_SHOTS');
