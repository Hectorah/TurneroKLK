import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'media_card.dart';

/// Reproductor multimedia reutilizable en carrusel para imágenes y videos (.mp4 / .webm).
/// Utilizado tanto en la pantalla de Publicidad como en el protector por inactividad del Kiosco.
class MediaCarouselPlayer extends StatefulWidget {
  final List<String> mediaUrls;
  final String Function(String url) resolveUrl;
  final int tiempoSegundos;
  final String transicionTipo;
  final bool showMuteButton;
  final String emptyMessage;

  const MediaCarouselPlayer({
    super.key,
    required this.mediaUrls,
    required this.resolveUrl,
    this.tiempoSegundos = 5,
    this.transicionTipo = 'fade',
    this.showMuteButton = true,
    this.emptyMessage = 'No hay contenido multimedia disponible.',
  });

  @override
  State<MediaCarouselPlayer> createState() => _MediaCarouselPlayerState();
}

class _MediaCarouselPlayerState extends State<MediaCarouselPlayer> {
  Timer? _timer;
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    if (widget.mediaUrls.isNotEmpty) {
      _scheduleNextIfImage();
    }
  }

  @override
  void didUpdateWidget(covariant MediaCarouselPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final bool urlsChanged =
        oldWidget.mediaUrls.length != widget.mediaUrls.length ||
            !_listEquals(oldWidget.mediaUrls, widget.mediaUrls);
    final bool timingChanged =
        oldWidget.tiempoSegundos != widget.tiempoSegundos;

    if (urlsChanged) {
      _currentIndex = 0;
      _scheduleNextIfImage();
    } else if (timingChanged && widget.mediaUrls.isNotEmpty) {
      _scheduleNextIfImage();
    }
  }

  bool _listEquals(List<String> a, List<String> b) {
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool _isVideo(String url) {
    final lower = url.toLowerCase();
    return lower.endsWith('.mp4') || lower.endsWith('.webm');
  }

  void _scheduleNextIfImage() {
    _timer?.cancel();
    if (widget.mediaUrls.isEmpty) return;

    final int safeIndex = _currentIndex % widget.mediaUrls.length;
    if (_isVideo(widget.mediaUrls[safeIndex])) {
      // El reproductor de video notificará cuando termine para avanzar.
      return;
    }

    _timer = Timer(Duration(seconds: widget.tiempoSegundos.clamp(2, 120)), () {
      _nextPage();
    });
  }

  void _nextPage() {
    if (!mounted || widget.mediaUrls.isEmpty) return;
    setState(() {
      _currentIndex = (_currentIndex + 1) % widget.mediaUrls.length;
    });
    _scheduleNextIfImage();
  }

  Widget _buildTransition(Widget child, Animation<double> animation) {
    switch (widget.transicionTipo) {
      case 'slide_h':
        final slideIn = Tween<Offset>(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(animation);
        return SlideTransition(position: slideIn, child: child);
      case 'slide_v':
        final slideIn = Tween<Offset>(
          begin: const Offset(0, 1),
          end: Offset.zero,
        ).animate(animation);
        return SlideTransition(position: slideIn, child: child);
      case 'scale':
        return ScaleTransition(scale: animation, child: child);
      case 'none':
        return child;
      case 'fade':
      default:
        return FadeTransition(opacity: animation, child: child);
    }
  }

  Widget _buildMediaItem(int index) {
    final rawUrl = widget.mediaUrls[index];
    final resolvedUrl = widget.resolveUrl(rawUrl);

    if (_isVideo(rawUrl)) {
      return _CarouselVideoItem(
        key: ValueKey<String>('video_${index}_$resolvedUrl'),
        url: resolvedUrl,
        onFinished: _nextPage,
        isOnlyItem: widget.mediaUrls.length == 1,
        showMuteButton: widget.showMuteButton,
      );
    }

    return CachedNetworkImage(
      key: ValueKey<String>('img_${index}_$resolvedUrl'),
      imageUrl: resolvedUrl,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      placeholder: (_, _) => const ShimmerBox(borderRadius: BorderRadius.zero),
      errorWidget: (_, _, _) => const Center(
        child: Icon(
          Icons.broken_image_rounded,
          color: Colors.white54,
          size: 80,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.mediaUrls.isEmpty) {
      return Container(
        color: Colors.black,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: Text(
          widget.emptyMessage,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 22),
        ),
      );
    }

    final int safeIndex = _currentIndex % widget.mediaUrls.length;
    return Container(
      color: Colors.black,
      width: double.infinity,
      height: double.infinity,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 700),
        transitionBuilder: _buildTransition,
        child: _buildMediaItem(safeIndex),
      ),
    );
  }
}

class _CarouselVideoItem extends StatefulWidget {
  final String url;
  final VoidCallback onFinished;
  final bool isOnlyItem;
  final bool showMuteButton;

  const _CarouselVideoItem({
    super.key,
    required this.url,
    required this.onFinished,
    required this.isOnlyItem,
    required this.showMuteButton,
  });

  @override
  State<_CarouselVideoItem> createState() => _CarouselVideoItemState();
}

class _CarouselVideoItemState extends State<_CarouselVideoItem> {
  late VideoPlayerController _controller;
  bool _isMuted = true;
  bool _isInitialized = false;
  bool _hasFinished = false;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url))
      ..initialize().then((_) {
        if (!mounted) return;
        setState(() => _isInitialized = true);
        _controller.setVolume(_isMuted ? 0.0 : 1.0);
        _controller.setLooping(widget.isOnlyItem);
        _controller.play();
      }).catchError((_) {
        if (mounted) {
          setState(() => _hasError = true);
          if (!widget.isOnlyItem) {
            Future.delayed(const Duration(seconds: 2), () {
              if (mounted && !_hasFinished) {
                _hasFinished = true;
                widget.onFinished();
              }
            });
          }
        }
      });

    _controller.addListener(_videoListener);
  }

  void _videoListener() {
    if (_hasFinished || !mounted || !_controller.value.isInitialized) return;

    final duration = _controller.value.duration;
    final position = _controller.value.position;
    if (duration <= Duration.zero) return;

    final reached60s = position >= const Duration(seconds: 60);
    final isNearEnd = position >= duration - const Duration(milliseconds: 200);

    if (reached60s || (!widget.isOnlyItem && isNearEnd)) {
      _hasFinished = true;
      _controller.pause();
      widget.onFinished();
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_videoListener);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      return const Center(
        child: Icon(
          Icons.videocam_off_rounded,
          color: Colors.white54,
          size: 72,
        ),
      );
    }

    if (!_isInitialized) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white54),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: _controller.value.size.width > 0
                ? _controller.value.size.width
                : 1280,
            height: _controller.value.size.height > 0
                ? _controller.value.size.height
                : 720,
            child: VideoPlayer(_controller),
          ),
        ),
        if (widget.showMuteButton)
          Positioned(
            bottom: 30,
            right: 30,
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.black54,
                shape: BoxShape.circle,
              ),
              child: IconButton(
                icon: Icon(
                  _isMuted ? Icons.volume_off : Icons.volume_up,
                  color: Colors.white,
                  size: 28,
                ),
                onPressed: () {
                  setState(() {
                    _isMuted = !_isMuted;
                    _controller.setVolume(_isMuted ? 0.0 : 1.0);
                  });
                },
              ),
            ),
          ),
      ],
    );
  }
}
