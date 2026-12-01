import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../utils/artwork_cache.dart';
import '../utils/scryfall_artwork_url.dart';

/// A reusable widget that displays a cached network image.
///
/// On native platforms, checks the local cache first and falls back to
/// downloading and caching the image. On web, uses [Image.network] directly.
class CachedArtworkImage extends StatefulWidget {
  final String imageUrl;
  final BoxFit fit;
  final Widget? placeholder;
  final Widget? errorWidget;

  const CachedArtworkImage({
    super.key,
    required this.imageUrl,
    this.fit = BoxFit.contain,
    this.placeholder,
    this.errorWidget,
  });

  @override
  State<CachedArtworkImage> createState() => _CachedArtworkImageState();
}

class _CachedArtworkImageState extends State<CachedArtworkImage> {
  File? _cachedFile;
  bool _loading = true;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _loadImage();
    }
  }

  @override
  void didUpdateWidget(CachedArtworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _cachedFile = null;
      _loading = true;
      _hasError = false;
      if (!kIsWeb) {
        _loadImage();
      }
    }
  }

  Future<void> _loadImage() async {
    final url = widget.imageUrl;
    File? file;
    try {
      // The cache resolves both migrated WebP and legacy JPEG data before
      // making a request for the current display endpoint.
      file = await ArtworkCache.downloadAndCache(url);
    } catch (_) {
      // An unavailable cache directory must not leave a stuck spinner.
    }
    if (mounted && widget.imageUrl == url) {
      setState(() {
        _cachedFile = file;
        _loading = false;
        _hasError = file == null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // On web, skip caching and use Image.network directly
    if (kIsWeb) {
      return Image.network(
        ScryfallArtworkUrl.displayUrl(widget.imageUrl),
        fit: widget.fit,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return widget.placeholder ??
              const Center(child: CircularProgressIndicator());
        },
        errorBuilder: (context, error, stackTrace) {
          return widget.errorWidget ??
              const Center(child: Icon(Icons.broken_image, size: 48));
        },
      );
    }

    if (_loading) {
      return widget.placeholder ??
          const Center(child: CircularProgressIndicator());
    }

    if (_hasError || _cachedFile == null) {
      return widget.errorWidget ??
          const Center(child: Icon(Icons.broken_image, size: 48));
    }

    return Image.file(
      _cachedFile!,
      fit: widget.fit,
      errorBuilder: (context, error, stackTrace) {
        return widget.errorWidget ??
            const Center(child: Icon(Icons.broken_image, size: 48));
      },
    );
  }
}
