# Scryfall artwork migration (2026-12-01)

[Scryfall's image-format change](https://scryfall.com/blog/new-webp-images-jpeg-deprecations-237) retires the `large` JPEG variant on January 1, 2027. Disa's Diary needs the entire dungeon card (including text and map), so its replacement is `/display/...webp`, not the illustration-only `/art/...webp`.

All five bundled Scryfall IDs were verified against the cards API and the exact no-query URL now returned by `Dungeon.scryfallImageUrl` was fetched successfully (HTTP 200, `image/webp`, RIFF/WebP magic):

| Dungeon | Verified Scryfall ID | Face |
| --- | --- | --- |
| Dungeon of the Mad Mage | `6f509dbe-6ec7-4438-ab36-e20be46c9922` | front |
| Lost Mine of Phandelver | `59b11ff8-f118-4978-87dd-509dc0c8c932` | front |
| Tomb of Annihilation | `70b284bd-7a8f-4b60-8238-f746bdc5b236` | front |
| Undercity // The Initiative | `2c65185b-6cf0-451d-985e-56aa45d9a57d` | front (Undercity) |
| Baldur's Gate Wilderness | `a9d56324-8293-4500-a9ad-fed351ccf966` | front |

The shared artwork URL helper maps only the known Scryfall CDN `large` JPEG path to `display` WebP. It preserves the UUID, face and query, and leaves other URLs alone. Both native and web download paths use this helper. Native clients look up the canonical new WebP cache filename first and the corresponding legacy JPEG filename second; no prior cache files are deleted, moved or rewritten. A cold cache fetches only the new endpoint. Failure continues to display the dungeon's text instead of breaking the tool. No persisted dungeon state changes are required.

Regression coverage includes the old/new URL forms, front/back, query preservation, unrelated URLs, all five dungeon IDs and serialization, cached JPEG offline, decodable newly downloaded WebP, unavailable/non-image responses, toolkit-to-dungeon preview route, and web URL selection and WebP decoding. The old toolkit smoke test was updated to navigate from the home menu into the tracker before asserting Tarmogoyf, preserving its original assertions.

Validation (Flutter 3.41.2): `flutter analyze --no-pub` clean; `flutter test --no-pub` 9 passed (2 browser-only tests skipped on native); `flutter test --no-pub --platform chrome test/scryfall_artwork_web_test.dart` 2 passed; `flutter build web --no-pub --no-web-resources-cdn` succeeded. No physical-device installation or deployment was performed.
