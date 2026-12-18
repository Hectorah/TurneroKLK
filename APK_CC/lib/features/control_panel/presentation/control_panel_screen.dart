import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/models/system_config.dart';
import '../../../core/services/queue_manager.dart';
import '../../../core/services/role_service.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common/common_widgets.dart';
import '../../role_selection/presentation/role_selection_screen.dart';
import 'areas_form_widget.dart';
import 'publicidad_form_widget.dart';
import 'system_config_form_widget.dart';
import 'vitrina_form_widget.dart';

/// Panel de Control unificado bajo Material 3 y grilla de 8px.
/// Separa claramente Operación (vista accionable), Áreas, Gestión de Área,
/// Medios (Vitrina y Publicidad) y Parametrización del Sistema.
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
      AppSnackBar.show(context, message: err, type: AppFeedbackType.error);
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
      AppSnackBar.show(
        context,
        message: 'Selecciona un mostrador de esta área antes de llamar el turno.',
        type: AppFeedbackType.warning,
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
      } else if (context.mounted) {
        HapticFeedback.vibrate();
        AppSnackBar.show(
          context,
          message: 'No hay clientes en espera en la cola.',
          type: AppFeedbackType.warning,
          duration: const Duration(seconds: 2),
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
      AppSnackBar.show(
        context,
        message: 'Ingresa un número de turno válido (1-$maxNum).',
        type: AppFeedbackType.error,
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

    AppSnackBar.show(
      context,
      message: 'Turno actualizado manualmente al número $ticketNum.',
      type: AppFeedbackType.success,
    );
  }

  Future<void> _handleResetQueue(BuildContext context) async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Reiniciar Cola',
      message:
          '¿Deseas reiniciar la numeración de los turnos a cero? Las estadísticas históricas se mantendrán intactas.',
      confirmLabel: 'Reiniciar',
      icon: Icons.restart_alt_rounded,
    );
    if (confirmed && context.mounted) {
      widget.queueManager.resetQueue();
      HapticFeedback.heavyImpact();
      AppSnackBar.show(
        context,
        message: 'Numeración de cola reiniciada a cero.',
        type: AppFeedbackType.success,
      );
    }
  }

  void _resetDeviceRole(BuildContext context) async {
    HapticFeedback.heavyImpact();
    await widget.roleService.clearRole();
    if (!context.mounted) return;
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

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              _resetDeviceRole(context);
            }
          },
          child: DefaultTabController(
            key: ValueKey('tabs_$tabCount'),
            length: tabCount,
            child: Scaffold(
              appBar: _buildCustomAppBar(context, sysConfig, showVitrinaTab),
              body: SafeArea(
                top: false,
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
    final Color primary = Theme.of(context).colorScheme.primary;

    if (!kIsWeb) {
      // En APK móvil la navegación atrás usa los gestos/botones del sistema
      // y el header queda limpio mostrando únicamente las pestañas.
      return AppBar(
        automaticallyImplyLeading: false,
        toolbarHeight: 0,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: AppColors.surface,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
        ),
        bottom: _buildCustomTabBar(context, showVitrinaTab, primary),
      );
    }

    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded),
        tooltip: 'Cambiar rol',
        onPressed: () => _resetDeviceRole(context),
      ),
      title: Text(
        'Panel de Control',
        style: Theme.of(context).textTheme.titleLarge?.copyWith(color: primary),
        overflow: TextOverflow.ellipsis,
      ),
      bottom: _buildCustomTabBar(context, showVitrinaTab, primary),
    );
  }

  PreferredSizeWidget _buildCustomTabBar(
    BuildContext context,
    bool showVitrinaTab,
    Color primary,
  ) {
    // Se reserva espacio adaptable para ícono + etiqueta y escala de fuente del sistema.
    final double textExtra =
        (MediaQuery.textScalerOf(context).scale(12.0) - 12.0).clamp(0.0, 16.0);
    final double tabBarHeight = 68.0 + textExtra;
    final double tabHeight = 62.0 + textExtra;

    return PreferredSize(
      preferredSize: Size.fromHeight(tabBarHeight),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final bool isWide = constraints.maxWidth >= 720;
          return Container(
            height: tabBarHeight,
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: Border(
                bottom: BorderSide(color: AppColors.border, width: 1),
              ),
            ),
            child: TabBar(
              isScrollable: !isWide,
              tabAlignment: isWide ? TabAlignment.fill : TabAlignment.start,
              labelColor: primary,
              unselectedLabelColor: AppColors.textMuted,
              indicatorColor: primary,
              indicatorSize: TabBarIndicatorSize.tab,
              indicatorWeight: 3.0,
              labelPadding: const EdgeInsets.symmetric(horizontal: 14),
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12,
                letterSpacing: 0.1,
              ),
              tabs: [
                Tab(
                  height: tabHeight,
                  iconMargin: const EdgeInsets.only(bottom: 4),
                  icon: const Icon(Icons.play_circle_fill_rounded, size: 20),
                  text: 'Operación',
                ),
                Tab(
                  height: tabHeight,
                  iconMargin: const EdgeInsets.only(bottom: 4),
                  icon: const Icon(Icons.category_rounded, size: 20),
                  text: 'Áreas',
                ),
                Tab(
                  height: tabHeight,
                  iconMargin: const EdgeInsets.only(bottom: 4),
                  icon: const Icon(Icons.settings_rounded, size: 20),
                  text: 'Gestión',
                ),
                if (showVitrinaTab)
                  Tab(
                    height: tabHeight,
                    iconMargin: const EdgeInsets.only(bottom: 4),
                    icon: const Icon(Icons.storefront_rounded, size: 20),
                    text: 'Vitrina',
                  ),
                Tab(
                  height: tabHeight,
                  iconMargin: const EdgeInsets.only(bottom: 4),
                  icon: const Icon(Icons.campaign_rounded, size: 20),
                  text: 'Publicidad',
                ),
                Tab(
                  height: tabHeight,
                  iconMargin: const EdgeInsets.only(bottom: 4),
                  icon: const Icon(Icons.admin_panel_settings_rounded, size: 20),
                  text: 'Sistema',
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildOperationTab(BuildContext context, SystemConfig sysConfig) {
    final Color primary = Theme.of(context).colorScheme.primary;
    return ValueListenableBuilder<List<dynamic>>(
      valueListenable: widget.queueManager.areasNotifier,
      builder: (context, areas, _) {
        if (areas.isEmpty) {
          return const EmptyStateWidget(
            icon: Icons.category_outlined,
            title: 'Sin áreas configuradas',
            subtitle: 'Crea al menos un área en la pestaña Áreas.',
          );
        }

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

            return LayoutBuilder(
              builder: (context, constraints) {
                final bool isWide = constraints.maxWidth >= 680;
                return SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 960),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (sysConfig.features.pausaSistema)
                            _buildPauseBanner(context),
                          if (sysConfig.features.mostradores)
                            if (isWide)
                              Row(
                                children: [
                                  Expanded(
                                      child: _buildAreaDropdown(context, areas)),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                      child: _buildMostradorDropdown(context)),
                                ],
                              )
                            else ...[
                              _buildAreaDropdown(context, areas),
                              const SizedBox(height: AppSpacing.sm),
                              _buildMostradorDropdown(context),
                            ]
                          else
                            _buildAreaDropdown(context, areas),

                          const SizedBox(height: AppSpacing.md),
                          _buildCurrentTicketCard(
                            context,
                            primary,
                            currentTicket,
                            queueCount,
                            lastTicket,
                            maxNum,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          _buildCallNextButton(
                            context,
                            queueCount,
                            currentTicket,
                            maxNum,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          _buildQuickActionRow(
                            context,
                            primary,
                            currentTicket,
                            sysConfig,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          _buildStatsCard(context, primary),
                          if (areaQueue.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.md),
                            _buildWaitingQueueCard(context, primary, areaQueue),
                          ],
                          const SizedBox(height: AppSpacing.md),
                          if (sysConfig.features.pausaSistema) ...[
                            _buildPauseControlCard(context),
                            const SizedBox(height: AppSpacing.md),
                          ],
                          _buildEmergencyControls(context, maxNum),
                          const SizedBox(height: AppSpacing.lg),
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
  }

  Widget _buildAreaDropdown(BuildContext context, List<dynamic> areas) {
    return DropdownButtonFormField<String>(
      initialValue: _selectedAreaId,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Área de Atención',
        prefixIcon: Icon(Icons.location_on_rounded),
      ),
      items: areas.map((a) {
        return DropdownMenuItem<String>(
          value: a['id'],
          child: Text(
            a['nombre'].toString().toUpperCase(),
            overflow: TextOverflow.ellipsis,
          ),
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
    );
  }

  Widget _buildMostradorDropdown(BuildContext context) {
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

        return DropdownButtonFormField<String>(
          key: ValueKey('mostrador_$_selectedAreaId'),
          initialValue: validSelection,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Mostrador / Caja',
            hintText: 'Elegir mostrador',
            prefixIcon: Icon(Icons.point_of_sale_rounded),
          ),
          items: names.map((n) {
            return DropdownMenuItem<String>(
              value: n,
              child: Text(n, overflow: TextOverflow.ellipsis),
            );
          }).toList(),
          onChanged: (val) {
            setState(() => _selectedMostrador = val);
            widget.roleService.saveSelectedMostrador(val, _selectedAreaId);
          },
        );
      },
    );
  }

  Widget _buildCurrentTicketCard(
    BuildContext context,
    Color primary,
    int currentTicket,
    int pending,
    int lastTicket,
    int maxNum,
  ) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final String formatted = widget.queueManager.formatTicket(currentTicket);
    final String? cedula = widget.queueManager.getIdCardForTicket(currentTicket);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            Text(
              'TURNO ACTUAL',
              style: textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              formatted,
              style: TextStyle(
                fontSize: context.isTabletOrTv ? 72 : 64,
                fontWeight: FontWeight.w900,
                color: primary,
                fontFamily: 'monospace',
                height: 1.0,
              ),
            ),
            if (cedula != null && cedula.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              StatusBadge(
                label: cedula,
                color: primary,
                icon: Icons.badge_rounded,
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.symmetric(
                vertical: AppSpacing.xs,
                horizontal: AppSpacing.md,
              ),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.people_rounded, size: 18, color: AppColors.textMuted),
                  const SizedBox(width: AppSpacing.xs),
                  Text('Clientes en espera: ', style: textTheme.bodyMedium),
                  Text(
                    pending.toString(),
                    style: textTheme.titleMedium?.copyWith(color: primary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: LinearProgressIndicator(
                value: lastTicket > 0
                    ? (currentTicket / maxNum).clamp(0.0, 1.0)
                    : 0.0,
                minHeight: 6,
                backgroundColor: AppColors.border,
                valueColor: AlwaysStoppedAnimation<Color>(primary),
              ),
            ),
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
    final bool disabled = pending == 0;
    return ScaleTransition(
      scale: _btnAnimController,
      child: SizedBox(
        height: 64,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: disabled ? AppColors.border : AppColors.success,
            foregroundColor: disabled ? AppColors.textMuted : Colors.white,
          ),
          onPressed: disabled ? null : () => _handleCallNext(context),
          icon: Icon(
            _isCalling ? Icons.sync_rounded : Icons.skip_next_rounded,
            size: 28,
          ),
          label: Text(
            _isCalling
                ? 'Llamando...'
                : disabled
                    ? 'Sin turnos en espera'
                    : 'Llamar Siguiente Turno (#${(currentTicket % maxNum) + 1})',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
        ),
      ),
    );
  }

  Widget _buildQuickActionRow(
    BuildContext context,
    Color primary,
    int currentTicket,
    SystemConfig sysConfig,
  ) {
    final bool hasActive = currentTicket > 0;
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: 12,
              ),
            ),
            onPressed: hasActive
                ? () {
                    widget.queueManager.recallTicket(
                      _selectedAreaId,
                      mostrador: _resolveMostradorToUse(),
                    );
                    HapticFeedback.lightImpact();
                  }
                : null,
            icon: const Icon(Icons.campaign_rounded, size: 18),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Rellamar'),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0D9488),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: 12,
              ),
            ),
            onPressed: hasActive
                ? () {
                    widget.queueManager.finishTicket(
                      _selectedAreaId,
                      mostrador: _resolveMostradorToUse(),
                    );
                    HapticFeedback.mediumImpact();
                    if (sysConfig.features.autoAvanceMostrador) {
                      Future.delayed(const Duration(seconds: 3), () {
                        if (context.mounted) _handleCallNext(context);
                      });
                    }
                  }
                : null,
            icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Atender'),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.warning,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: 12,
              ),
              side: BorderSide(
                color: AppColors.warning.withValues(alpha: 0.45),
                width: 1.5,
              ),
            ),
            onPressed: hasActive
                ? () {
                    widget.queueManager.skipTicket(_selectedAreaId);
                    HapticFeedback.lightImpact();
                  }
                : null,
            icon: const Icon(Icons.skip_next_rounded, size: 18),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Saltar'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPauseBanner(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: widget.queueManager.pausadoNotifier,
      builder: (context, isPaused, _) {
        if (!isPaused) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Card(
            color: AppColors.warningSoft,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              side: BorderSide(
                color: AppColors.warning.withValues(alpha: 0.45),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.pause_circle_filled_rounded,
                    color: AppColors.warning,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'El turnero está pausado actualmente',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.warning,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  TextButton(
                    onPressed: () => widget.queueManager.togglePausa(),
                    child: const Text('Reanudar'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPauseControlCard(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: widget.queueManager.pausadoNotifier,
      builder: (context, isPaused, _) {
        return SectionCard(
          title: 'Estado del Servicio',
          subtitle: isPaused
              ? 'Atención detenida temporalmente en los visores'
              : 'Atención y llamados activos en tiempo real',
          icon: isPaused
              ? Icons.pause_circle_outline_rounded
              : Icons.play_circle_outline_rounded,
          accentColor: isPaused ? AppColors.warning : AppColors.success,
          child: SettingSwitchTile(
            title: 'Pausar atención del turnero',
            subtitle: 'Muestra el estado en pausa en kioscos y pantallas LED',
            icon: Icons.pause_rounded,
            value: isPaused,
            onChanged: (_) => widget.queueManager.togglePausa(),
          ),
        );
      },
    );
  }

  Widget _buildStatsCard(BuildContext context, Color primary) {
    return ValueListenableBuilder<Map<String, dynamic>>(
      valueListenable: widget.queueManager.estadisticasNotifier,
      builder: (context, stats, _) {
        final int atendidosHoy = (stats['atendidosHoy'] as num?)?.toInt() ?? 0;
        final int atendidosHora =
            (stats['atendidosEstaHora'] as num?)?.toInt() ?? 0;
        final int esperaProm =
            (stats['tiempoPromedioEspera'] as num?)?.toInt() ?? 0;

        return SectionCard(
          title: 'Métricas del Día',
          icon: Icons.analytics_rounded,
          accentColor: AppColors.info,
          child: Row(
            children: [
              _miniMetric(context, 'Atendidos hoy', atendidosHoy.toString(), AppColors.success),
              const SizedBox(width: AppSpacing.xs),
              _miniMetric(context, 'Esta hora', atendidosHora.toString(), primary),
              const SizedBox(width: AppSpacing.xs),
              _miniMetric(context, 'Espera prom.', '${esperaProm}s', AppColors.warning),
            ],
          ),
        );
      },
    );
  }

  Widget _miniMetric(
    BuildContext context,
    String label,
    String value,
    Color color,
  ) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.sm,
          horizontal: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
                textAlign: TextAlign.center,
                maxLines: 1,
              ),
            ),
            const SizedBox(height: AppSpacing.xxs),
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

  Widget _buildWaitingQueueCard(
    BuildContext context,
    Color primary,
    List<dynamic> areaQueue,
  ) {
    return SectionCard(
      title: 'Cola en Espera (${areaQueue.length})',
      subtitle: 'Clientes registrados en el área actual',
      icon: Icons.queue_rounded,
      accentColor: primary,
      collapsible: true,
      initiallyExpanded: true,
      child: Column(
        children: areaQueue.take(10).map((item) {
          final numStr = item['numeroFormateado']?.toString() ??
              widget.queueManager.formatTicket(
                (item['numero'] as num?)?.toInt() ?? 0,
              );
          final cedula = item['cedula']?.toString() ?? '';
          final nombre = item['nombre']?.toString() ?? 'CLIENTE';
          return ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              backgroundColor: primary.withValues(alpha: 0.12),
              child: Text(
                numStr,
                style: TextStyle(
                  color: primary,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ),
            title: Text(
              nombre,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(cedula.isNotEmpty ? 'Cédula: $cedula' : 'Turno rápido'),
            trailing: TextButton(
              onPressed: () =>
                  _handleCallNext(context, ticketId: item['id']?.toString()),
              child: const Text('Llamar'),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildEmergencyControls(BuildContext context, int maxNum) {
    return SectionCard(
      title: 'Control Manual de Emergencia',
      subtitle: 'Forzar un número específico (1-$maxNum)',
      icon: Icons.warning_amber_rounded,
      accentColor: AppColors.error,
      collapsible: true,
      initiallyExpanded: false,
      child: Row(
        children: [
          Expanded(
            child: TextFormField(
              controller: _manualTicketController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textAlign: TextAlign.center,
              decoration: InputDecoration(
                labelText: 'Número de turno',
                hintText: '1-$maxNum',
              ),
              onFieldSubmitted: (_) => _handleManualCall(context),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => _handleManualCall(context),
            icon: const Icon(Icons.arrow_forward_rounded),
            label: const Text('Forzar'),
          ),
        ],
      ),
    );
  }

  /// Pestaña de Gestión Comercial por Área con revelación progresiva.
  Widget _buildCommercialTab(BuildContext context) {
    final Color primary = Theme.of(context).colorScheme.primary;
    return ValueListenableBuilder<List<dynamic>>(
      valueListenable: widget.queueManager.areasNotifier,
      builder: (context, areas, _) {
        if (areas.isEmpty) {
          return const EmptyStateWidget(
            icon: Icons.category_outlined,
            title: 'Sin áreas disponibles',
            subtitle: 'Agrega un área para configurar sus reglas.',
          );
        }

        final selectedArea = Map<String, dynamic>.from(
          areas.firstWhere(
            (a) => a['id'] == _selectedAreaId,
            orElse: () => areas.first,
          ),
        );

        final bool isKioskEnabled =
            (selectedArea['kioskEnabled'] as bool?) ?? true;
        final bool apiEnabled = (selectedArea['apiEnabled'] as bool?) ?? false;
        final String areaNombre =
            (selectedArea['nombre'] as String?) ?? _selectedAreaId;

        return SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildAreaDropdown(context, areas),
                  const SizedBox(height: AppSpacing.md),

                  // Estado del Kiosco
                  SectionCard(
                    title: 'Disponibilidad del Kiosco',
                    subtitle: 'Control de cola para "$areaNombre"',
                    icon: Icons.point_of_sale_rounded,
                    accentColor:
                        isKioskEnabled ? AppColors.success : AppColors.error,
                    trailing: StatusBadge(
                      label: isKioskEnabled ? 'Habilitado' : 'Suspendido',
                      color:
                          isKioskEnabled ? AppColors.success : AppColors.error,
                    ),
                    child: SettingSwitchTile(
                      title: 'Aceptar nuevos clientes en Kiosco',
                      subtitle:
                          'Habilita o suspende la emisión de tickets en tiempo real.',
                      value: isKioskEnabled,
                      activeColor: AppColors.success,
                      onChanged: (val) {
                        widget.queueManager.setKioskEnabled(_selectedAreaId, val);
                        HapticFeedback.mediumImpact();
                      },
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),

                  // API Externa (Revelación progresiva)
                  SectionCard(
                    title: 'Validación Externa por API',
                    subtitle: 'Consulta automática de cliente por cédula',
                    icon: Icons.api_rounded,
                    accentColor: apiEnabled ? AppColors.success : primary,
                    collapsible: true,
                    initiallyExpanded: apiEnabled,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SettingSwitchTile(
                          title: 'Activar consulta API para esta área',
                          subtitle:
                              'Si está desactivado, usa la base local o SQL Server.',
                          value: apiEnabled,
                          activeColor: AppColors.success,
                          onChanged: (val) {
                            widget.queueManager.updateApiConfig(
                              _selectedAreaId,
                              val,
                              _apiUrlController.text.trim(),
                            );
                            HapticFeedback.mediumImpact();
                          },
                        ),
                        if (apiEnabled) ...[
                          const SizedBox(height: AppSpacing.sm),
                          TextFormField(
                            controller: _apiUrlController,
                            decoration: const InputDecoration(
                              labelText: 'URL del Endpoint API',
                              hintText:
                                  'https://api.tienda.com/clientes?cedula=',
                              prefixIcon: Icon(Icons.link_rounded),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Align(
                            alignment: Alignment.centerRight,
                            child: ElevatedButton.icon(
                              icon: const Icon(Icons.save_rounded),
                              onPressed: () {
                                widget.queueManager.updateApiConfig(
                                  _selectedAreaId,
                                  true,
                                  _apiUrlController.text.trim(),
                                );
                                FocusScope.of(context).unfocus();
                                AppSnackBar.show(
                                  context,
                                  message: 'URL de validación guardada.',
                                  type: AppFeedbackType.success,
                                );
                              },
                              label: const Text('Guardar URL'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // Reinicio Diario
                  SectionCard(
                    title: 'Cierre de Jornada',
                    subtitle: 'Reinicia los contadores de tickets a cero',
                    icon: Icons.restart_alt_rounded,
                    accentColor: AppColors.error,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.error,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => _handleResetQueue(context),
                      icon: const Icon(Icons.restart_alt_rounded),
                      label: const Text('Reiniciar Cola (Cierre Diario)'),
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
