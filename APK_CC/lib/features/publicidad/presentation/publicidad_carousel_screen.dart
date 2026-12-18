import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../../../core/services/queue_manager.dart';
import '../../../widgets/common/common_widgets.dart';

/// Reproductor de pantalla completa para una categoría publicitaria.
/// Utiliza [MediaCarouselPlayer] con imágenes y videos.
/// Para volver atrás en APK se usan los gestos/botones del sistema o mantener presionado.
class PublicidadCarouselScreen extends StatefulWidget {
  final Map<String, dynamic> seccion;
  final QueueManager queueManager;

  const PublicidadCarouselScreen({
    super.key,
    required this.seccion,
    required this.queueManager,
  });

  @override
  State<PublicidadCarouselScreen> createState() =>
      _PublicidadCarouselScreenState();
}

class _PublicidadCarouselScreenState extends State<PublicidadCarouselScreen> {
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

  @override
  Widget build(BuildContext context) {
    final List<String> mediaUrls =
        (widget.seccion['imagenes'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList();

    return PopScope(
      canPop: true,
      child: GestureDetector(
        onLongPress: () => Navigator.of(context).pop(),
        behavior: HitTestBehavior.translucent,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            children: [
              ValueListenableBuilder<Map<String, dynamic>>(
                valueListenable: widget.queueManager.publicidadConfigNotifier,
                builder: (context, config, _) {
                  final int tiempoSegundos =
                      (config['tiempoSegundos'] as num?)?.toInt() ?? 5;
                  final String transicionTipo =
                      config['transicionTipo']?.toString() ?? 'fade';

                  return MediaCarouselPlayer(
                    mediaUrls: mediaUrls,
                    resolveUrl: _buildImageUrl,
                    tiempoSegundos: tiempoSegundos,
                    transicionTipo: transicionTipo,
                    showMuteButton: true,
                    emptyMessage: 'No hay contenido en esta sección.',
                  );
                },
              ),
              if (kIsWeb)
                Positioned(
                  top: 32,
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
        ),
      ),
    );
  }
}
