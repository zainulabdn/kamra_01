/// Copy for the three Home cards. All of it is invented.
class HeroCard {
  const HeroCard(this.label, this.headline, this.copy);

  final String label, headline, copy;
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
];

/// The (invented) price shown on every card and on the product page.
const String kPrice = 'PKR 189,000';
