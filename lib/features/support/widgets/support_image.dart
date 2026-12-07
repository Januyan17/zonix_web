import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:zonixweb/core/theme/app_dimens.dart';
import 'package:zonixweb/core/theme/zonix_colors.dart';
import 'package:zonixweb/core/utils/date_format.dart';
import 'package:zonixweb/core/utils/snackbar.dart';
import 'package:zonixweb/features/support/models/support_message.dart';
import 'package:zonixweb/features/support/services/support_service.dart';
import 'package:zonixweb/features/support/utils/support_errors.dart';

Future<void> warmSupportImages(
  BuildContext context,
  Iterable<String> paths,
) async {
  final list = paths.toSet().toList();
  if (list.isEmpty) return;
  final urls = SupportImageUrls.instance;
  await urls.prefetch(list);
  for (final path in list) {
    if (!context.mounted) return;
    urls
        .urlFor(path, thumb: urls.thumbsAvailable)
        .then((url) {
          if (!context.mounted) return;
          precacheImage(supportImageProvider(url), context, onError: (_, _) {});
        })
        .catchError((Object _) {});
  }
}

class SupportSignedImage extends StatefulWidget {
  const SupportSignedImage({
    super.key,
    required this.path,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.thumbnail = false,
    this.previewWhileLoading = false,
  });

  final String path;
  final BoxFit fit;
  final double? width;
  final double? height;
  final bool thumbnail;
  final bool previewWhileLoading;

  @override
  State<SupportSignedImage> createState() => _SupportSignedImageState();
}

class _SupportSignedImageState extends State<SupportSignedImage> {
  final _urls = SupportImageUrls.instance;
  late bool _thumb = widget.thumbnail && _urls.thumbsAvailable;
  late Future<String> _url = _resolve();
  bool _thumbFailed = false;
  int _attempt = 0;

  Future<String> _resolve() => _urls.urlFor(widget.path, thumb: _thumb);

  @override
  void didUpdateWidget(SupportSignedImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _thumb = widget.thumbnail && _urls.thumbsAvailable;
      _thumbFailed = false;
      _url = _resolve();
    }
  }

  void _retry() {
    _urls.forget(widget.path);
    setState(() {
      _attempt++;
      _url = _resolve();
    });
  }

  void _fallBackToOriginal() {
    if (_thumbFailed) return;
    _thumbFailed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _thumb = false;
        _url = _resolve();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      key: ValueKey('$_thumb#$_attempt'),
      future: _url,
      initialData: _urls.cached(widget.path, thumb: _thumb),
      builder: (context, snapshot) {
        final url = snapshot.data;
        if (url == null) {
          if (snapshot.hasError) {
            if (_thumb) {
              _fallBackToOriginal();
              return _placeholder();
            }
            return _failed(snapshot.error);
          }
          return _placeholder();
        }
        return Image(
          key: ValueKey('$url#$_attempt'),
          image: supportImageProvider(url),
          fit: widget.fit,
          width: widget.width,
          height: widget.height,
          gaplessPlayback: true,
          frameBuilder: (context, child, frame, wasSync) {
            if (frame == null && !wasSync) return _placeholder();
            if (_thumbFailed && !_thumb) _urls.markThumbsUnavailable();
            return child;
          },
          errorBuilder: (context, error, _) {
            if (_thumb) {
              _fallBackToOriginal();
              return _placeholder();
            }
            debugPrint(
              '[Support] photo failed to load: ${widget.path}: $error',
            );
            return _failed(error);
          },
        );
      },
    );
  }

  Widget _placeholder() {
    final preview = widget.previewWhileLoading && !_thumb
        ? _urls.cached(widget.path, thumb: true)
        : null;
    const spinner = SizedBox(
      width: AppDimens.spinnerBox,
      height: AppDimens.spinnerBox,
      child: CircularProgressIndicator(strokeWidth: 2),
    );
    if (preview != null) {
      return Stack(
        alignment: Alignment.center,
        children: [
          Image(
            image: supportImageProvider(preview),
            fit: widget.fit,
            width: widget.width,
            height: widget.height,
          ),
          spinner,
        ],
      );
    }
    return Container(
      width: widget.width,
      height: widget.height,
      color: ZonixColors.navy.withValues(alpha: 0.06),
      alignment: Alignment.center,
      child: spinner,
    );
  }

  Widget _failed(Object? error) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Container(
      width: widget.width,
      height: widget.height,
      color: ZonixColors.navy.withValues(alpha: 0.06),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(AppDimens.spacing8),
      child: Tooltip(
        message: error == null
            ? 'Could not load photo'
            : friendlySupportError(error),
        child: TextButton.icon(
          onPressed: _retry,
          icon: Icon(Icons.broken_image_outlined, color: color),
          label: Text('Retry', style: TextStyle(color: color)),
        ),
      ),
    );
  }
}

