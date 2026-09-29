import '../../engine/camera_model.dart';
import '../../store/catalog.dart';

/// What a Home card leads to.
enum CardKind { product, shoot, shop, pipeline }

/// Copy for the Home cards. All of it is invented.
class HeroCard {
  const HeroCard(
    this.label,
    this.headline,
    this.copy, {
    this.kind = CardKind.product,
    this.cta = 'Explore',
  });

  final String label, headline, copy;
  final CardKind kind;

  /// The button's label.
  final String cta;
}

const List<HeroCard> heroCards = [
  HeroCard(
    '01 / CAMERA',
    'Light,\nheld still.',
    'A compact with one fixed lens and nothing you do not need.',
  ),
  HeroCard(
    '02 / OPTICS',
    'Five pieces\nof glass.',
    'A 35 mm f/1.4 with nine blades. Open it up and look inside.',
  ),
  HeroCard(
    '03 / X-RAY',
    'Every point,\ndrawn live.',
    'Fifteen thousand points on a canvas. No images anywhere.',
  ),
  HeroCard(
    '04 / SHOOT',
    'Take it out\nat night.',
    'A street of lights to aim at, and a roll of thirty-six frames.',
    kind: CardKind.shoot,
    cta: 'Shoot',
  ),
  HeroCard(
    '05 / LENSES',
    'Three lenses,\none mount.',
    'Wide, everyday and portrait, and a few small things to go with them.',
    kind: CardKind.shop,
    cta: 'Shop',
  ),
  HeroCard(
    '06 / PIPELINE',
    'Drawn from\nnothing.',
    'No pictures, no 3D files. Watch the camera drawn, pass by pass.',
    kind: CardKind.pipeline,
    cta: 'See how',
  ),
];

/// The (invented) price shown on the product cards: the camera with the
/// lens it comes with.
final String kPrice = formatPrice(cameraPrice(kKitLens));
