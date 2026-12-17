import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../core/services/queue_manager.dart';
import '../../../widgets/common/media_card.dart';
import 'package:video_player/video_player.dart';

class PublicidadCarouselScreen extends StatefulWidget {
  final Map<String, dynamic> seccion;
  final QueueManager queueManager;

  const PublicidadCarouselScreen({
    super.key,
    required this.seccion,
    required this.queueManager,
  });

  @override
  State<PublicidadCarouselScreen> createState() => _PublicidadCarouselScreenState();
}

class _PublicidadCarouselScreenState extends State<PublicidadCarouselScreen> {
  Timer? _timer;
  int _currentPage = 0;
  List<String> _imagenes = [];

  // Configuración actual
  int _tiempoSegundos = 5;
  String _transicionTipo = 'fade';

  @override
  void initState() {
    super.initState();
    final rawImgs = widget.seccion['imagenes'] as List<dynamic>? ?? [];
    _imagenes = rawImgs.map((e) => e.toString()).toList();

    widget.queueManager.publicidadConfigNotifier.addListener(_onConfigChanged);
    _loadConfig();

    if (_imagenes.isNotEmpty) {
      _startAutoPlay();
    }
  }

  void _loadConfig() {
    final config = widget.queueManager.publicidadConfigNotifier.value;
    _tiempoSegundos = config['tiempoSegundos'] ?? 5;
    _transicionTipo = config['transicionTipo'] ?? 'fade';
  }

  void _onConfigChanged() {
    if (!mounted) return;
    setState(() {
      _loadConfig();
    });
    // Restart timer to apply new time immediately if changed
    if (_imagenes.isNotEmpty) {
      _startAutoPlay();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.queueManager.publicidadConfigNotifier.removeListener(_onConfigChanged);
    super.dispose();
  }

  bool _isVideo(String url) {
    final lowerUrl = url.toLowerCase();
    return lowerUrl.endsWith('.mp4') || lowerUrl.endsWith('.webm');
  }

  void _startAutoPlay() {
    _timer?.cancel();
    if (_imagenes.isEmpty) return;
    
    // Si el actual es video, no iniciamos el timer regular.
    // El reproductor de video nos avisará cuando termine para avanzar.
    if (_isVideo(_imagenes[_currentPage])) {
      return;
    }
    
    _timer = Timer.periodic(Duration(seconds: _tiempoSegundos), (Timer timer) {
      _nextPage();
    });
  }

  void _nextPage() {
    if (!mounted) return;
    setState(() {
      if (_currentPage < _imagenes.length - 1) {
        _currentPage++;
      } else {
        _currentPage = 0;
      }
    });
    // Al cambiar de página, re-evaluamos el auto-play
    // Si la nueva página es imagen, _startAutoPlay iniciará el timer.
    // Si es video, no iniciará timer y esperará al callback del video.
    _startAutoPlay();
  }

  String _buildImageUrl(String url) {
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return url;
    }
    String baseUrl = widget.queueManager.webSocketService.getServerIp();
    if (!baseUrl.startsWith('http')) {
      baseUrl = 'http://$baseUrl';
    }
    return '$baseUrl$url';
  }

  Widget _buildMediaItem(int index) {
    final url = _imagenes[index];
    if (_isVideo(url)) {
      return _VideoPlayerItem(
        key: ValueKey<int>(index),
        url: _buildImageUrl(url),
        onFinished: _nextPage,
        isOnlyItem: _imagenes.length == 1,
      );
    } else {
      return CachedNetworkImage(
        imageUrl: _buildImageUrl(url),
        key: ValueKey<int>(index),
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        placeholder: (_, _) => const ShimmerBox(borderRadius: BorderRadius.zero),
        errorWidget: (context, url, error) {
          return const Center(
            child: Icon(Icons.broken_image_rounded, color: Colors.white54, size: 80),
          );
        },
      );
    }
  }

  Widget _buildTransition(Widget child, Animation<double> animation) {
    switch (_transicionTipo) {
      case 'slide_h':
        final slideIn = Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero).animate(animation);
        return SlideTransition(position: slideIn, child: child);
      case 'slide_v':
        final slideIn = Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero).animate(animation);
        return SlideTransition(position: slideIn, child: child);
      case 'scale':
        return ScaleTransition(scale: animation, child: child);
      case 'none':
        return child; // Instantáneo
      case 'fade':
      default:
        return FadeTransition(opacity: animation, child: child);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          if (_imagenes.isEmpty)
            const Center(
              child: Text(
                'No hay imágenes para esta sección.',
                style: TextStyle(color: Colors.white, fontSize: 24),
              ),
            )
          else
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 800),
              transitionBuilder: _buildTransition,
              child: _buildMediaItem(_currentPage),
            ),
          
          // Botón de regreso flotante
          Positioned(
            top: 40,
            left: 20,
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.black45,
                shape: BoxShape.circle,
              ),
              child: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ),
          

        ],
      ),
    );
  }
}

class _VideoPlayerItem extends StatefulWidget {
  final String url;
  final VoidCallback onFinished;
  final bool isOnlyItem;

  const _VideoPlayerItem({
    super.key,
    required this.url,
    required this.onFinished,
    required this.isOnlyItem,
  });

  @override
  State<_VideoPlayerItem> createState() => _VideoPlayerItemState();
}

class _VideoPlayerItemState extends State<_VideoPlayerItem> {
  late VideoPlayerController _controller;
  bool _isMuted = true;
  bool _isInitialized = false;
  bool _hasFinished = false;

  @override
  void initState() {
    super.initState();
    // Usa networkUrl (o network en versiones anteriores, asumiendo 2.9+)
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url))
      ..initialize().then((_) {
        if (!mounted) return;
        setState(() {
          _isInitialized = true;
        });
        _controller.setVolume(_isMuted ? 0.0 : 1.0);
        _controller.setLooping(widget.isOnlyItem);
        _controller.play();
      });

    _controller.addListener(_videoListener);
  }

  void _videoListener() {
    if (_hasFinished || !mounted || !_controller.value.isInitialized) return;

    final duration = _controller.value.duration;
    final position = _controller.value.position;

    // Saltar al terminar o si supera el límite de 60 segundos
    final reached60s = position >= const Duration(seconds: 60);
    // Para dar un pequeño margen de buffer o de imprecisión en `duration == position`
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
            width: _controller.value.size.width,
            height: _controller.value.size.height,
            child: VideoPlayer(_controller),
          ),
        ),
        // Botón de mute opcional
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
