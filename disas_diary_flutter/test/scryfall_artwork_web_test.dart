import 'dart:convert';
import 'dart:ui' as ui;

import 'package:disas_diary/widgets/cached_artwork_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('web artwork resolves legacy Scryfall URL to WebP',
      (tester) async {
    const legacy =
        'https://cards.scryfall.io/large/back/2/c/2c65185b-6cf0-451d-985e-56aa45d9a57d.jpg?123';
    const display =
        'https://cards.scryfall.io/display/back/2/c/2c65185b-6cf0-451d-985e-56aa45d9a57d.webp?123';
    await tester.pumpWidget(const MaterialApp(
      home: CachedArtworkImage(imageUrl: legacy),
    ));
    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as NetworkImage).url, display);
    await tester.pumpWidget(const SizedBox.shrink());
  }, skip: !kIsWeb);

  test('web decoder supports WebP artwork', () async {
    final bytes = base64Decode(
      'UklGRjwAAABXRUJQVlA4IDAAAADQAQCdASoBAAEAAUAmJaACdLoB+AADsAD+8ut//NgVzXPv9//S4P0uD9Lg/9KQAAA=',
    );
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    expect(frame.image.width, 1);
    expect(frame.image.height, 1);
    frame.image.dispose();
    codec.dispose();
  }, skip: !kIsWeb);
}
