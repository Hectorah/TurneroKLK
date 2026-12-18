import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../../../core/models/system_config.dart';
import '../../../core/services/queue_manager.dart';
import '../../../core/services/role_service.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common/common_widgets.dart';
import '../../../widgets/custom_numeric_keyboard.dart';
import '../../../widgets/dynamic_store_logo.dart';
import '../../../widgets/ticket_dialog.dart';
import '../../role_selection/presentation/role_selection_screen.dart';

/// Pantalla de Kiosco de Autoservicio para el cliente.
/// Incluye cabecera corporativa con reloj en vivo, guía paso a paso ("CÓMO FUNCIONA")
/// a la izquierda en pantallas amplias (o compacta en móvil vertical),
/// ingreso táctil de cédula y botón opcional parametrizable de turno rápido.
class KioskScreen extends StatefulWidget {
  final RoleService roleService;
  final QueueManager queueManager;

  const KioskScreen({
    super.key,
    required this.roleService,
    required this.queueManager,
  });

  @override
  State<KioskScreen> createState() => _KioskScreenState();
}

class _KioskScreenState extends State<KioskScreen> {
  String _idNumber = '';
  String? _selectedAreaId;
  bool _isValidating = false;
  bool _ticketIssuedRecently = false;
  bool _isDialogOpen = false;
  bool _isIdleCarouselActive = false;

  // Temporizador de inactividad para convertir el Kiosco en carrusel publicitario
  Timer? _idleTimer;
  String _lastIdleSignature = '';

