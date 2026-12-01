import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:disas_diary/models/dungeon.dart';
import 'package:disas_diary/main.dart';
import 'package:disas_diary/providers/app_state.dart';
import 'package:disas_diary/providers/dungeons_state.dart';
import 'package:disas_diary/services/persistence_service.dart';
import 'package:disas_diary/widgets/cached_artwork_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:disas_diary/utils/artwork_cache.dart';
import 'package:disas_diary/utils/scryfall_artwork_url.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _old =
    'https://cards.scryfall.io/large/front/6/f/6f509dbe-6ec7-4438-ab36-e20be46c9922.jpg';
const _new =
    'https://cards.scryfall.io/display/front/6/f/6f509dbe-6ec7-4438-ab36-e20be46c9922.webp';
final _jpeg = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAABAAEDASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAAb/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/8QAFQEBAQAAAAAAAAAAAAAAAAAABgf/xAAUEQEAAAAAAAAAAAAAAAAAAAAA/9oADAMBAAIRAxEAPwCLAGVxf//Z',
);
final _webp = base64Decode(
  'UklGRjwAAABXRUJQVlA4IDAAAADQAQCdASoBAAEAAUAmJaACdLoB+AADsAD+8ut//NgVzXPv9//S4P0uD9Lg/9KQAAA=',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every verified dungeon preview uses the correct full-card front WebP',
      () {
    const idsByName = {
      'Dungeon of the Mad Mage': '6f509dbe-6ec7-4438-ab36-e20be46c9922',
      'Lost Mine of Phandelver': '59b11ff8-f118-4978-87dd-509dc0c8c932',
      'Tomb of Annihilation': '70b284bd-7a8f-4b60-8238-f746bdc5b236',
      'Undercity': '2c65185b-6cf0-451d-985e-56aa45d9a57d',
      "Baldur's Gate Wilderness": 'a9d56324-8293-4500-a9ad-fed351ccf966',
    };
    final dungeons = Dungeon.loadAll();
    expect(dungeons.length, idsByName.length);
    for (final dungeon in dungeons) {
      final id = idsByName[dungeon.name]!;
      expect(dungeon.scryfallId, id);
      expect(dungeon.scryfallImageUrl,
          'https://cards.scryfall.io/display/front/${id[0]}/${id[1]}/$id.webp');
      expect(Dungeon.fromJson(dungeon.toJson()).scryfallImageUrl,
          dungeon.scryfallImageUrl);
    }
  });

  test(
      'normalizes only known Scryfall large JPEG paths and preserves face/query',
      () {
    expect(ScryfallArtworkUrl.displayUrl(_old), _new);
    expect(ScryfallArtworkUrl.displayUrl(_new), _new);
    expect(ScryfallArtworkUrl.legacyLargeUrl(_new), _old);
    final backOld = '${_old.replaceFirst('/front/', '/back/')}?123';
    final backNew = '${_new.replaceFirst('/front/', '/back/')}?123';
    expect(ScryfallArtworkUrl.displayUrl(backOld), backNew);
    expect(ScryfallArtworkUrl.legacyLargeUrl(backNew), backOld);
    for (final unchanged in [
      _old.replaceFirst('cards.scryfall.io', 'example.com'),
      _old.replaceFirst('cards.scryfall.io', 'cards.scryfall.io.example.com'),
      _old.replaceFirst('https:', 'http:'),
      _old.replaceFirst('/large/', '/normal/'),
      'https://cards.scryfall.io/large/front/a/b/not-a-uuid.jpg',
      'file:///tmp/user.jpg',
      'data:image/jpeg;base64,AAAA',
    ]) {
      expect(ScryfallArtworkUrl.displayUrl(unchanged), unchanged);
      expect(ScryfallArtworkUrl.legacyLargeUrl(unchanged), isNull);
    }
  });

  group('native artwork cache', () {
    late Directory temp;
    late Directory cache;
    const channel = MethodChannel('plugins.flutter.io/path_provider');

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('disa-cache-test-');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'getApplicationSupportDirectory');
        return temp.path;
      });
      cache = await ArtworkCache.getCacheDirectory();
    });

    tearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      await temp.delete(recursive: true);
    });

    test('warm legacy JPEG remains accessible offline by both URL forms',
        () async {
      final oldFile =
          File('${cache.path}/${md5.convert(utf8.encode(_old))}.jpg');
      // A local stand-in for previously downloaded contents; no migration
      // modifies or deletes this file, even when called by the new URL.
      final oldBytes = _jpeg;
      await oldFile.writeAsBytes(oldBytes);
      final offlineClient =
          MockClient((_) async => fail('cache must work offline'));
      expect(
          (await ArtworkCache.downloadAndCache(_new, client: offlineClient))
              ?.path,
          oldFile.path);
      expect((await ArtworkCache.getCachedFile(_old))?.path, oldFile.path);
      expect(await oldFile.readAsBytes(), oldBytes);
      expect(await cache.list().length, 1);
    });

    test('cold requests normalize old URL and cache decodable WebP bytes',
        () async {
      var requests = 0;
      final client = MockClient((request) async {
        requests++;
        expect(request.url.toString(), _new);
        return http.Response.bytes(_webp, 200,
            headers: {'content-type': 'image/webp'});
      });
      final result = await ArtworkCache.downloadAndCache(_old, client: client);
      expect(result, isNotNull);
      expect(result!.path.endsWith('.webp'), isTrue);
      expect(await result.readAsBytes(), _webp);
      final codec = await ui.instantiateImageCodec(Uint8List.fromList(_webp));
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 1);
      expect(frame.image.height, 1);
      frame.image.dispose();
      codec.dispose();
      expect((await ArtworkCache.downloadAndCache(_new, client: client))?.path,
          result.path);
      expect((await ArtworkCache.downloadAndCache(_old, client: client))?.path,
          result.path);
      expect(requests, 1);
    });

    test('retired endpoint is never retried when new endpoint is unavailable',
        () async {
      var requests = 0;
      final client = MockClient((request) async {
        requests++;
        expect(request.url.toString(), _new);
        return http.Response('not found', 404);
      });
      expect(await ArtworkCache.downloadAndCache(_old, client: client), isNull);
      expect(requests, 1);
      expect(await cache.list().length, 0);
    });

    test('does not cache a non-image response at the new display URL',
        () async {
      final client = MockClient((request) async {
        expect(request.url.toString(), _new);
        return http.Response('<html>Temporary error</html>', 200);
      });
      expect(await ArtworkCache.downloadAndCache(_old, client: client), isNull);
      expect(await cache.list().length, 0);
    });

    testWidgets('dungeon preview opens from toolkit using cached legacy JPEG',
        (tester) async {
      final oldFile =
          File('${cache.path}/${md5.convert(utf8.encode(_old))}.jpg');
      await tester.runAsync(() async => oldFile.writeAsBytes(_jpeg));
      SharedPreferences.setMockInitialValues({});
      final persistence =
          PersistenceService(await SharedPreferences.getInstance());
      final dungeons = DungeonsState(persistence);
      await dungeons.initialize();
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AppState(persistence)),
          ChangeNotifierProvider.value(value: dungeons),
        ],
        child: const DisasDiaryApp(),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dungeons'));
      await tester.pumpAndSettle();
      expect(find.text('Dungeon of the Mad Mage'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('Preview card').first);
        await tester.pump();
        // File IO completes in real time, while widget tests use fake time.
        for (var attempt = 0; attempt < 100; attempt++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await tester.pump();
          final images = tester.widgetList<Image>(find.byType(Image));
          if (images.any((image) => image.image is FileImage)) break;
        }
      });
      await tester.pumpAndSettle();
      final preview =
          tester.widget<CachedArtworkImage>(find.byType(CachedArtworkImage));
      expect(preview.imageUrl, _new);
      final fileImage = tester
          .widgetList<Image>(find.byType(Image))
          .singleWhere(
            (image) => image.image is FileImage,
          )
          .image as FileImage;
      expect(fileImage.file.path, oldFile.path);
      expect(
          find.text('Failed to fetch from Scryfall. Card text:'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      dungeons.dispose();
    });

    test('other hosts retain their exact URL and existing filename', () async {
      const other = 'https://example.com/user.jpg';
      final existing =
          File('${cache.path}/${md5.convert(utf8.encode(other))}.jpg');
      await existing.writeAsBytes([1, 2, 3]);
      final offlineClient =
          MockClient((_) async => fail('no unnecessary request'));
      expect(
          (await ArtworkCache.downloadAndCache(other, client: offlineClient))
              ?.path,
          existing.path);
      expect(await existing.readAsBytes(), [1, 2, 3]);
    });
  });
}
