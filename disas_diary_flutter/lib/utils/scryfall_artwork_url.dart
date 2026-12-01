/// Scryfall's full-card `large` JPEG endpoint is being retired. Keep the
/// card's UUID and face stable while resolving it to the `display` WebP.
class ScryfallArtworkUrl {
  const ScryfallArtworkUrl._();

  static final _largePath = RegExp(
    r'^/large/(front|back)/[0-9a-f]/[0-9a-f]/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.jpg$',
  );
  static final _displayPath = RegExp(
    r'^/display/(front|back)/[0-9a-f]/[0-9a-f]/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.webp$',
  );

  static Uri? _cardUri(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'cards.scryfall.io' ||
        uri.userInfo.isNotEmpty ||
        (uri.hasPort && uri.port != 443)) {
      return null;
    }
    return uri;
  }

  /// Used for actual network requests, including web rendering.
  static String displayUrl(String url) {
    final uri = _cardUri(url);
    if (uri == null || !_largePath.hasMatch(uri.path)) return url;
    final displayPath = uri.path.replaceFirst('/large/', '/display/');
    return uri
        .replace(
            path: '${displayPath.substring(0, displayPath.length - 3)}webp')
        .toString();
  }

  /// Prior installed clients cached display artwork under the large JPEG URL.
  /// Only used to look up an existing file; never request the retiring endpoint.
  static String? legacyLargeUrl(String url) {
    final uri = _cardUri(url);
    if (uri == null || !_displayPath.hasMatch(uri.path)) return null;
    final legacyPath = uri.path.replaceFirst('/display/', '/large/');
    return uri
        .replace(path: '${legacyPath.substring(0, legacyPath.length - 4)}jpg')
        .toString();
  }

  static bool isDisplayWebP(String url) {
    final uri = _cardUri(url);
    return uri != null && _displayPath.hasMatch(uri.path);
  }
}
