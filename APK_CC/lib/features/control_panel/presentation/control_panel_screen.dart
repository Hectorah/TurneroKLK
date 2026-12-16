import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/models/system_config.dart';
import '../../../core/services/queue_manager.dart';
import '../../../core/services/role_service.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../theme/app_colors.dart';
import '../../role_selection/presentation/role_selection_screen.dart';
import 'areas_form_widget.dart';
import 'publicidad_form_widget.dart';
import 'system_config_form_widget.dart';
import 'vitrina_form_widget.dart';

/// Panel de Control unificado con identidad visual distintiva.
/// Conserva la línea visual original e integra mostradores, cola en vivo,
/// acciones de vendedor (rellamar, atender, saltar, pausar) y parametrización del sistema.
class ControlPanelScreen extends StatefulWidget {
  final RoleService roleService;
  final QueueManager queueManager;

  const ControlPanelScreen({
    super.key,
    required this.roleService,
    required this.queueManager,
  });

  @override
  State<ControlPanelScreen> createState() => _ControlPanelScreenState();
}

class _ControlPanelScreenState extends State<ControlPanelScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _manualTicketController = TextEditingController();
  late final TextEditingController _apiUrlController;
  late final AnimationController _btnAnimController;

  bool _isCalling = false;
  String _selectedAreaId = 'general';
  String? _selectedMostrador;

  static const Color _systemTeal = Color(0xFF0D9488);
  static const Color _systemSlate = Color(0xFF475569);
  static const Color _systemStone = Color(0xFFF5F5F4);
  Color get _primary => AppColors.primary;
  static const Color _systemEmerald = Color(0xFF10B981);
  static const Color _systemRose = Color(0xFFEC4899);
  static const Color _systemAmber = Color(0xFFF59E0B);

  @override
  void initState() {
    super.initState();

    _btnAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
      lowerBound: 0.95,
      upperBound: 1.0,
      value: 1.0,
    );

    _apiUrlController = TextEditingController(text: '');

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final areas = widget.queueManager.areasNotifier.value;
      if (areas.isNotEmpty) {
        final firstArea = areas.first;
        final firstId = firstArea['id'] as String;
        setState(() {
          _selectedAreaId = firstId;
          _selectedMostrador = widget.roleService.getSelectedMostrador(firstId);
        });
        _apiUrlController.text = (firstArea['apiUrl'] as String?) ?? '';
      }
    });

    widget.queueManager.areasNotifier.addListener(_syncAreaUrlListener);
    widget.queueManager.lastErrorNotifier.addListener(_showErrorListener);
  }

  void _syncAreaUrlListener() {
    if (!mounted) return;
    final area = widget.queueManager.getArea(_selectedAreaId);
    if (area != null) {
      final newUrl = (area['apiUrl'] as String?) ?? '';
      if (_apiUrlController.text != newUrl) {
        _apiUrlController.text = newUrl;
      }
    }
  }

  void _showErrorListener() {
    if (!mounted) return;
    final err = widget.queueManager.lastErrorNotifier.value;
    if (err != null && err.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err, style: const TextStyle(fontWeight: FontWeight.bold)),
          backgroundColor: const Color(0xFFD32F2F),
        ),
      );
      widget.queueManager.lastErrorNotifier.value = null;
    }
  }

  @override
  void dispose() {
    widget.queueManager.areasNotifier.removeListener(_syncAreaUrlListener);
    widget.queueManager.lastErrorNotifier.removeListener(_showErrorListener);
    _manualTicketController.dispose();
    _apiUrlController.dispose();
    _btnAnimController.dispose();
    super.dispose();
  }

  String? _resolveMostradorToUse() {
    final areaMostradores =
        widget.queueManager.getMostradoresForArea(_selectedAreaId);
    final names = areaMostradores
        .map((m) => m['nombre']?.toString() ?? '')
        .where((n) => n.isNotEmpty)
        .toList();
    if (_selectedMostrador != null && names.contains(_selectedMostrador)) {
      return _selectedMostrador;
    }
    if (names.length == 1) {
      return names.first;
    }
    return null;
  }

  void _handleCallNext(BuildContext context, {String? ticketId}) {
    if (_isCalling) return;
    final sysConfig = widget.queueManager.systemConfigNotifier.value;
    final areaMostradores =
        widget.queueManager.getMostradoresForArea(_selectedAreaId);
    final resolvedMostrador = _resolveMostradorToUse();

    if (sysConfig.features.mostradores &&
        areaMostradores.length > 1 &&
        (resolvedMostrador == null || resolvedMostrador.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Selecciona un mostrador de esta área antes de llamar el turno',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          backgroundColor: _systemAmber,
        ),
      );
      return;
    }

    setState(() => _isCalling = true);
    _btnAnimController.reverse();

    Future.delayed(const Duration(milliseconds: 150), () {
      _btnAnimController.forward();
      final bool advanced = widget.queueManager.callNextTicket(
        _selectedAreaId,
        mostrador: resolvedMostrador,
        ticketId: ticketId,
      );

      if (!mounted) return;
      setState(() => _isCalling = false);

      if (advanced) {
        HapticFeedback.mediumImpact();
      } else {
        HapticFeedback.vibrate();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'No hay más clientes en espera en la cola',
              style: TextStyle(
                fontSize: context.isTabletOrTv ? context.sp(1.6) : context.sp(2.8),
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
              textAlign: TextAlign.center,
            ),
            backgroundColor: const Color(0xFFD32F2F),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            margin: EdgeInsets.all(context.sp(2.0)),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    });
  }

  void _handleManualCall(BuildContext context) {
    final String val = _manualTicketController.text.trim();
    if (val.isEmpty) return;
    final int maxNum = widget.queueManager.maxTicketNumber;
    final int? ticketNum = int.tryParse(val);
    if (ticketNum == null || ticketNum < 0 || ticketNum > maxNum) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Ingrese un número de turno válido (1-$maxNum)'),
        ),
      );
      return;
    }

    widget.queueManager.setCurrentTicket(
      _selectedAreaId,
      ticketNum,
      mostrador: _resolveMostradorToUse(),
    );
    _manualTicketController.clear();
    FocusScope.of(context).unfocus();
    HapticFeedback.heavyImpact();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Turno forzado manualmente al número $ticketNum'),
        backgroundColor: AppColors.success,
      ),
    );
  }

  void _handleResetQueue(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext ctx) {
        return AlertDialog(
          title: const Text('Reiniciar Cola'),
          content: const Text(
            '¿Está seguro de que desea reiniciar la numeración de los turnos a cero?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('CANCELAR'),
            ),
            TextButton(
              onPressed: () {
                widget.queueManager.resetQueue();
                Navigator.pop(ctx);
                HapticFeedback.heavyImpact();
              },
              child: Text(
                'REINICIAR',
                style: TextStyle(color: AppColors.error),
              ),
            ),
          ],
        );
      },
    );
  }

  void _resetDeviceRole(BuildContext context) async {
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

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SystemConfig>(
      valueListenable: widget.queueManager.systemConfigNotifier,
      builder: (context, sysConfig, _) {
        final bool showVitrinaTab = sysConfig.features.vitrina;
        final int tabCount = showVitrinaTab ? 6 : 5;

        return DefaultTabController(
          key: ValueKey('tabs_$tabCount'),
          length: tabCount,
          child: Scaffold(
            backgroundColor: _systemStone,
            appBar: _buildCustomAppBar(context, sysConfig, showVitrinaTab),
            body: SafeArea(
              child: TabBarView(
                children: [
                  _buildOperationTab(context, sysConfig),
                  AreasFormWidget(queueManager: widget.queueManager),
                  _buildCommercialTab(context),
                  if (showVitrinaTab)
                    VitrinaFormWidget(queueManager: widget.queueManager),
                  PublicidadFormWidget(queueManager: widget.queueManager),
                  SystemConfigFormWidget(queueManager: widget.queueManager),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  PreferredSizeWidget _buildCustomAppBar(
    BuildContext context,
    SystemConfig sysConfig,
    bool showVitrinaTab,
  ) {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 2,
      shadowColor: Colors.black.withValues(alpha: 0.05),
      iconTheme: IconThemeData(color: _systemSlate),
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded),
        tooltip: 'Cambiar rol',
        onPressed: () => _resetDeviceRole(context),
      ),
      title: GestureDetector(
        onLongPress: () => _resetDeviceRole(context),
        behavior: HitTestBehavior.opaque,
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: _primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.control_camera_rounded,
                color: _primary,
                size: 20,
              ),
            ),
            SizedBox(width: context.wp(2)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'PANEL DE CONTROL',
                    style: TextStyle(
                      fontSize: context.isTabletOrTv ? 20 : 18,
                      fontWeight: FontWeight.w800,
                      color: _primary,
                      letterSpacing: 0.8,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${sysConfig.storeName} • Gestión operativa',
                    style: TextStyle(
                      fontSize: context.isTabletOrTv ? 13 : 12.5,
                      color: _systemSlate.withValues(alpha: 0.75),
                      fontWeight: FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (sysConfig.features.pausaSistema)
          ValueListenableBuilder<bool>(
            valueListenable: widget.queueManager.pausadoNotifier,
            builder: (context, isPaused, _) {
              return Padding(
                padding: const EdgeInsets.only(right: 12),
                child: ActionChip(
                  avatar: Icon(
                    isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                    color: isPaused ? Colors.white : _systemAmber,
                    size: 18,
                  ),
                  label: Text(
                    isPaused ? 'REANUDAR' : 'PAUSAR',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: isPaused ? Colors.white : _systemAmber,
                    ),
                  ),
                  backgroundColor: isPaused ? _systemAmber : _systemAmber.withValues(alpha: 0.12),
                  onPressed: () => widget.queueManager.togglePausa(),
                ),
              );
            },
          ),
      ],
      bottom: _buildCustomTabBar(context, showVitrinaTab),
    );
  }

  PreferredSizeWidget _buildCustomTabBar(BuildContext context, bool showVitrinaTab) {
    final bool isWide = context.isTabletOrTv;
    return PreferredSize(
      preferredSize: const Size.fromHeight(54),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(
            bottom: BorderSide(
              color: _systemSlate.withValues(alpha: 0.1),
              width: 1,
            ),
          ),
        ),
        child: TabBar(
          isScrollable: !isWide,
          tabAlignment: isWide ? TabAlignment.fill : TabAlignment.start,
          labelColor: _primary,
          unselectedLabelColor: _systemSlate.withValues(alpha: 0.65),
          indicatorColor: _primary,
          indicatorSize: TabBarIndicatorSize.tab,
          indicatorWeight: 3.0,
          labelStyle: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            letterSpacing: 0.3,
          ),
          tabs: [
            const Tab(icon: Icon(Icons.play_circle_fill_rounded, size: 20), text: 'OPERACIÓN'),
            const Tab(icon: Icon(Icons.category_rounded, size: 20), text: 'ÁREAS'),
            const Tab(icon: Icon(Icons.settings_rounded, size: 20), text: 'GESTIÓN'),
            if (showVitrinaTab)
              const Tab(icon: Icon(Icons.storefront_rounded, size: 20), text: 'VITRINA'),
            const Tab(icon: Icon(Icons.ads_click_rounded, size: 20), text: 'PUBLICIDAD'),
            const Tab(icon: Icon(Icons.tune_rounded, size: 20), text: 'SISTEMA'),
          ],
        ),
      ),
    );
  }

  Widget _buildOperationTab(BuildContext context, SystemConfig sysConfig) {
    return ValueListenableBuilder<List<dynamic>>(
      valueListenable: widget.queueManager.areasNotifier,
      builder: (context, areas, _) {
        if (areas.isEmpty) return _buildLoadingState();

        if (!areas.any((a) => a['id'] == _selectedAreaId)) {
          _selectedAreaId = areas.first['id'];
        }

        final selectedArea = areas.firstWhere((a) => a['id'] == _selectedAreaId);
        final int currentTicket = selectedArea['currentTicket'] as int? ?? 0;
        final int lastTicket = selectedArea['lastTicket'] as int? ?? 0;
        final int maxNum = sysConfig.maxTicketNumber;
        final int pending = (lastTicket >= currentTicket)
            ? (lastTicket - currentTicket)
            : (maxNum - currentTicket + lastTicket);

        return ValueListenableBuilder<List<dynamic>>(
          valueListenable: widget.queueManager.colaClientesNotifier,
          builder: (context, colaGlobal, _) {
            final areaQueue =
                colaGlobal.where((c) => c['areaId'] == _selectedAreaId).toList();
            final int queueCount = areaQueue.isNotEmpty ? areaQueue.length : pending;

            return SingleChildScrollView(
              padding: EdgeInsets.all(context.isTabletOrTv ? 20 : 14),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Selectores de Área y Mostrador (en columna en móvil APK para máxima claridad)
                      if (sysConfig.features.mostradores)
                        if (context.isTabletOrTv)
                          Row(
                            children: [
                              Expanded(child: _buildAreaSelector(context, areas)),
                              const SizedBox(width: 12),
                              Expanded(child: _buildMostradorSelector(context)),
                            ],
                          )
                        else ...[
                          _buildAreaSelector(context, areas),
                          const SizedBox(height: 10),
                          _buildMostradorSelector(context),
                        ]
                      else
                        _buildAreaSelector(context, areas),

                      SizedBox(height: context.hp(2)),
                      _buildCurrentTicketCard(
                        context,
                        currentTicket,
                        queueCount,
                        lastTicket,
                        maxNum,
                      ),
                      SizedBox(height: context.hp(2)),
                      _buildCallNextButton(context, queueCount, currentTicket, maxNum),
                      SizedBox(height: context.hp(1.5)),
                      _buildQuickActionRow(context, currentTicket, sysConfig),
                      SizedBox(height: context.hp(2)),
                      _buildStatsCard(context),
                      if (areaQueue.isNotEmpty) ...[
                        SizedBox(height: context.hp(2)),
                        _buildWaitingQueueCard(context, areaQueue),
                      ],
                      SizedBox(height: context.hp(2)),
                      _buildEmergencyControls(context, maxNum),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildAreaSelector(BuildContext context, List<dynamic> areas) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(Icons.location_on_rounded, color: _primary, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _selectedAreaId,
                isExpanded: true,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: _systemSlate,
                ),
                items: areas.map((a) {
                  return DropdownMenuItem<String>(
                    value: a['id'],
                    child: Text(a['nombre'].toString().toUpperCase()),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() {
                      _selectedAreaId = val;
                      _selectedMostrador = widget.roleService.getSelectedMostrador(val);
                    });
                    _syncAreaUrlListener();
                  }
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMostradorSelector(BuildContext context) {
    return ValueListenableBuilder<List<dynamic>>(
      valueListenable: widget.queueManager.mostradoresNotifier,
      builder: (context, _, _) {
        final areaMostradores =
            widget.queueManager.getMostradoresForArea(_selectedAreaId);
        final names = areaMostradores
            .map((m) => m['nombre']?.toString() ?? '')
            .where((n) => n.isNotEmpty)
            .toList();

        String? validSelection;
        if (names.contains(_selectedMostrador)) {
          validSelection = _selectedMostrador;
        } else if (names.length == 1) {
          validSelection = names.first;
        }

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              const Icon(Icons.point_of_sale_rounded, color: _systemTeal, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: validSelection,
                    hint: const Text('Elegir Mostrador', style: TextStyle(fontSize: 16)),
                    isExpanded: true,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: _systemSlate,
                    ),
                    items: names.map((n) {
                      return DropdownMenuItem<String>(value: n, child: Text(n));
                    }).toList(),
                    onChanged: (val) {
                      setState(() => _selectedMostrador = val);
                      widget.roleService.saveSelectedMostrador(val, _selectedAreaId);
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCurrentTicketCard(
    BuildContext context,
    int currentTicket,
    int pending,
    int lastTicket,
    int maxNum,
  ) {
    final String formatted = widget.queueManager.formatTicket(currentTicket);
    final String? cedula = widget.queueManager.getIdCardForTicket(currentTicket);

    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: _primary.withValues(alpha: 0.15), width: 1.5),
      ),
      child: Padding(
        padding: EdgeInsets.all(context.sp(2.5)),
        child: Column(
          children: [
            Text(
              'TURNO ACTUAL',
              style: TextStyle(
                fontSize: context.isTabletOrTv ? 16 : 15,
                fontWeight: FontWeight.w800,
                color: _systemSlate.withValues(alpha: 0.75),
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              formatted,
              style: TextStyle(
                fontSize: context.isTabletOrTv ? 76 : 68,
                fontWeight: FontWeight.w900,
                color: _primary,
                fontFamily: 'monospace',
                height: 1.0,
              ),
            ),
            if (cedula != null && cedula.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                cedula,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: _systemTeal,
                  fontSize: 16,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
              decoration: BoxDecoration(
                color: _systemSlate.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.people_rounded, size: 18, color: _systemSlate.withValues(alpha: 0.6)),
                  const SizedBox(width: 6),
                  Text(
                    'Clientes en espera: ',
                    style: TextStyle(
                      fontSize: 14,
                      color: _systemSlate.withValues(alpha: 0.75),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    pending.toString(),
                    style: TextStyle(
                      fontSize: 17,
                      color: _primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: lastTicket > 0 ? (currentTicket / maxNum).clamp(0.0, 1.0) : 0.0,
                minHeight: 6.0,
                backgroundColor: _systemSlate.withValues(alpha: 0.1),
                valueColor: AlwaysStoppedAnimation<Color>(_primary),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActionRow(
    BuildContext context,
    int currentTicket,
    SystemConfig sysConfig,
  ) {
    final bool hasActive = currentTicket > 0;
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: hasActive
                ? () {
                    widget.queueManager.recallTicket(
                      _selectedAreaId,
                      mostrador: _resolveMostradorToUse(),
                    );
                    HapticFeedback.lightImpact();
                  }
                : null,
            style: OutlinedButton.styleFrom(
              foregroundColor: _primary,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.campaign_rounded, size: 20),
            label: const Text('Rellamar', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ElevatedButton.icon(
            onPressed: hasActive
                ? () {
                    widget.queueManager.finishTicket(
                      _selectedAreaId,
                      mostrador: _resolveMostradorToUse(),
                    );
                    HapticFeedback.mediumImpact();
                    if (sysConfig.features.autoAvanceMostrador) {
                      Future.delayed(const Duration(seconds: 3), () {
                        if (mounted) _handleCallNext(context);
                      });
                    }
                  }
                : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: _systemTeal,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.check_circle_outline_rounded, size: 20),
            label: const Text('Atender', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: hasActive
                ? () {
                    widget.queueManager.skipTicket(_selectedAreaId);
                    HapticFeedback.lightImpact();
                  }
                : null,
            style: OutlinedButton.styleFrom(
              foregroundColor: _systemAmber,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.skip_next_rounded, size: 20),
            label: const Text('Saltar', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          ),
        ),
      ],
    );
  }

  Widget _buildStatsCard(BuildContext context) {
    return ValueListenableBuilder<Map<String, dynamic>>(
      valueListenable: widget.queueManager.estadisticasNotifier,
      builder: (context, stats, _) {
        final int atendidosHoy = (stats['atendidosHoy'] as num?)?.toInt() ?? 0;
        final int atendidosHora = (stats['atendidosEstaHora'] as num?)?.toInt() ?? 0;
        final int esperaProm = (stats['tiempoPromedioEspera'] as num?)?.toInt() ?? 0;

        return Card(
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: _systemTeal.withValues(alpha: 0.18), width: 1.5),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.today_rounded, size: 18, color: _systemTeal),
                    SizedBox(width: 6),
                    Text(
                      'MÉTRICAS DEL DÍA',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: _systemTeal,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _miniMetric('ATENDIDOS HOY', atendidosHoy.toString(), _systemTeal),
                    const SizedBox(width: 10),
                    _miniMetric('ESTA HORA', atendidosHora.toString(), _primary),
                    const SizedBox(width: 10),
                    _miniMetric('ESPERA PROM.', '${esperaProm}s', _systemAmber),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _miniMetric(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                color: _systemSlate.withValues(alpha: 0.75),
                fontWeight: FontWeight.w700,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWaitingQueueCard(BuildContext context, List<dynamic> areaQueue) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: _systemSlate.withValues(alpha: 0.14)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.queue_rounded, color: _primary, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Cola en Espera (${areaQueue.length})',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: _primary,
                  ),
                ),
              ],
            ),
            const Divider(height: 18),
            ...areaQueue.take(10).map((item) {
              final numStr = item['numeroFormateado']?.toString() ??
                  widget.queueManager.formatTicket((item['numero'] as num?)?.toInt() ?? 0);
              final cedula = item['cedula']?.toString() ?? '';
              final nombre = item['nombre']?.toString() ?? 'CLIENTE';
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: _primary.withValues(alpha: 0.12),
                  child: Text(
                    numStr,
                    style: TextStyle(
                      color: _primary,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
                title: Text(
                  nombre,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(cedula.isNotEmpty ? 'Cédula: $cedula' : 'Turno rápido'),
                trailing: TextButton(
                  onPressed: () => _handleCallNext(context, ticketId: item['id']?.toString()),
                  child: const Text('Llamar'),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildCallNextButton(
    BuildContext context,
    int pending,
    int currentTicket,
    int maxNum,
  ) {
    return ScaleTransition(
      scale: _btnAnimController,
      child: Card(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: pending == 0
                ? _systemSlate.withValues(alpha: 0.15)
                : _systemEmerald.withValues(alpha: 0.3),
            width: 1.5,
          ),
        ),
        child: InkWell(
          onTap: pending == 0 ? null : () => _handleCallNext(context),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: EdgeInsets.all(context.sp(2.6)),
            decoration: BoxDecoration(
              color: pending == 0
                  ? _systemSlate.withValues(alpha: 0.05)
                  : _systemEmerald.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: pending == 0
                        ? _systemSlate.withValues(alpha: 0.15)
                        : _systemEmerald.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _isCalling ? Icons.sync_rounded : Icons.skip_next_rounded,
                    size: 32,
                    color: pending == 0 ? _systemSlate.withValues(alpha: 0.5) : _systemEmerald,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  _isCalling
                      ? 'LLAMANDO...'
                      : pending == 0
                          ? 'SIN TURNOS EN ESPERA'
                          : 'LLAMAR SIGUIENTE TURNO',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: context.isTabletOrTv ? 18 : 16,
                    fontWeight: FontWeight.w800,
                    color: pending == 0 ? _systemSlate.withValues(alpha: 0.6) : _systemEmerald,
                  ),
                ),
                if (pending > 0 && !_isCalling) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Próximo: Turno #${(currentTicket % maxNum) + 1}',
                    style: TextStyle(
                      fontSize: 13,
                      color: _systemSlate.withValues(alpha: 0.7),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmergencyControls(BuildContext context, int maxNum) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: _systemRose.withValues(alpha: 0.2), width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.warning_rounded, color: _systemRose, size: 20),
                SizedBox(width: 8),
                Text(
                  'CONTROLES DE EMERGENCIA',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _systemRose,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: _systemSlate.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _systemRose.withValues(alpha: 0.2)),
                    ),
                    child: TextField(
                      controller: _manualTicketController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: _systemRose,
                      ),
                      decoration: InputDecoration(
                        hintText: '00',
                        hintStyle: TextStyle(color: _systemRose.withValues(alpha: 0.4)),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  decoration: BoxDecoration(
                    color: _systemRose.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: IconButton(
                    onPressed: () => _handleManualCall(context),
                    icon: const Icon(Icons.arrow_forward_rounded, color: _systemRose),
                    tooltip: 'Forzar turno',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Ingresa un número (1-$maxNum) para forzar el turno actual',
              style: TextStyle(fontSize: 12, color: _systemSlate.withValues(alpha: 0.6)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(color: _primary),
          const SizedBox(height: 16),
          const Text('Cargando áreas...', style: TextStyle(color: _systemSlate)),
        ],
      ),
    );
  }

  /// Pestaña de Gestión Comercial (restaurada y parametrizada por área).
  Widget _buildCommercialTab(BuildContext context) {
    return ValueListenableBuilder<List<dynamic>>(
      valueListenable: widget.queueManager.areasNotifier,
      builder: (context, areas, _) {
        if (areas.isEmpty) return _buildLoadingState();

        final selectedArea = Map<String, dynamic>.from(
          areas.firstWhere(
            (a) => a['id'] == _selectedAreaId,
            orElse: () => areas.first,
          ),
        );

        final bool isKioskEnabled = (selectedArea['kioskEnabled'] as bool?) ?? true;
        final bool apiEnabled = (selectedArea['apiEnabled'] as bool?) ?? false;
        final String areaNombre = (selectedArea['nombre'] as String?) ?? _selectedAreaId;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildAreaSelector(context, areas),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Icon(Icons.location_on_rounded, color: _primary, size: 18),
                      const SizedBox(width: 6),
                      Text(
                        'Configuración para: $areaNombre',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: _primary,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // API de Validación por Área
                  Card(
                    elevation: 0,
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: _systemSlate.withValues(alpha: 0.14)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.api_rounded,
                                color: apiEnabled ? AppColors.success : Colors.grey,
                              ),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'Validación de Clientes por API Externa',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                ),
                              ),
                              Switch(
                                value: apiEnabled,
                                activeThumbColor: AppColors.success,
                                onChanged: (val) {
                                  widget.queueManager.updateApiConfig(
                                    _selectedAreaId,
                                    val,
                                    _apiUrlController.text.trim(),
                                  );
                                  HapticFeedback.mediumImpact();
                                },
                              ),
                            ],
                          ),
                          if (apiEnabled) ...[
                            const SizedBox(height: 12),
                            TextField(
                              controller: _apiUrlController,
                              decoration: const InputDecoration(
                                labelText: 'URL del Endpoint API',
                                hintText: 'https://api.tienda.com/clientes?cedula=',
                                border: OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 10),
                            ElevatedButton.icon(
                              icon: const Icon(Icons.save_rounded),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _primary,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () {
                                widget.queueManager.updateApiConfig(
                                  _selectedAreaId,
                                  true,
                                  _apiUrlController.text.trim(),
                                );
                                FocusScope.of(context).unfocus();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('URL guardada correctamente'),
                                    backgroundColor: Colors.green,
                                  ),
                                );
                              },
                              label: const Text('Guardar URL'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Horario del Kiosco por Área
                  Card(
                    elevation: 0,
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: _systemSlate.withValues(alpha: 0.14)),
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: isKioskEnabled
                                ? AppColors.success.withValues(alpha: 0.15)
                                : AppColors.error.withValues(alpha: 0.15),
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                isKioskEnabled
                                    ? Icons.check_circle_rounded
                                    : Icons.do_not_disturb_on_rounded,
                                color: isKioskEnabled ? AppColors.success : AppColors.error,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                isKioskEnabled ? 'KIOSCO HABILITADO' : 'KIOSCO SUSPENDIDO',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: isKioskEnabled ? AppColors.success : AppColors.error,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SwitchListTile(
                          title: const Text('Horario del Kiosco',
                              style: TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text(
                            'Habilita o suspende la cola de "$areaNombre" en tiempo real.',
                          ),
                          value: isKioskEnabled,
                          activeThumbColor: AppColors.success,
                          onChanged: (val) {
                            widget.queueManager.setKioskEnabled(_selectedAreaId, val);
                            HapticFeedback.mediumImpact();
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Reinicio Diario
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.error,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => _handleResetQueue(context),
                    icon: const Icon(Icons.restart_alt_rounded),
                    label: const Text(
                      'REINICIAR COLA (CIERRE DIARIO)',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