class SupportImageThumb extends StatelessWidget {
  const SupportImageThumb({
    super.key,
    required this.path,
    required this.onTap,
    this.size = 240,
  });

  final String path;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppDimens.radiusLarge),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: size,
              maxHeight: size,
              minWidth: 120,
              minHeight: 120,
            ),
            child: SupportSignedImage(
              path: path,
              fit: BoxFit.cover,
              thumbnail: true,
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showSupportImageLightbox(
  BuildContext context, {
  required SupportMessage message,
  SupportService? service,
}) {
  final path = message.imagePath;
  if (path == null) return Future.value();
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.88),
    builder: (_) => _Lightbox(
      message: message,
      path: path,
      service: service ?? SupportService(),
    ),
  );
}

class _Lightbox extends StatefulWidget {
  const _Lightbox({
    required this.message,
    required this.path,
    required this.service,
  });

  final SupportMessage message;
  final String path;
  final SupportService service;

  @override
  State<_Lightbox> createState() => _LightboxState();
}

class _LightboxState extends State<_Lightbox> {
  final _transform = TransformationController();

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _zoom(double factor) {
    final current = _transform.value.getMaxScaleOnAxis();
    final target = (current * factor).clamp(1.0, 6.0);
    final size = MediaQuery.sizeOf(context);
    final center = Offset(size.width / 2, size.height / 2);
    final scale = target / current;
    final m = _transform.value.clone()
      ..translateByDouble(center.dx, center.dy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1)
      ..translateByDouble(-center.dx, -center.dy, 0, 1);
    _transform.value = target == 1.0 ? Matrix4.identity() : m;
  }

  Future<void> _launch(Future<String> Function() url) async {
    try {
      final uri = Uri.parse(await url());
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) showSnackBarMessage(context, 'Could not open photo');
    } catch (e) {
      if (mounted) {
        showSnackBarMessage(
          context,
          'Could not open photo. ${friendlySupportError(e)}',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.message;
    final note = m.note;
    Widget action(IconData icon, String tooltip, VoidCallback onPressed) =>
        IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          color: Colors.white,
          icon: Icon(icon),
        );
    return Dialog.fullscreen(
      backgroundColor: Colors.transparent,
      child: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      [
                        m.shopName ?? 'Photo',
                        formatShortDateTime(m.createdAt),
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  action(Icons.zoom_out_rounded, 'Zoom out', () => _zoom(0.6)),
                  action(Icons.zoom_in_rounded, 'Zoom in', () => _zoom(1.6)),
                  action(
                    Icons.open_in_new_rounded,
                    'Open in new tab',
                    () => _launch(
                      () => SupportImageUrls.instance.urlFor(widget.path),
                    ),
                  ),
                  action(
                    Icons.download_rounded,
                    'Download',
                    () =>
                        _launch(() => widget.service.downloadUrl(widget.path)),
                  ),
                  action(
                    Icons.close_rounded,
                    'Close',
                    () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: InteractiveViewer(
              transformationController: _transform,
              minScale: 1,
              maxScale: 6,
              child: Center(
                child: SupportSignedImage(
                  path: widget.path,
                  fit: BoxFit.contain,
                  previewWhileLoading: true,
                ),
              ),
            ),
          ),
          if (note != null)
            SafeArea(
              top: false,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                color: Colors.black.withValues(alpha: 0.4),
                child: SelectableText(
                  note,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, height: 1.4),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class SupportPhotoGrid extends StatelessWidget {
  const SupportPhotoGrid({
    super.key,
    required this.messages,
    required this.onOpen,
  });

  final List<SupportMessage> messages;
  final ValueChanged<SupportMessage> onOpen;

  @override
  Widget build(BuildContext context) {
    final photos = messages
        .where((m) => m.showsImage)
        .toList()
        .reversed
        .toList();
    if (photos.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'No photos in this conversation.',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(AppDimens.spacing16),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 180,
        mainAxisSpacing: AppDimens.spacing10,
        crossAxisSpacing: AppDimens.spacing10,
      ),
      itemCount: photos.length,
      itemBuilder: (context, i) {
        final m = photos[i];
        return Tooltip(
          message: [formatShortDateTime(m.createdAt), ?m.note].join('\n'),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppDimens.radiusLarge),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: () => onOpen(m),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    SupportSignedImage(path: m.imagePath!, thumbnail: true),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.55),
                            ],
                          ),
                        ),
                        child: Text(
                          formatShortDateTime(m.createdAt),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: AppDimens.fontCaption,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