  // Reloj en vivo para el encabezado del módulo de autoservicio
  late DateTime _now;
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    _clockTimer?.cancel();
    super.dispose();
  }

  List<String> _resolveIdleMediaUrls(
    SystemConfig sysConfig,
    List<dynamic> secciones,
  ) {
    if (secciones.isEmpty) return const [];
    final String targetId = sysConfig.kioskIdleSectionId.trim();
    if (targetId.isNotEmpty) {
      for (final raw in secciones) {
        if (raw is Map && raw['id']?.toString() == targetId) {
          final imgs = (raw['imagenes'] as List<dynamic>? ?? [])
              .map((e) => e.toString())
              .where((u) => u.trim().isNotEmpty)
              .toList();
          if (imgs.isNotEmpty) return imgs;
        }
      }
    }

    final List<String> all = [];
    for (final raw in secciones) {
      if (raw is Map) {
        final imgs = raw['imagenes'] as List<dynamic>? ?? [];
        for (final item in imgs) {
          final url = item.toString().trim();
          if (url.isNotEmpty) all.add(url);
        }
      }
    }
    return all;
  }

  String _resolveMediaUrl(String url) {
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return url;
    }
    String baseUrl = widget.queueManager.webSocketService.getServerIp();
    if (!baseUrl.startsWith('http')) {
      baseUrl = 'http://$baseUrl';
    }
    return '$baseUrl$url';
  }

  void _syncIdleTimer({
    required bool canActivate,
    required int idleSeconds,
    required bool hasMedia,
  }) {
    final String sig = '$canActivate|$idleSeconds|$hasMedia|$_isIdleCarouselActive';
    if (sig == _lastIdleSignature) return;
    _lastIdleSignature = sig;

    if (!canActivate || !hasMedia) {
      _idleTimer?.cancel();
      if (_isIdleCarouselActive) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _isIdleCarouselActive) {
            setState(() => _isIdleCarouselActive = false);
          }
        });
      }
      return;
    }

    if (!_isIdleCarouselActive) {
      _restartIdleTimer(idleSeconds);
    }
  }

  void _restartIdleTimer(int idleSeconds) {
    _idleTimer?.cancel();
    _idleTimer = Timer(Duration(seconds: idleSeconds.clamp(10, 1800)), () {
      if (!mounted) return;
      final sysConfig = widget.queueManager.systemConfigNotifier.value;
      final isPaused = widget.queueManager.pausadoNotifier.value;
      final secciones = widget.queueManager.publicidadSeccionesNotifier.value;
      final media = _resolveIdleMediaUrls(sysConfig, secciones);
      if (sysConfig.kioskIdleEnabled &&
          !isPaused &&
          !_isValidating &&
          !_isDialogOpen &&
          media.isNotEmpty) {
        setState(() => _isIdleCarouselActive = true);
      }
    });
  }

  void _onUserInteraction(SystemConfig sysConfig, bool canActivate, bool hasMedia) {
    if (!canActivate || !hasMedia || _isIdleCarouselActive) return;
    _restartIdleTimer(sysConfig.kioskIdleSeconds);
  }

  void _exitIdleCarousel(SystemConfig sysConfig, bool canActivate, bool hasMedia) {
    HapticFeedback.selectionClick();
    setState(() {
      _isIdleCarouselActive = false;
      _idNumber = '';
      _ticketIssuedRecently = false;
    });
    _lastIdleSignature = '';
    if (canActivate && hasMedia) {
      _restartIdleTimer(sysConfig.kioskIdleSeconds);
    }
  }

  String _formatClock(DateTime dt) {
    final int hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final String minute = dt.minute.toString().padLeft(2, '0');
    final String period = dt.hour >= 12 ? 'PM' : 'AM';
    return '$hour12:$minute $period';
  }

  /// Maneja las pulsaciones del teclado (Límite físico estricto de 8 dígitos).
  void _onKeyPress(String digit) {
    if (_idNumber.length < 8 && !_isValidating) {
      setState(() {
        _idNumber += digit;
        _ticketIssuedRecently = false;
      });
      HapticFeedback.lightImpact();
    }
  }

  /// Borra el último dígito ingresado.
  void _onDelete() {
    if (_idNumber.isNotEmpty && !_isValidating) {
      setState(() {
        _idNumber = _idNumber.substring(0, _idNumber.length - 1);
      });
      HapticFeedback.mediumImpact();
    }
  }

  /// Procesa la confirmación del número de cédula (Mínimo 1 y Máximo 8 dígitos).
  Future<void> _onConfirm() async {
    if (_isValidating) return;
    if (_idNumber.isEmpty || _idNumber.length > 8) {
      HapticFeedback.vibrate();
      if (mounted) {
        AppSnackBar.show(
          context,
          message: 'Cédula no válida. Ingrese entre 1 y 8 dígitos.',
          type: AppFeedbackType.error,
        );
      }
      return;
    }

    HapticFeedback.mediumImpact();
    if (_selectedAreaId == null) return;

    String customerName = '';
    final currentArea = widget.queueManager.getArea(_selectedAreaId!);
    final bool areaApiEnabled = (currentArea?['apiEnabled'] as bool?) ?? false;
    final String areaApiUrl = (currentArea?['apiUrl'] as String?) ?? '';

    if (areaApiEnabled && areaApiUrl.isNotEmpty) {
      setState(() => _isValidating = true);
      try {
        final response = await http
            .get(Uri.parse('$areaApiUrl$_idNumber'))
            .timeout(const Duration(seconds: 4));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          customerName = data['nombre'] ??
              data['name'] ??
              data['cliente'] ??
              data['razon_social'] ??
              '';
        }
      } catch (e) {
        debugPrint('Error en validación API: $e');
      } finally {
        if (mounted) {
          setState(() => _isValidating = false);
        }
      }
    }

    final sysConfig = widget.queueManager.systemConfigNotifier.value;
    if (customerName.isEmpty && sysConfig.features.dbEnabled) {
      if (mounted) setState(() => _isValidating = true);
      try {
        final dbCliente =
            await widget.queueManager.buscarClienteBackend(_idNumber);
        if (dbCliente != null && dbCliente['nombre'] != null) {
          customerName = dbCliente['nombre'].toString();
        }
      } finally {
        if (mounted) setState(() => _isValidating = false);
      }
    }

    final int newTicketNumber = widget.queueManager.issueNewTicket(
      _selectedAreaId!,
      cedula: _idNumber,
      nombre: customerName.isEmpty ? null : customerName,
      rapido: false,
    );

    final displayIdCard =
        customerName.isNotEmpty ? '$_idNumber - $customerName' : _idNumber;
    widget.queueManager
        .setTicketIdCard(_selectedAreaId!, newTicketNumber, displayIdCard);

    if (mounted) {
      setState(() {
        _ticketIssuedRecently = true;
        _isDialogOpen = true;
      });
      _idleTimer?.cancel();
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) {
          return TicketDialog(
            ticketNumber: newTicketNumber,
            idCard: displayIdCard,
          );
        },
      ).then((_) {
        if (mounted) {
          setState(() {
            _idNumber = '';
            _selectedAreaId = null;
            _ticketIssuedRecently = false;
            _isDialogOpen = false;
          });
          _lastIdleSignature = '';
        }
      });
    }
  }

  /// Emite un turno rápido sin solicitar cédula.
  void _onQuickTicket() {
    if (_selectedAreaId == null || _isValidating) return;
    HapticFeedback.mediumImpact();

    final int newTicketNumber = widget.queueManager.issueNewTicket(
      _selectedAreaId!,
      rapido: true,
    );

    if (mounted) {
      setState(() {
        _ticketIssuedRecently = true;
        _isDialogOpen = true;
      });
      _idleTimer?.cancel();
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) {
          return TicketDialog(
            ticketNumber: newTicketNumber,
            idCard: 'TURNO RÁPIDO',
          );
        },
      ).then((_) {
        if (mounted) {
          setState(() {
            _idNumber = '';
            _selectedAreaId = null;
            _ticketIssuedRecently = false;
            _isDialogOpen = false;
          });
          _lastIdleSignature = '';
        }
      });
    }
  }

  void _resetDeviceRole() async {
    HapticFeedback.heavyImpact();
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

  String _formatIdNumber(String raw) {
    if (raw.isEmpty) return '';
    final buffer = StringBuffer();
    for (int i = 0; i < raw.length; i++) {
      if (i > 0 && (raw.length - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(raw[i]);
    }
    return buffer.toString();
  }

  /// Calcula el índice de paso actual (0, 1 o 2) para resaltar en el tutorial.
  int _resolveCurrentStepIndex(bool requireCedula) {
    if (_ticketIssuedRecently) return 2;
    if (!requireCedula) return 0;
    if (_selectedAreaId == null || _idNumber.isEmpty) return 0;
    return 1;
  }

  List<_KioskStep> _buildSteps(bool requireCedula, bool needsAreaStep) {
    if (!requireCedula) {
      return const [
        _KioskStep(
          icon: Icons.confirmation_number_outlined,
          title: '1. Tomar Turno',
          description: 'Presione el botón para obtener su tiquete de atención.',
        ),
        _KioskStep(
          icon: Icons.volume_up_outlined,
          title: '2. Esperar ser llamado',
          description: 'Atento a las pantallas para su atención.',
        ),
      ];
    }

    if (needsAreaStep) {
      return const [
        _KioskStep(
          icon: Icons.storefront_outlined,
          title: '1. Elegir Área',
          description: 'Seleccione el servicio o departamento que desea.',
        ),
        _KioskStep(
          icon: Icons.badge_outlined,
          title: '2. Ingresar Cédula',
          description: 'Digite su número de documento en el teclado numérico.',
        ),
        _KioskStep(
          icon: Icons.volume_up_outlined,
          title: '3. Esperar ser llamado',
          description: 'Atento a las pantallas para su atención.',
        ),
      ];
    }

    return const [
      _KioskStep(
        icon: Icons.badge_outlined,
        title: '1. Ingresar Cédula',
        description: 'Digite su número de documento en el teclado numérico.',
      ),
      _KioskStep(
        icon: Icons.confirmation_number_outlined,
        title: '2. Tomar Turno',
        description: 'Presione Confirmar (✓) para obtener su tiquete.',
      ),
      _KioskStep(
        icon: Icons.volume_up_outlined,
        title: '3. Esperar ser llamado',
        description: 'Atento a las pantallas para su atención.',
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final Color primary = Theme.of(context).colorScheme.primary;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: ValueListenableBuilder<SystemConfig>(
        valueListenable: widget.queueManager.systemConfigNotifier,
        builder: (context, sysConfig, _) {
          return ValueListenableBuilder<bool>(
            valueListenable: widget.queueManager.pausadoNotifier,
            builder: (context, isPaused, _) {
              return ValueListenableBuilder<List<dynamic>>(
                valueListenable: widget.queueManager.areasNotifier,
                builder: (context, areas, _) {
                  return ValueListenableBuilder<List<dynamic>>(
                    valueListenable: widget.queueManager.publicidadSeccionesNotifier,
                    builder: (context, secciones, _) {
                      // Auto-selección cuando existe exactamente 1 área
                      if (areas.length == 1 && _selectedAreaId == null) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted && _selectedAreaId == null) {
                            setState(() => _selectedAreaId = areas.first['id']);
                          }
                        });
                      }

                      bool isEnabled = !isPaused;
                      if (isEnabled && _selectedAreaId != null) {
                        final selectedArea = areas.firstWhere(
                          (a) => a['id'] == _selectedAreaId,
                          orElse: () => <String, dynamic>{},
                        );
                        isEnabled =
                            (selectedArea['kioskEnabled'] as bool?) ?? true;
                      }

                      final List<String> idleMediaUrls =
                          _resolveIdleMediaUrls(sysConfig, secciones);
                      final bool canActivateIdle = sysConfig.kioskIdleEnabled &&
                          isEnabled &&
                          !_isValidating &&
                          !_isDialogOpen;

                      _syncIdleTimer(
                        canActivate: canActivateIdle,
                        idleSeconds: sysConfig.kioskIdleSeconds,
                        hasMedia: idleMediaUrls.isNotEmpty,
                      );

                      return PopScope(
                        canPop: false,
                        onPopInvokedWithResult: (didPop, _) {
                          if (didPop) return;
                          if (_isIdleCarouselActive) {
                            _exitIdleCarousel(
                              sysConfig,
                              canActivateIdle,
                              idleMediaUrls.isNotEmpty,
                            );
                            return;
                          }
                          if (_selectedAreaId != null && areas.length > 1) {
                            setState(() {
                              _selectedAreaId = null;
                              _idNumber = '';
                            });
                            return;
                          }
                          _resetDeviceRole();
                        },
                        child: Listener(
                          onPointerDown: (_) => _onUserInteraction(
                            sysConfig,
                            canActivateIdle,
                            idleMediaUrls.isNotEmpty,
                          ),
                          onPointerMove: (_) => _onUserInteraction(
                            sysConfig,
                            canActivateIdle,
                            idleMediaUrls.isNotEmpty,
                          ),
                          child: Scaffold(
                            backgroundColor: AppColors.background,
                            resizeToAvoidBottomInset: false,
                            body: _isIdleCarouselActive &&
                                    idleMediaUrls.isNotEmpty
                                ? _buildIdleCarouselOverlay(
                                    context,
                                    sysConfig,
                                    idleMediaUrls,
                                    primary,
                                    canActivateIdle,
                                  )
                                : Column(
                                    children: [
                                      _buildTopHeader(
                                        context,
                                        sysConfig,
                                        primary,
                                      ),
                                      Expanded(
                                        child: SafeArea(
                                          top: false,
                                          child: !isEnabled
                                              ? _buildDisabledState(
                                                  context,
                                                  primary,
                                                  isPaused,
                                                )
                                              : _buildMainContent(
                                                  context,
                                                  sysConfig,
                                                  areas,
                                                  primary,
                                                ),
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      );
                    },
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  /// Cabecera corporativa sólida parametrizable con reloj en vivo y salida oculta.
  Widget _buildTopHeader(
    BuildContext context,
    SystemConfig sysConfig,
    Color primary,
  ) {
    final double width = MediaQuery.sizeOf(context).width;
    final bool showModuleLabel = width >= 620;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: primary,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: width >= 780 ? AppSpacing.lg : AppSpacing.md,
            vertical: 12,
          ),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onLongPress: _resetDeviceRole,
                  behavior: HitTestBehavior.opaque,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const DynamicStoreLogo(
                          height: 34,
                          borderRadius: 6,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              sysConfig.appTitle.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.5,
                                height: 1.1,
                              ),
                            ),
                            Text(
                              'GESTOR DE TURNOS',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.0,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                showModuleLabel
                    ? 'MÓDULO DE AUTOSERVICIO  •  ${_formatClock(_now)}'
                    : _formatClock(_now),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.92),
                  fontSize: showModuleLabel ? 12.5 : 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMainContent(
    BuildContext context,
    SystemConfig sysConfig,
    List<dynamic> areas,
    Color primary,
  ) {
    final bool requireCedula = sysConfig.features.cedulaKiosk;
    final bool needsAreaStep = areas.length > 1 && _selectedAreaId == null;
    final List<_KioskStep> steps = _buildSteps(requireCedula, needsAreaStep);
    final int currentStep = _resolveCurrentStepIndex(requireCedula);

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isWide = constraints.maxWidth >= 780;

        if (isWide) {
          final double sideWidth =
              (constraints.maxWidth * 0.23).clamp(260.0, 340.0);
          final double outerPad =
              (constraints.maxWidth * 0.02).clamp(16.0, 32.0);
          final double targetHeight = (constraints.maxHeight - outerPad * 2)
              .clamp(560.0, double.infinity);

          return SingleChildScrollView(
            padding: EdgeInsets.all(outerPad),
            child: SizedBox(
              width: constraints.maxWidth - outerPad * 2,
              height: targetHeight,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: sideWidth,
                    child: _buildTutorialSidebar(
                      context,
                      primary,
                      steps,
                      currentStep,
                    ),
                  ),
                  SizedBox(width: outerPad),
                  Expanded(
                    child: _buildInteractiveCard(
                      context,
                      sysConfig,
                      areas,
                      primary,
                      isWide: true,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        // Diseño vertical / móvil compacto: tutorial compacto arriba + tarjeta principal abajo
        return SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildCompactTutorial(context, primary, steps, currentStep),
              const SizedBox(height: AppSpacing.sm),
              _buildInteractiveCard(
                context,
                sysConfig,
                areas,
                primary,
                isWide: false,
              ),
            ],
          ),
        );
      },
    );
  }

  /// Panel lateral izquierdo "CÓMO FUNCIONA" con guía visual paso a paso.
  Widget _buildTutorialSidebar(
    BuildContext context,
    Color primary,
    List<_KioskStep> steps,
    int currentStep,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: 14,
            ),
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(AppRadius.lg),
              ),
              border: Border(
                bottom: BorderSide(color: Color(0xFFE2E8F0)),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  'CÓMO FUNCIONA',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.lg,
              ),
              child: LayoutBuilder(
                builder: (context, stepConstraints) {
                  final double h = stepConstraints.maxHeight;
                  final double circleSize = (h * 0.09).clamp(40.0, 58.0);
                  final double iconSize = circleSize * 0.5;
                  final double titleSize = (h * 0.036).clamp(15.0, 21.0);
                  final double descSize = (h * 0.029).clamp(13.0, 17.5);
                  final double badgeSize = (h * 0.021).clamp(10.5, 13.0);

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: List.generate(steps.length, (index) {
                      final step = steps[index];
                      final bool isActive = index == currentStep;
                      final bool isDone = index < currentStep;
                      final bool isLast = index == steps.length - 1;

                      final Widget stepContent = Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Column(
                            children: [
                              Container(
                                width: circleSize,
                                height: circleSize,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isActive
                                      ? primary
                                      : isDone
                                          ? AppColors.successSoft
                                          : const Color(0xFFE2E8F0),
                                  boxShadow: isActive
                                      ? [
                                          BoxShadow(
                                            color:
                                                primary.withValues(alpha: 0.25),
                                            blurRadius: 0,
                                            spreadRadius: 5,
                                          ),
                                        ]
                                      : null,
                                ),
                                child: Icon(
                                  isDone ? Icons.check_rounded : step.icon,
                                  size: iconSize,
                                  color: isActive
                                      ? Colors.white
                                      : isDone
                                          ? AppColors.success
                                          : AppColors.textSecondary,
                                ),
                              ),
                              if (!isLast)
                                Expanded(
                                  child: Container(
                                    width: 2.5,
                                    margin: const EdgeInsets.symmetric(
                                      vertical: 8,
                                    ),
                                    color: isDone
                                        ? AppColors.success
                                            .withValues(alpha: 0.4)
                                        : AppColors.border,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                top: 4,
                                bottom: isLast ? 4 : AppSpacing.sm,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    step.title,
                                    style: TextStyle(
                                      fontSize: titleSize,
                                      fontWeight: isActive
                                          ? FontWeight.w800
                                          : FontWeight.w700,
                                      color: isActive
                                          ? AppColors.textPrimary
                                          : AppColors.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    step.description,
                                    style: TextStyle(
                                      fontSize: descSize,
                                      color: AppColors.textSecondary,
                                      height: 1.4,
                                    ),
                                  ),
                                  if (isActive) ...[
                                    const SizedBox(height: AppSpacing.sm),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: primary.withValues(alpha: 0.12),
                                        borderRadius:
                                            BorderRadius.circular(AppRadius.sm),
                                      ),
                                      child: Text(
                                        'PASO ACTUAL',
                                        style: TextStyle(
                                          fontSize: badgeSize,
                                          fontWeight: FontWeight.w800,
                                          color: primary,
                                          letterSpacing: 0.6,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      );

                      return isLast ? stepContent : Expanded(child: stepContent);
                    }),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Versión compacta del tutorial para teléfonos en orientación vertical.
  Widget _buildCompactTutorial(
    BuildContext context,
    Color primary,
    List<_KioskStep> steps,
    int currentStep,
  ) {
    final activeStep = steps[currentStep.clamp(0, steps.length - 1)];
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: primary,
              shape: BoxShape.circle,
            ),
            child: Icon(activeStep.icon, color: Colors.white, size: 18),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        activeStep.title,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'PASO ${currentStep + 1}/${steps.length}',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  activeStep.description,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Tarjeta principal derecha con selección de área o ingreso de cédula y acciones.
  Widget _buildInteractiveCard(
    BuildContext context,
    SystemConfig sysConfig,
    List<dynamic> areas,
    Color primary, {
    required bool isWide,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: EdgeInsets.symmetric(
        horizontal: isWide ? AppSpacing.xl : AppSpacing.md,
        vertical: isWide ? AppSpacing.lg : AppSpacing.md,
      ),
      child: _selectedAreaId == null
          ? _buildAreaSelection(context, areas, primary, isWide)
          : _buildIdInput(context, sysConfig, areas, primary, isWide),
    );
  }

  Widget _buildAreaSelection(
    BuildContext context,
    List<dynamic> areas,
    Color primary,
    bool isWide,
  ) {
    if (areas.isEmpty) {
      return const EmptyStateWidget(
        icon: Icons.category_outlined,
        title: 'Sin áreas disponibles',
        subtitle: 'Configura al menos un área en el Panel de Control.',
      );
    }

    if (areas.length == 1) {
      return const Center(child: CircularProgressIndicator());
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'Seleccione el Área',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: isWide ? 28 : 22,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          'Toque el departamento o servicio en el que desea solicitar turno',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: isWide ? 14 : 13,
            color: AppColors.textSecondary,
          ),
        ),
        SizedBox(height: isWide ? AppSpacing.lg : AppSpacing.md),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            alignment: WrapAlignment.center,
            children: areas.map((area) {
              return SizedBox(
                width: isWide ? 260 : double.infinity,
                height: isWide ? 116 : 84,
                child: Material(
                  color: primary,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  elevation: 0,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      setState(() => _selectedAreaId = area['id']);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.storefront_rounded,
                            color: Colors.white,
                            size: 26,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                area['nombre'].toString().toUpperCase(),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.4,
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
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildIdInput(
    BuildContext context,
    SystemConfig sysConfig,
    List<dynamic> areas,
    Color primary,
    bool isWide,
  ) {
    final bool requireCedula = sysConfig.features.cedulaKiosk;
    final bool allowQuickTurn = sysConfig.features.turnoRapido;
    final selectedArea = areas.firstWhere(
      (a) => a['id'] == _selectedAreaId,
      orElse: () => <String, dynamic>{},
    );
    final String areaName = selectedArea['nombre']?.toString() ?? '';

    return LayoutBuilder(
      builder: (context, cardConstraints) {
        final double contentMaxWidth = isWide
            ? (cardConstraints.maxWidth * 0.88).clamp(480.0, 960.0)
            : double.infinity;
        final bool isLargeScreen = cardConstraints.maxWidth >= 760;

        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (areas.length > 1) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _selectedAreaId = null;
                      _idNumber = '';
                      _ticketIssuedRecently = false;
                    });
                  },
                  icon: Icon(Icons.arrow_back_rounded, size: 18, color: primary),
                  label: Text(
                    areaName.isNotEmpty
                        ? 'Cambiar área (${areaName.toUpperCase()})'
                        : 'Volver a Áreas',
                    style:
                        TextStyle(color: primary, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],

            if (requireCedula) ...[
              Text(
                'Ingrese su Cédula',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: isLargeScreen
                      ? 34
                      : isWide
                          ? 28
                          : 23,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Por favor, digite su número de cédula en el teclado táctil para continuar',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: isLargeScreen
                      ? 16
                      : isWide
                          ? 14
                          : 12.5,
                  color: AppColors.textSecondary,
                ),
              ),
              SizedBox(height: isWide ? AppSpacing.lg : AppSpacing.sm),

              // Caja visual limpia con los 8 guiones o la cédula digitada (sin repetir etiqueta)
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: contentMaxWidth),
                child: Container(
                  width: double.infinity,
                  height: isLargeScreen
                      ? 78
                      : isWide
                          ? 68
                          : 60,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: 0.045),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: primary, width: 1.8),
                  ),
                  child: Center(
                    child: _isValidating
                        ? Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: primary,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Text(
                                'Validando...',
                                style: TextStyle(
                                  fontSize: isLargeScreen ? 22 : 18,
                                  fontWeight: FontWeight.w700,
                                  color: primary,
                                ),
                              ),
                            ],
                          )
                        : _idNumber.isEmpty
                            ? Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: List.generate(8, (idx) {
                                  return Container(
                                    width: isLargeScreen
                                        ? 26
                                        : isWide
                                            ? 20
                                            : 14,
                                    height: 3.6,
                                    margin: EdgeInsets.symmetric(
                                      horizontal: isLargeScreen ? 6 : 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: idx == 0
                                          ? primary
                                          : const Color(0xFFCBD5E1),
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  );
                                }),
                              )
                            : Text(
                                _formatIdNumber(_idNumber),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: isLargeScreen
                                      ? 36
                                      : isWide
                                          ? 30
                                          : 25,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.textPrimary,
                                  letterSpacing: 2.5,
                                  height: 1.1,
                                ),
                              ),
                  ),
                ),
              ),
              SizedBox(height: isWide ? AppSpacing.md : AppSpacing.sm),

              // Teclado numérico estilo bancario/kiosco (incluye botón Confirmar ✓)
              CustomNumericKeyboard(
                maxWidth: contentMaxWidth,
                onKeyPressed: _onKeyPress,
                onDeletePressed: _onDelete,
                onConfirmPressed: _onConfirm,
              ),

              // Botón parametrizable de Turno Rápido (por defecto desactivado)
              if (allowQuickTurn) ...[
                SizedBox(height: isWide ? AppSpacing.md : AppSpacing.sm),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: contentMaxWidth),
                  child: SizedBox(
                    width: double.infinity,
                    height: isLargeScreen ? 52 : 46,
                    child: OutlinedButton.icon(
                      onPressed: _isValidating ? null : _onQuickTicket,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: primary,
                        side: BorderSide(color: AppColors.border, width: 1.4),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(Icons.bolt_rounded, size: 20),
                      label: Text(
                        'TURNO RÁPIDO (SIN CÉDULA)',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: isLargeScreen ? 15 : 13.5,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ] else ...[
              Icon(
                Icons.confirmation_number_rounded,
                size: isWide ? 72 : 56,
                color: primary,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Presione el botón para obtener su turno',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: isWide ? 24 : 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: contentMaxWidth),
                child: SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton.icon(
                    onPressed: _onQuickTicket,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                    ),
                    icon: const Icon(Icons.confirmation_number_outlined, size: 24),
                    label: const Text(
                      'OBTENER TURNO',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ),
              ),
            ],

            const SizedBox(height: AppSpacing.sm),
            Text(
              'Sus datos serán utilizados únicamente para la gestión de turnos. Privacidad garantizada.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: AppColors.textMuted,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDisabledState(
    BuildContext context,
    Color primary,
    bool isPaused,
  ) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      color: AppColors.warningSoft,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isPaused
                          ? Icons.pause_circle_filled_rounded
                          : Icons.no_accounts_rounded,
                      size: 38,
                      color: AppColors.warning,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    isPaused ? 'SISTEMA EN PAUSA' : 'COLA SUSPENDIDA',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    isPaused
                        ? 'El sistema está temporalmente en pausa. Por favor espere un momento.'
                        : 'Disculpe las molestias. El mostrador ha deshabilitado la cola temporalmente.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  OutlinedButton.icon(
                    onPressed: _resetDeviceRole,
                    icon: Icon(
                      Icons.settings_backup_restore_rounded,
                      color: primary,
                    ),
                    label: Text(
                      'Reconfigurar Rol',
                      style: TextStyle(color: primary),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Carrusel de publicidad en pantalla completa tras inactividad del Kiosco.
  /// Reproduce imágenes y videos configurados; cualquier toque regresa al Kiosco.
  Widget _buildIdleCarouselOverlay(
    BuildContext context,
    SystemConfig sysConfig,
    List<String> idleMediaUrls,
    Color primary,
    bool canActivateIdle,
  ) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _exitIdleCarousel(
        sysConfig,
        canActivateIdle,
        idleMediaUrls.isNotEmpty,
      ),
      onLongPress: _resetDeviceRole,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ValueListenableBuilder<Map<String, dynamic>>(
            valueListenable: widget.queueManager.publicidadConfigNotifier,
            builder: (context, pubConfig, _) {
              final int tiempoSegundos =
                  (pubConfig['tiempoSegundos'] as num?)?.toInt() ?? 5;
              final String transicionTipo =
                  pubConfig['transicionTipo']?.toString() ?? 'fade';

              return MediaCarouselPlayer(
                mediaUrls: idleMediaUrls,
                resolveUrl: _resolveMediaUrl,
                tiempoSegundos: tiempoSegundos,
                transicionTipo: transicionTipo,
                showMuteButton: false,
                emptyMessage: 'Sin publicidad disponible.',
              );
            },
          ),
          // Degradado inferior para legibilidad garantizada sobre foto o video
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.fromLTRB(24, 48, 24, 28),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.65),
                    ],
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.95),
                        borderRadius: BorderRadius.circular(40),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.25),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.touch_app_rounded,
                            color: primary,
                            size: 28,
                          ),
                          const SizedBox(width: 12),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'TOCAR PANTALLA',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  color: primary,
                                  letterSpacing: 0.8,
                                ),
                              ),
                              Text(
                                'Toque aquí para tomar su turno',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KioskStep {
  final IconData icon;
  final String title;
  final String description;

  const _KioskStep({
    required this.icon,
    required this.title,
    required this.description,
  });
}
