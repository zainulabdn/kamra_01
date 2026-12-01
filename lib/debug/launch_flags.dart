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
