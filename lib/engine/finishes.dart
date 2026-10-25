// Finishes: the same camera in three colourways. A finish is a list of part
// colours; anything it does not mention keeps the model's own colour. The
// renderer takes them as base colours, so changing finish is a colour blend
// and nothing is rebuilt.

import 'dart:typed_data';

import 'mesh.dart';
import 'renderer.dart';

class Finish {
  const Finish(this.name, this.top, this.body, this.colors);

  /// "SILVER".
  final String name;

  /// The two colours of the swatch: the top plate and the body covering.
  final int top, body;

  /// Part name to colour (0xAARRGGBB).
  final Map<String, int> colors;
}

const List<Finish> kFinishes = [
  // The camera as modelled: black covering under a satin silver top.
  Finish('SILVER', 0xFFA6A6AB, 0xFF202024, {}),
  // Everything dark, so the amber details are the only colour left.
  Finish('GRAPHITE', 0xFF2E2E33, 0xFF1B1B1E, {
    'body': 0xFF1B1B1E,
    'top plate': 0xFF2E2E33,
    'grip': 0xFF121214,
    'mount': 0xFF34343A,
    'aperture ring': 0xFF2A2A2F,
    'rear dial': 0xFF2E2E33,
    'shutter collar': 0xFF2E2E33,
    'mode dial': 0xFF2E2E33,
    'hot shoe': 0xFF232327,
  }),
  // Paper-white covering and silver rings.
  Finish('PAPER', 0xFFA6A6AB, 0xFFE2DCCF, {
    'body': 0xFFE2DCCF,
    'grip': 0xFFD3CCBD,
    'focus ring': 0xFFBDBDC2,
    'front barrel': 0xFFC4C4C9,
    'filter ring': 0xFFC4C4C9,
    'aperture ring': 0xFFA4A4A9,
  }),
];

/// Every finish as base colours for one part list, ready to blend.
class FinishPalette {
  FinishPalette(Model model) {
    final parts = model.parts;
    for (final finish in kFinishes) {
      final rgb = Float32List(parts.length * 3);
      for (var i = 0; i < parts.length; i++) {
        final c = finish.colors[parts[i].name];
        rgb
          ..[i * 3] = c == null ? parts[i].r : ((c >> 16) & 0xFF) / 255
          ..[i * 3 + 1] = c == null ? parts[i].g : ((c >> 8) & 0xFF) / 255
          ..[i * 3 + 2] = c == null ? parts[i].b : (c & 0xFF) / 255;
      }
      _colors.add(rgb);
    }
  }

  final List<Float32List> _colors = [];

  /// Gives [renderer] the colours of finish [from] blended [t] of the way
  /// to finish [to]. The renderer's model must have the same parts, in the
  /// same order, as the model this palette was made for. Allocates nothing.
  void apply(SceneRenderer renderer, int from, int to, double t) {
    final a = _colors[from], b = _colors[to], out = renderer.baseColor;
    for (var i = 0; i < out.length; i++) {
      out[i] = a[i] + (b[i] - a[i]) * t;
    }
  }
}
