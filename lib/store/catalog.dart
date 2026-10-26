// What the (fictional) store sells. Prices, names and copy are invented.

import '../engine/camera_model.dart';

enum ItemKind { camera, lens, accessory }

class Item {
  const Item({
    required this.id,
    required this.kind,
    required this.name,
    required this.tagline,
    required this.copy,
    required this.price,
    required this.specs,
    this.lens,
  });

  final String id;
  final ItemKind kind;

  /// "LENS 28 F/2" or "KAMRA 01".
  final String name;

  /// One short line under the name.
  final String tagline;

  /// A few sentences for the item's page.
  final String copy;

  /// In rupees. For the camera, the body with the 35 it comes with.
  final int price;

  /// Label and value pairs for the spec list.
  final List<(String, String)> specs;

  /// For a lens: its index in kLenses.
  final int? lens;
}

/// The body alone, and each lens alone. The camera's price is the body
/// plus the lens fitted to it.
const int kBodyPrice = 149000;
const List<int> kLensPrices = [52000, 40000, 64000];

/// The camera's price with lens [lens] fitted.
int cameraPrice(int lens) => kBodyPrice + kLensPrices[lens];

const Item kCamera = Item(
  id: 'kamra-01',
  kind: ItemKind.camera,
  name: 'KAMRA 01',
  tagline: 'Compact camera',
  copy: 'A compact with one fixed lens and nothing you do not need.',
  price: kBodyPrice + 40000,
  specs: [],
);

final List<Item> kLensItems = [
  for (var i = 0; i < kLenses.length; i++)
    Item(
      id: 'lens-${kLenses[i].focal}',
      kind: ItemKind.lens,
      name: 'LENS ${kLenses[i].label}',
      tagline: const ['Wide', 'Everyday', 'Portrait'][i],
      copy: const [
        'Short and wide. Streets, rooms, the whole table at dinner. It '
            'barely sticks out past the grip.',
        'The lens the camera comes with: about what your eye takes in, '
            'and fast enough for the last light of the day.',
        'Long, slim and calm. Faces at a polite distance, the background '
            'melted into soft circles.',
      ][i],
      price: kLensPrices[i],
      lens: i,
      specs: [
        ('FOCAL LENGTH', '${kLenses[i].focal} MM'),
        ('WIDEST', 'F/${kLenses[i].fNumber}'),
        ('ELEMENTS', '5'),
        ('BLADES', '9'),
        ('LENGTH', '${(kLenses[i].frontZ - Kamra01.frontZ).round()} MM'),
      ],
    ),
];

const List<Item> kAccessories = [
  Item(
    id: 'hood',
    kind: ItemKind.accessory,
    name: 'LENS HOOD',
    tagline: 'Keeps the sun off the glass',
    copy:
        'A short round hood in machined aluminium. It screws into the front '
        'ring and stops stray light before it reaches the first element.',
    price: 6500,
    specs: [('DIAMETER', '52 MM'), ('DEPTH', '18 MM'), ('WEIGHT', '24 G')],
  ),
  Item(
    id: 'flash',
    kind: ItemKind.accessory,
    name: 'FLASH KF-1',
    tagline: 'A small light for the hot shoe',
    copy:
        'A flash the size of a matchbox with a head that tilts up for '
        'bounce. One button, one dial, one AA battery.',
    price: 24000,
    specs: [('GUIDE NO.', '14'), ('TILT', '90°'), ('WEIGHT', '96 G')],
  ),
  Item(
    id: 'grip',
    kind: ItemKind.accessory,
    name: 'THUMB GRIP',
    tagline: 'One-handed, all day',
    copy:
        'Slides into the hot shoe and gives your thumb something to hold, '
        'so the camera hangs safely from one hand.',
    price: 9800,
    specs: [('MOUNT', 'HOT SHOE'), ('FINISH', 'BLACK'), ('WEIGHT', '14 G')],
  ),
  Item(
    id: 'release',
    kind: ItemKind.accessory,
    name: 'SOFT RELEASE',
    tagline: 'An amber button for the shutter',
    copy:
        'Screws into the shutter button and raises it a few millimetres, '
        'so a gentle press is all it takes.',
    price: 2400,
    specs: [('THREAD', 'CABLE'), ('HEIGHT', '6 MM'), ('WEIGHT', '3 G')],
  ),
];

/// Everything the shop lists, the camera first.
final List<Item> kShopItems = [kCamera, ...kLensItems, ...kAccessories];

Item itemById(String id) => kShopItems.firstWhere((i) => i.id == id);

/// "PKR 189,000".
String formatPrice(int rupees) {
  final digits = rupees.toString();
  final out = StringBuffer('PKR ');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}
