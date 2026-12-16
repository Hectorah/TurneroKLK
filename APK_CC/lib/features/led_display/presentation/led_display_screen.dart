import 'package:flutter/material.dart';
import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_tts/flutter_tts.dart';
import '../../../core/models/producto_carrusel.dart';
import '../../../core/models/system_config.dart';
import '../../../core/services/role_service.dart';
import '../../../core/services/queue_manager.dart';
import '../../../core/services/vitrina_controller.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../widgets/dynamic_store_logo.dart';
import '../../role_selection/presentation/role_selection_screen.dart';

/// Pantalla 2: Visor LED (Diseñado para Televisores/Smart TVs).
/// Sincronizado en tiempo real con 3 columnas premium, animaciones triples y reproducción de campana.
/// Los carruseles ahora consumen datos dinámicos del VitrinaController vía ValueNotifier.
class LedDisplayScreen extends StatefulWidget {
  final RoleService roleService;
  final QueueManager queueManager;

  const LedDisplayScreen({
    super.key,
    required this.roleService,
    required this.queueManager,
  });

  @override
  State<LedDisplayScreen> createState() => _LedDisplayScreenState();
}

class _LedDisplayScreenState extends State<LedDisplayScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animationController;
  late final Animation<double> _scaleAnimation;
  late final AudioPlayer _audioPlayer;
  late final FlutterTts _flutterTts;
  int _animationRepetitions = 0;
  DateTime _currentTime = DateTime.now();
  late final Timer _clockTimer;
  bool _audioEnabled = true;
  bool _audioPreloaded = false;
  bool _ttsEnabled = true; // Text-to-Speech habilitado
  bool _ttsInitialized = false;
  
  Timer? _antiScreenSaverTimer;
  double _antiScreenSaverPos = 0.0;

  String? _selectedAreaId;
  int _lastKnownTicket = 0;

  // Para detección de triple tap en el logo
  int _logoTapCount = 0;
  Timer? _logoTapTimer;

  @override
  void initState() {
    super.initState();
    _audioPlayer = AudioPlayer();
    _flutterTts = FlutterTts();

    // Inicializar TTS
    _initializeTts();

    // Configura la animación de latido
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.0,
          end: 1.15,
        ).chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 40,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.15,
          end: 0.96,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 30,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 0.96,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: 30,
      ),
    ]).animate(_animationController);

    // Reloj en tiempo real
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {
          _currentTime = DateTime.now();
        });
      }
    });

    // Anti-Screensaver hardware: Movimiento invisible para TVs
    _antiScreenSaverTimer = Timer.periodic(const Duration(minutes: 2), (timer) {
      if (mounted) {
        setState(() {
          _antiScreenSaverPos = _antiScreenSaverPos == 0.0 ? 1.0 : 0.0;
        });
      }
    });

    // Escucha cambios de áreas para animar y reproducir sonido si cambia la propia
    widget.queueManager.areasNotifier.addListener(_handleAreasChange);
    widget.queueManager.lastRecallNotifier.addListener(_handleRecallEvent);

    // Precargar audio para web (mejora performance y evita retrasos)
    if (kIsWeb) {
      _preloadAudio();
    }
  }

  /// Precarga el audio para evitar retrasos en la reproducción (especialmente en web)
  Future<void> _preloadAudio() async {
    try {
      // En web, usar AudioCache es más confiable
      await _audioPlayer.setSource(AssetSource('sounds/level-up.mp3'));
      _audioPreloaded = true;
      debugPrint('Audio precargado exitosamente');
    } catch (e) {
      debugPrint('Error precargando audio: $e');
      _audioPreloaded = false;
    }
  }

  @override
  void dispose() {
    widget.queueManager.areasNotifier.removeListener(_handleAreasChange);
    widget.queueManager.lastRecallNotifier.removeListener(_handleRecallEvent);
    _clockTimer.cancel();
    _animationController.dispose();
    _audioPlayer.dispose();
    _flutterTts.stop();
    _logoTapTimer?.cancel(); // Limpiar timer de triple tap
    super.dispose();
  }

  /// Inicializa el TTS nativo
  Future<void> _initializeTts() async {
    try {
      // Configurar TTS para español
      await _flutterTts.setLanguage("es-ES");
      await _flutterTts.setSpeechRate(0.9); // Velocidad normal
      await _flutterTts.setVolume(1.0); // Volumen máximo
      await _flutterTts.setPitch(1.0); // Tono normal

      _ttsInitialized = true;
      debugPrint('TTS inicializado correctamente');
    } catch (e) {
      debugPrint('Error inicializando TTS: $e');
      _ttsInitialized = false;
      _ttsEnabled = false;
    }
  }

  void _handleRecallEvent() {
    if (!mounted || _selectedAreaId == null) return;
    final recall = widget.queueManager.lastRecallNotifier.value;
    if (recall == null || recall['areaId'] != _selectedAreaId) return;
    final int ticketNum = (recall['currentTicket'] as num?)?.toInt() ?? _lastKnownTicket;
    if (ticketNum <= 0) return;

    if (_audioEnabled) {
      _playSound().then((_) => _speakTicketNumber(ticketNum));
    }
    _animationRepetitions = 0;
    _playTripleAnimation();
  }

  /// Verifica si hubo un cambio en el turno del área seleccionada
  void _handleAreasChange() {
    if (!mounted || _selectedAreaId == null) return;

    final areas = widget.queueManager.areasNotifier.value;
    final index = areas.indexWhere((a) => a['id'] == _selectedAreaId);
    if (index != -1) {
      final int currentTicket = areas[index]['currentTicket'] as int;
      if (currentTicket != _lastKnownTicket && currentTicket != 0) {
        _lastKnownTicket = currentTicket;
        if (_audioEnabled) {
          // 1. Reproducir sonido de campana
          _playSound().then((_) {
            // 2. Después de que termine el sonido, decir el número de turno
            _speakTicketNumber(currentTicket);
          });

          // 3. Reiniciar repeticiones de la animación de escala
          _animationRepetitions = 0;
          _playTripleAnimation();
        }
      }
    }
  }

  /// Reproduce el sonido con manejo mejorado para web
  Future<void> _playSound() async {
    if (!_audioEnabled) return;

    try {
      if (kIsWeb) {
        // En web: usar setSource si ya está precargado, o precargar y reproducir
        if (_audioPreloaded) {
          await _audioPlayer.resume();
        } else {
          await _audioPlayer.setSource(AssetSource('sounds/level-up.mp3'));
          await _audioPlayer.resume();
          _audioPreloaded = true;
        }
      } else {
        // En móvil: método tradicional - reproducir y esperar a que termine
        await _audioPlayer.play(AssetSource('sounds/level-up.mp3'));

        // Esperar aproximadamente la duración del sonido (1.5 segundos)
        await Future.delayed(const Duration(milliseconds: 1500));
      }
    } catch (e) {
      debugPrint('Error reproduciendo sonido: $e');
      // Si falla en web, intentar precargar para el próximo intento
      if (kIsWeb && !_audioPreloaded) {
        _preloadAudio();
      }
    }
  }

  /// Alterna el estado de audio (silenciar/activar)
  void _toggleAudio() {
    setState(() {
      _audioEnabled = !_audioEnabled;
    });
  }

  /// Usa Text-to-Speech para decir el número de turno actual (solo en web)
  Future<void> _speakTicketNumber(int ticketNumber) async {
    if (!_ttsEnabled || !_ttsInitialized) {
      debugPrint(
        'TTS no habilitado o no inicializado: _ttsEnabled=$_ttsEnabled, _ttsInitialized=$_ttsInitialized',
      );
      return;
    }

    final ticketText = _getTicketSpeechText(ticketNumber);

    debugPrint(
      'TTS solicitado para turno: $ticketNumber - Texto: "$ticketText"',
    );

    try {
      // Hablar el número de turno
      await _flutterTts.speak(ticketText);
      debugPrint('TTS ejecutado correctamente: $ticketText');
    } catch (e) {
      debugPrint('Error en TTS: $e');
    }
  }

  /// Función para probar el TTS manualmente
  Future<void> _testTts() async {
    debugPrint('=== PRUEBA MANUAL DE TTS ===');

    if (!_ttsInitialized) {
      _showTtsTestResult('TTS no inicializado');
      return;
    }

    try {
      // Probar con varios números para demostrar la funcionalidad
      await _flutterTts.speak('Prueba de voz. Turno uno.');
      await Future.delayed(const Duration(milliseconds: 800));
      await _flutterTts.speak('Turno diez.');
      await Future.delayed(const Duration(milliseconds: 800));
      await _flutterTts.speak('Turno veinticinco.');
      await Future.delayed(const Duration(milliseconds: 800));
      await _flutterTts.speak('Turno noventa y nueve.');

      _showTtsTestResult('TTS funcionando correctamente');
    } catch (e) {
      debugPrint('Error en prueba TTS: $e');
      _showTtsTestResult('Error en TTS: $e');
    }
  }

  /// Muestra resultado de prueba TTS
  void _showTtsTestResult(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'TTS Test: $message',
          style: const TextStyle(fontSize: 14),
        ),
        duration: const Duration(seconds: 3),
        backgroundColor: const Color(0xFF2196F3),
      ),
    );
  }

  /// Verifica soporte de TTS
  void _checkTtsSupport() {
    debugPrint('Verificando soporte TTS...');

    if (kIsWeb) {
      debugPrint(
        '⚠️ TTS web requiere interacción del usuario en algunos navegadores/TV',
      );
    } else {
      debugPrint('✅ TTS nativo disponible para Android');
    }
  }

  /// Convierte el número de turno a texto para TTS en español
  String _getTicketSpeechText(int ticketNumber) {
    return 'Turno ${_numberToSpanish(ticketNumber)}';
  }

  /// Convierte un número a palabras en español
  String _numberToSpanish(int number) {
    if (number < 0 || number > 99) {
      return number.toString(); // Fallback para números fuera de rango
    }

    // Números del 0 al 15 tienen nombres especiales
    const units = [
      'cero',
      'uno',
      'dos',
      'tres',
      'cuatro',
      'cinco',
      'seis',
      'siete',
      'ocho',
      'nueve',
      'diez',
      'once',
      'doce',
      'trece',
      'catorce',
      'quince',
    ];

    // Números especiales del 16 al 19
    const specialTeens = ['dieciséis', 'diecisiete', 'dieciocho', 'diecinueve'];

    // Decenas
    const tens = [
      '',
      '',
      'veinte',
      'treinta',
      'cuarenta',
      'cincuenta',
      'sesenta',
      'setenta',
      'ochenta',
      'noventa',
    ];

    // Números del 0 al 15
    if (number <= 15) {
      return units[number];
    }

    // Números del 16 al 19
    if (number <= 19) {
      return specialTeens[number - 16];
    }

    // Números del 20 al 99
    final ten = number ~/ 10;
    final unit = number % 10;

    if (unit == 0) {
      // Números redondos: veinte, treinta, etc.
      return tens[ten];
    } else if (ten == 2) {
      // Veintiuno, veintidós, etc.
      final unitName = units[unit];
      if (unit == 1) return 'veintiuno';
      if (unit == 2) return 'veintidós';
      if (unit == 3) return 'veintitrés';
      if (unit == 6) return 'veintiséis';
      return 'veinti$unitName';
    } else {
      // Treinta y uno, cuarenta y dos, etc.
      final tenName = tens[ten];
      final unitName = units[unit];
      return '$tenName y $unitName';
    }
  }

  /// Widget para cargar imágenes de logos que funcione en web y móvil
  Widget _buildLogoImage(String assetPath, double size) {
    debugPrint('Cargando logo: $assetPath');

    return Image.asset(
      assetPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      errorBuilder: (context, error, stackTrace) {
        debugPrint('ERROR cargando logo $assetPath: $error');

        // Fallback - mostrar iniciales
        return Container(
          width: size,
          height: size,
          color: Colors.white,
          child: Center(
            child: Text(
              assetPath.contains('klk') ? 'KLK' : 'FP',
              style: TextStyle(
                color: const Color(0xFFD32F2F),
                fontSize: size * 0.3,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        );
      },
    );
  }

  void _playTripleAnimation() {
    if (_animationRepetitions < 3 && mounted) {
      _animationController.forward(from: 0.0).then((_) {
        _animationRepetitions++;
        _playTripleAnimation();
      });
    }
  }

  void _resetDeviceRole() async {
    await widget.roleService.clearRole();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => RoleSelectionScreen(
          roleService: widget.roleService,
          queueManager: widget.queueManager,
        ),
      ),
    );
  }

  /// Maneja el triple tap en el logo para salir del modo kiosco
  void _handleLogoTap() {
    // Cancelar timer anterior si existe
    _logoTapTimer?.cancel();
    _antiScreenSaverTimer?.cancel();

    // Incrementar contador
    _logoTapCount++;

    // Mostrar feedback visual
    if (_logoTapCount == 1) {
      // Primer tap - mostrar mensaje
      _showTapFeedback('Toca 2 veces más para salir');
    } else if (_logoTapCount == 2) {
      // Segundo tap
      _showTapFeedback('Una vez más para salir');
    } else if (_logoTapCount >= 3) {
      // Triple tap completado - salir del modo kiosco
      _logoTapCount = 0;
      _resetDeviceRole();
      return;
    }

    // Configurar timer para resetear contador después de 1.5 segundos
    _logoTapTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) {
        setState(() {
          _logoTapCount = 0;
        });
      }
    });
  }

  /// Muestra feedback visual para los taps
  void _showTapFeedback(String message) {
    // Mostrar snackbar o algún feedback
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        duration: const Duration(milliseconds: 800),
        backgroundColor: const Color(0xFFD32F2F),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(20),
      ),
    );
  }

  String _formatTime() {
    final String hour = _currentTime.hour.toString().padLeft(2, '0');
    final String minute = _currentTime.minute.toString().padLeft(2, '0');
    final String second = _currentTime.second.toString().padLeft(2, '0');
    return '$hour:$minute:$second';
  }

  String _formatDate() {
    const months = [
      'enero',
      'febrero',
      'marzo',
      'abril',
      'mayo',
      'junio',
      'julio',
      'agosto',
      'septiembre',
      'octubre',
      'noviembre',
      'diciembre',
    ];
    const weekdays = [
      'domingo',
      'lunes',
      'martes',
      'miércoles',
      'jueves',
      'viernes',
      'sábado',
    ];

    final int weekdayIdx = _currentTime.weekday == 7 ? 0 : _currentTime.weekday;
    final String dayName = weekdays[weekdayIdx];
    final String monthName = months[_currentTime.month - 1];

    return '$dayName, ${_currentTime.day} de $monthName';
  }

  String _maskCedula(String? cedula) {
    if (cedula == null || cedula.isEmpty) return '00.000.000';
    final raw = cedula.trim();
    if (raw.length < 5) return raw;
    final regExp = RegExp(r'\B(?=(\d{3})+(?!\d))');
    return raw.replaceAll(regExp, '.');
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<dynamic>>(
      valueListenable: widget.queueManager.areasNotifier,
      builder: (context, areas, _) {
        final bool isLandscape =
            MediaQuery.of(context).orientation == Orientation.landscape;

        if (_selectedAreaId == null) {
          return Stack(
            children: [
              _buildAreaSelection(areas, isLandscape),
              // Pixel invisible en movimiento anti-screensaver
              Positioned(
                top: _antiScreenSaverPos,
                left: _antiScreenSaverPos,
                child: const Opacity(
                  opacity: 0.01,
                  child: SizedBox(width: 1, height: 1),
                ),
              ),
            ],
          );
        }

        final areaIndex = areas.indexWhere((a) => a['id'] == _selectedAreaId);
        if (areaIndex == -1) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _selectedAreaId = null);
          });
          return _buildAreaSelection(areas, isLandscape);
        }
        final areaData = areas[areaIndex];
        final currentTicket = areaData['currentTicket'] as int;

        // ─── Colores dinámicos del área (personalizables desde el Panel de Control) ───
        Color ledPrimary;
        Color ledSecondary;
        try {
          final pStr = (areaData['ledColorPrimary'] as String? ?? '0xFFD32F2F')
              .replaceFirst('0x', '');
          ledPrimary = Color(int.parse(pStr, radix: 16));
        } catch (_) {
          ledPrimary = const Color(0xFFD32F2F);
        }
        try {
          final sStr =
              (areaData['ledColorSecondary'] as String? ?? '0xFFFFD600')
                  .replaceFirst('0x', '');
          ledSecondary = Color(int.parse(sStr, radix: 16));
        } catch (_) {
          ledSecondary = const Color(0xFFFFD600);
        }

        return ValueListenableBuilder<SystemConfig>(
          valueListenable: widget.queueManager.systemConfigNotifier,
          builder: (context, sysConfig, _) {
            final bool showVitrina = sysConfig.features.vitrina;
            final String? activeMostrador = _getActiveMostrador();

            return Scaffold(
              backgroundColor: const Color(0xFF080808), // Negro profundo de fondo
              body: Stack(
                children: [
                  SafeArea(
                    child: Column(
                      children: [
                        ValueListenableBuilder<bool>(
                          valueListenable: widget.queueManager.pausadoNotifier,
                          builder: (context, isPaused, _) {
                            if (!isPaused) return const SizedBox.shrink();
                            return Container(
                              width: double.infinity,
                              color: const Color(0xFFF59E0B),
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: const Text(
                                'SISTEMA EN PAUSA',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Color(0xFF0F172A),
                                  fontWeight: FontWeight.w900,
                                  fontSize: 16,
                                  letterSpacing: 1.5,
                                ),
                              ),
                            );
                          },
                        ),
                        // ─── BARRA SUPERIOR (Encabezado con logo dinámico y reloj) ───
                        Container(
                          height: context.isTv
                              ? context.hp(12.0)
                              : context.hp(9.0),
                          padding: EdgeInsets.symmetric(horizontal: context.wp(4.0)),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0E0E0E),
                            border: Border(
                              bottom: BorderSide(color: ledPrimary, width: 3),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              GestureDetector(
                                onTap: _handleLogoTap,
                                onLongPress: _resetDeviceRole,
                                child: Row(
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          width: context.isTv ? 60.0 : 45.0,
                                          height: context.isTv ? 60.0 : 45.0,
                                          margin: const EdgeInsets.only(right: 8),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(
                                              color: Colors.white24,
                                              width: 1.5,
                                            ),
                                          ),
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(7),
                                            child: DynamicStoreLogo(
                                              height: context.isTv ? 56.0 : 41.0,
                                              borderRadius: 7.0,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          width: context.isTv ? 60.0 : 45.0,
                                          height: context.isTv ? 60.0 : 45.0,
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(7),
                                            child: _buildLogoImage(
                                              'assets/logos/logo_klk.png',
                                              context.isTv ? 56.0 : 41.0,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(width: 12),
                                    Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          sysConfig.storeName,
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: context.isTv
                                                ? context.sp(1.8)
                                                : context.sp(2.2),
                                            fontWeight: FontWeight.bold,
                                            letterSpacing: 2.0,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Row(
                                children: [
                                  PopupMenuButton<String>(
                                    icon: Icon(
                                      _audioEnabled
                                          ? Icons.volume_up
                                          : Icons.volume_off,
                                      color: _audioEnabled ? Colors.white : Colors.grey,
                                      size: context.isTv ? 32.0 : 28.0,
                                    ),
                                    tooltip: 'Configuración de audio',
                                    onSelected: (value) {
                                      if (value == 'toggle_audio') {
                                        _toggleAudio();
                                      } else if (value == 'toggle_tts' && kIsWeb) {
                                        setState(() {
                                          _ttsEnabled = !_ttsEnabled;
                                        });
                                      } else if (value == 'test_tts') {
                                        _testTts();
                                      }
                                    },
                                    itemBuilder: (context) => [
                                      PopupMenuItem(
                                        value: 'toggle_audio',
                                        child: Row(
                                          children: [
                                            Icon(
                                              _audioEnabled
                                                  ? Icons.volume_off
                                                  : Icons.volume_up,
                                              color: _audioEnabled
                                                  ? Colors.red
                                                  : Colors.green,
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              _audioEnabled
                                                  ? 'Silenciar sonido'
                                                  : 'Activar sonido',
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (kIsWeb) ...[
                                        PopupMenuItem(
                                          value: 'toggle_tts',
                                          child: Row(
                                            children: [
                                              Icon(
                                                _ttsEnabled
                                                    ? Icons.record_voice_over
                                                    : Icons.voice_over_off,
                                                color: _ttsEnabled
                                                    ? Colors.green
                                                    : Colors.grey,
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                _ttsEnabled
                                                    ? 'Desactivar voz'
                                                    : 'Activar voz',
                                              ),
                                            ],
                                          ),
                                        ),
                                        PopupMenuItem(
                                          value: 'test_tts',
                                          child: const Row(
                                            children: [
                                              Icon(Icons.volume_up, color: Colors.blue),
                                              SizedBox(width: 8),
                                              Text('Probar voz (solo web)'),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        _formatTime(),
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: context.isTv
                                              ? context.sp(2.5)
                                              : context.sp(3.0),
                                          fontWeight: FontWeight.w900,
                                          fontFamily: 'monospace',
                                        ),
                                      ),
                                      Text(
                                        _formatDate(),
                                        style: TextStyle(
                                          color: const Color(0xFF555555),
                                          fontSize: context.isTv
                                              ? context.sp(1.3)
                                              : context.sp(1.6),
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        // ─── CUERPO PRINCIPAL (Adaptable a Orientación y Vitrina) ───
                        Expanded(
                          child: isLandscape
                              ? _buildLandscapeLayout(
                                  currentTicket,
                                  ledPrimary,
                                  ledSecondary,
                                  showVitrina: showVitrina,
                                  showClient: sysConfig.features.showClientOnLed,
                                  showMostrador: sysConfig.features.showMostradorOnLed,
                                  mostrador: activeMostrador,
                                )
                              : _buildPortraitLayout(
                                  currentTicket,
                                  ledPrimary,
                                  ledSecondary,
                                  showVitrina: showVitrina,
                                  showClient: sysConfig.features.showClientOnLed,
                                  showMostrador: sysConfig.features.showMostradorOnLed,
                                  mostrador: activeMostrador,
                                ),
                        ),

                        // ─── BARRA INFERIOR (Footer informativo) ───
                        Container(
                          height: context.hp(4),
                          color: const Color(0xFF0A0A0A),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Container(
                                  height: 1,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        Colors.transparent,
                                        ledPrimary,
                                        Colors.transparent,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                                child: Text(
                                  '2026 — ${sysConfig.appTitle}',
                                  style: TextStyle(
                                    color: const Color(0xFF444444),
                                    fontSize: context.isTv
                                        ? context.sp(0.8)
                                        : context.sp(1.1),
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 2.0,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Container(
                                  height: 1,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        Colors.transparent,
                                        ledPrimary,
                                        Colors.transparent,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    top: _antiScreenSaverPos,
                    left: _antiScreenSaverPos,
                    child: const Opacity(
                      opacity: 0.01,
                      child: SizedBox(width: 1, height: 1),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      }, // builder
    ); // ValueListenableBuilder
  }

  /// Pantalla de selecci\u00f3n de \u00e1rea para el visor LED
  Widget _buildAreaSelection(List<dynamic> areas, bool isLandscape) {
    if (areas.length == 1) {
      // Si solo hay un \u00e1rea, la seleccionamos autom\u00e1ticamente en el siguiente frame
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _selectedAreaId == null) {
          setState(() {
            _selectedAreaId = areas.first['id'];
            _lastKnownTicket = areas.first['currentTicket'] ?? 0;
          });
        }
      });
      return const Scaffold(
        backgroundColor: Color(0xFF080808),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFFD32F2F)),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF080808),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'SELECCIONE EL ÁREA',
              style: TextStyle(
                color: Color(0xFFD32F2F),
                fontSize: 28,
                fontWeight: FontWeight.w900,
                letterSpacing: 4,
              ),
            ),
            const SizedBox(height: 40),
            Wrap(
              spacing: 24,
              runSpacing: 24,
              alignment: WrapAlignment.center,
              children: areas.map((area) {
                return InkWell(
                  onTap: () {
                    setState(() {
                      _selectedAreaId = area['id'];
                      _lastKnownTicket = area['currentTicket'] ?? 0;
                    });
                  },
                  child: Container(
                    width: isLandscape ? 280 : 220,
                    height: 160,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A0000),
                      border: Border.all(
                        color: const Color(0xFFD32F2F),
                        width: 2,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [
                        BoxShadow(color: Color(0xFFD32F2F), blurRadius: 12),
                      ],
                    ),
                    child: Center(
                      child: Text(
                        area['nombre'].toString().toUpperCase(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  String? _getActiveMostrador() {
    if (_selectedAreaId == null) return null;
    final historial = widget.queueManager.historialLlamadosNotifier.value;
    for (final h in historial) {
      if (h is Map && h['areaId'] == _selectedAreaId && h['mostrador'] != null) {
        final m = h['mostrador'].toString().trim();
        if (m.isNotEmpty) return m;
      }
    }
    return null;
  }

  // Layout Horizontal (Televisores): 3 Columnas (o central si vitrina está desactivada)
  Widget _buildLandscapeLayout(
    int currentTicket,
    Color ledPrimary,
    Color ledSecondary, {
    bool showVitrina = true,
    bool showClient = true,
    bool showMostrador = true,
    String? mostrador,
  }) {
    return Row(
      children: [
        if (showVitrina) ...[
          // 1. Carrusel Izquierdo (30%) — Productos del carrusel A
          Expanded(
            flex: 3,
            child: ValueListenableBuilder<List<ProductoCarrusel>>(
              valueListenable: VitrinaController.instance.productosNotifier,
              builder: (context, productos, _) {
                final productosA = productos
                    .where(
                      (p) => p.areaId == _selectedAreaId && p.carrusel == 'A',
                    )
                    .toList();
                return CarouselPanel(
                  productos: productosA,
                  offsetSeconds: 0,
                  side: 'left',
                  ledPrimary: ledPrimary,
                  ledSecondary: ledSecondary,
                );
              },
            ),
          ),

          // Divisor Vertical Izquierdo
          Container(
            width: 2,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.transparent,
                  ledPrimary.withValues(alpha: 0.35),
                  Colors.transparent,
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
        ],

        // 2. Columna Central (40% o 100% si no hay vitrina): Turno Actual Gigante
        Expanded(
          flex: 4,
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFF0A0A0A),
                  Color(0xFF140000),
                  Color(0xFF0A0A0A),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(width: 60, height: 3, color: ledPrimary),
                    const SizedBox(width: 20),
                    Text(
                      'TURNO ACTUAL',
                      style: TextStyle(
                        color: ledSecondary,
                        fontSize: context.isTv
                            ? context.sp(4.5)
                            : context.sp(5.0),
                        fontWeight: FontWeight.w900,
                        letterSpacing: 8.0,
                        shadows: [Shadow(color: ledSecondary, blurRadius: 30)],
                      ),
                    ),
                    const SizedBox(width: 20),
                    Container(width: 60, height: 3, color: ledPrimary),
                  ],
                ),
                SizedBox(height: context.hp(4.0)),

                ScaleTransition(
                  scale: _scaleAnimation,
                  child: Container(
                    width: context.isTv ? context.wp(28) : context.wp(34),
                    height: context.isTv ? context.hp(38) : context.hp(34),
                    decoration: BoxDecoration(
                      color: ledPrimary.withValues(alpha: 0.08),
                      border: Border.all(color: ledPrimary, width: 3.5),
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: ledPrimary,
                          blurRadius: 55,
                          spreadRadius: 3,
                        ),
                      ],
                    ),
                    child: Center(
                      child: Text(
                        widget.queueManager.formatTicket(currentTicket),
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: context.isTv
                              ? context.sp(30.0)
                              : context.sp(34.0),
                          fontWeight: FontWeight.w900,
                          fontFamily: 'monospace',
                          shadows: [Shadow(color: ledPrimary, blurRadius: 40)],
                        ),
                      ),
                    ),
                  ),
                ),
                if (showMostrador && mostrador != null && mostrador.isNotEmpty) ...[
                  SizedBox(height: context.hp(2.5)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                    decoration: BoxDecoration(
                      color: ledSecondary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: ledSecondary.withValues(alpha: 0.6), width: 1.5),
                    ),
                    child: Text(
                      mostrador.toUpperCase(),
                      style: TextStyle(
                        color: ledSecondary,
                        fontSize: context.isTv ? context.sp(3.0) : context.sp(3.4),
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2.0,
                      ),
                    ),
                  ),
                ],
                if (showClient) ...[
                  SizedBox(height: context.hp(3.0)),
                  Container(
                    width: context.isTv ? context.wp(28) : context.wp(34),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 16,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white10,
                      border: Border.all(color: Colors.white24, width: 2.0),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      children: [
                        Text(
                          'CLIENTE / CÉDULA',
                          style: TextStyle(
                            color: const Color(0xFF888888),
                            fontSize: context.sp(2.0),
                            fontWeight: FontWeight.bold,
                            letterSpacing: 3.0,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _maskCedula(
                            widget.queueManager.getIdCardForTicket(currentTicket),
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: const Color(0xFFD8D8D8),
                            fontSize: context.isTv
                                ? context.sp(4.0)
                                : context.sp(4.6),
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),

        if (showVitrina) ...[
          // Divisor Vertical Derecho
          Container(
            width: 2,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.transparent,
                  ledPrimary.withValues(alpha: 0.35),
                  Colors.transparent,
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),

          // 3. Carrusel Derecho (30%) — Productos del carrusel B
          Expanded(
            flex: 3,
            child: ValueListenableBuilder<List<ProductoCarrusel>>(
              valueListenable: VitrinaController.instance.productosNotifier,
              builder: (context, productos, _) {
                final productosB = productos
                    .where(
                      (p) => p.areaId == _selectedAreaId && p.carrusel == 'B',
                    )
                    .toList();
                return CarouselPanel(
                  productos: productosB,
                  offsetSeconds: 2.75,
                  side: 'right',
                  ledPrimary: ledPrimary,
                  ledSecondary: ledSecondary,
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  // Layout Vertical (Celulares): 1 Columna
  Widget _buildPortraitLayout(
    int currentTicket,
    Color ledPrimary,
    Color ledSecondary, {
    bool showVitrina = true,
    bool showClient = true,
    bool showMostrador = true,
    String? mostrador,
  }) {
    return Column(
      children: [
        Expanded(
          flex: 5,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFF0A0A0A),
                  Color(0xFF140000),
                  Color(0xFF0A0A0A),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'TURNO ACTUAL',
                  style: TextStyle(
                    color: ledSecondary,
                    fontSize: context.sp(3.2),
                    fontWeight: FontWeight.w900,
                    letterSpacing: 4.5,
                  ),
                ),
                const SizedBox(height: 16),
                ScaleTransition(
                  scale: _scaleAnimation,
                  child: Container(
                    width: context.wp(46),
                    height: context.hp(20),
                    decoration: BoxDecoration(
                      color: ledPrimary.withValues(alpha: 0.08),
                      border: Border.all(color: ledPrimary, width: 3),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [BoxShadow(color: ledPrimary, blurRadius: 35)],
                    ),
                    child: Center(
                      child: Text(
                        widget.queueManager.formatTicket(currentTicket),
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: context.sp(10.0),
                          fontWeight: FontWeight.w900,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ),
                ),
                if (showMostrador && mostrador != null && mostrador.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    mostrador.toUpperCase(),
                    style: TextStyle(
                      color: ledSecondary,
                      fontSize: context.sp(2.8),
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
                if (showClient) ...[
                  const SizedBox(height: 14),
                  Text(
                    _maskCedula(
                      widget.queueManager.getIdCardForTicket(currentTicket),
                    ),
                    style: TextStyle(
                      color: const Color(0xFFD8D8D8),
                      fontSize: context.sp(3.2),
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (showVitrina) ...[
          Container(height: 2, color: ledPrimary.withValues(alpha: 0.35)),
          Expanded(
            flex: 4,
            child: ValueListenableBuilder<List<ProductoCarrusel>>(
              valueListenable: VitrinaController.instance.productosNotifier,
              builder: (context, productos, _) {
                final productosA = productos
                    .where(
                      (p) => p.areaId == _selectedAreaId && p.carrusel == 'A',
                    )
                    .toList();
                return CarouselPanel(
                  productos: productosA,
                  offsetSeconds: 0,
                  side: 'left',
                  ledPrimary: ledPrimary,
                  ledSecondary: ledSecondary,
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

// Widget de Carrusel de Promociones responsivo y estilizado
// Ahora consume List<ProductoCarrusel> en lugar de List<Offer> hardcodeado.
class CarouselPanel extends StatefulWidget {
  final List<ProductoCarrusel> productos;
  final double offsetSeconds;
  final String side;
  final Color ledPrimary;
  final Color ledSecondary;

  const CarouselPanel({
    super.key,
    required this.productos,
    required this.offsetSeconds,
    required this.side,
    required this.ledPrimary,
    required this.ledSecondary,
  });

  @override
  State<CarouselPanel> createState() => _CarouselPanelState();
}

class _CarouselPanelState extends State<CarouselPanel>
    with SingleTickerProviderStateMixin {
  int _currentIndex = 0;
  bool _isFading = false;
  Timer? _timer;
  late final AnimationController _progressController;

  @override
  void initState() {
    super.initState();

    // Animación de barra de progreso (5.5 segundos)
    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5500),
    );

    // Arranca el carrusel con desfase opcional para evitar sincronía idéntica
    Future.delayed(
      Duration(milliseconds: (widget.offsetSeconds * 1000).toInt()),
      () {
        if (mounted) {
          _startTimer();
        }
      },
    );
  }

  @override
  void didUpdateWidget(covariant CarouselPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Si cambian los productos, resetear índice para evitar out-of-bounds
    if (widget.productos.length != oldWidget.productos.length) {
      if (_currentIndex >= widget.productos.length) {
        _currentIndex = 0;
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _progressController.dispose();
    super.dispose();
  }

  void _startTimer() {
    _progressController.forward(from: 0.0);
    _timer = Timer.periodic(const Duration(milliseconds: 5500), (timer) {
      if (mounted && widget.productos.isNotEmpty) {
        setState(() {
          _isFading = true;
        });

        Future.delayed(const Duration(milliseconds: 400), () {
          if (mounted) {
            setState(() {
              _currentIndex = (_currentIndex + 1) % widget.productos.length;
              _isFading = false;
            });
            _progressController.forward(from: 0.0);
          }
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.productos.isEmpty) return const SizedBox.shrink();

    // Protección contra índice fuera de rango durante transiciones
    final int safeIndex = _currentIndex < widget.productos.length
        ? _currentIndex
        : 0;
    final ProductoCarrusel producto = widget.productos[safeIndex];

    return LayoutBuilder(
      builder: (context, constraints) {
        final double width = constraints.maxWidth;
        final double height = constraints.maxHeight;

        return Stack(
          children: [
            // 1. Imagen de fondo del producto con CachedNetworkImage y efecto Fade
            AnimatedOpacity(
              opacity: _isFading ? 0.0 : 1.0,
              duration: const Duration(milliseconds: 400),
              child: CachedNetworkImage(
                imageUrl: producto.imagenUrl,
                width: width,
                height: height,
                fit: BoxFit.cover,
                // Mejor calidad de imagen
                filterQuality: FilterQuality.high, // Mejor calidad de filtrado
                fadeInDuration: const Duration(
                  milliseconds: 300,
                ), // Suavizar transición
                fadeInCurve: Curves.easeIn,
                // Placeholder sutil mientras se carga del caché
                placeholder: (context, url) => Container(
                  color: const Color(0xFF111111),
                  child: Center(
                    child: SizedBox(
                      width: 30,
                      height: 30,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: widget.ledPrimary,
                      ),
                    ),
                  ),
                ),
                errorWidget: (context, url, error) => Container(
                  color: const Color(0xFF111111),
                  child: Center(
                    child: Icon(
                      Icons.image_not_supported_rounded,
                      color: widget.ledPrimary,
                      size: 48,
                    ),
                  ),
                ),
              ),
            ),

            // 2. Degradado sutil para mejorar legibilidad del texto (reducido al mínimo)
            Container(
              width: width,
              height: height,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(
                      alpha: 0.3,
                    ), // Reducido de 0.85 a 0.3
                  ],
                  begin: Alignment.center,
                  end: Alignment.bottomCenter,
                  stops: [0.7, 1.0], // Solo afecta el 30% inferior
                ),
              ),
            ),

            // 3. Tag Pill en la esquina superior
            Positioned(
              top: 16,
              left: widget.side == 'left' ? 16 : null,
              right: widget.side == 'right' ? 16 : null,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18, // Aumentado de 14
                  vertical: 8, // Aumentado de 6
                ),
                decoration: BoxDecoration(
                  color: widget.ledPrimary,
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: [
                    BoxShadow(
                      color: widget.ledPrimary.withValues(alpha: 0.4),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Text(
                  producto.tag.toUpperCase(),
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: context.isTv
                        ? context.sp(2.4)
                        : context.sp(2.8), // Aumentado MÁS significativamente
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2.5, // Aumentado más
                  ),
                ),
              ),
            ),

            // 4. Contenido en el pie del carrusel
            Positioned(
              bottom: 12,
              left: 16,
              right: 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Tag Pill con icono
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14, // Aumentado de 10
                      vertical: 6, // Aumentado de 4
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white10,
                      border: Border.all(color: Colors.white24, width: 1.0),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.star_rounded,
                          size: 16, // Aumentado de 12
                          color: widget.ledSecondary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          producto.tag,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: context.isTv
                                ? context.sp(1.8) // Aumentado de 1.2
                                : context.sp(2.2), // Aumentado de 1.5
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Título del producto
                  Text(
                    producto.nombre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: context.isTv
                          ? context.sp(3.6) // Aumentado de 2.8
                          : context.sp(4.2), // Aumentado de 3.4
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 6), // Aumentado
                  // Descripción corta
                  Text(
                    producto.descripcion,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: context.isTv
                          ? context.sp(2.4) // Aumentado de 1.8
                          : context.sp(2.8), // Aumentado de 2.2
                      height: 1.6, // Aumentado
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Caja de precio dorada
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18, // Aumentado de 14
                      vertical: 8, // Aumentado de 6
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white12, width: 1.0),
                    ),
                    child: Text(
                      producto.precio,
                      style: TextStyle(
                        color: widget.ledSecondary,
                        fontSize: context.isTv
                            ? context.sp(3.2) // Aumentado de 2.4
                            : context.sp(3.8), // Aumentado de 3.0
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Dots indicadores
                  Row(
                    children: List.generate(widget.productos.length, (idx) {
                      final bool isSelected = idx == safeIndex;
                      return Container(
                        width: isSelected ? 18 : 6,
                        height: 6,
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? widget.ledPrimary
                              : Colors.white24,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),

            // 5. Barra de progreso animada inferior
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: 3,
              child: AnimatedBuilder(
                animation: _progressController,
                builder: (context, child) {
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: _progressController.value,
                      child: Container(color: widget.ledPrimary),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
