import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/services/queue_manager.dart';
import '../../../core/services/role_service.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common/common_widgets.dart';
import '../../../widgets/dynamic_store_logo.dart';
import '../../role_selection/presentation/role_selection_screen.dart';

/// Pantalla de Estadísticas en Vivo alineada al Sistema de Diseño Material 3.
class TvStatsScreen extends StatefulWidget {
  final RoleService roleService;
  final QueueManager queueManager;

  const TvStatsScreen({
    super.key,
    required this.roleService,
    required this.queueManager,
  });

  @override
  State<TvStatsScreen> createState() => _TvStatsScreenState();
}

class _TvStatsScreenState extends State<TvStatsScreen> {
  Timer? _tickTimer;
  Timer? _antiScreenSaverTimer;
  int _tiempoEnPantalla = 0;
  double _antiScreenSaverPos = 0.0;
  int _logoTapCount = 0;
  Timer? _logoTapTimer;

  @override
  void initState() {
    super.initState();
    widget.queueManager.webSocketService.requestStats();

    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final stats = widget.queueManager.estadisticasNotifier.value;
      final turnoActual = stats['turnoActual'];
      if (turnoActual is Map && turnoActual['fechaLlamado'] != null) {
        final llamado = DateTime.tryParse(turnoActual['fechaLlamado'].toString());
        if (llamado != null) {
          final diff = DateTime.now().difference(llamado).inSeconds;
          setState(() {
            _tiempoEnPantalla = diff < 0 ? 0 : diff;
          });
          return;
        }
      }
      if (_tiempoEnPantalla != 0) {
        setState(() => _tiempoEnPantalla = 0);
      }
    });

    _antiScreenSaverTimer = Timer.periodic(const Duration(minutes: 2), (_) {
      if (mounted) {
        setState(() {
          _antiScreenSaverPos = _antiScreenSaverPos == 0.0 ? 1.0 : 0.0;
        });
      }
    });
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _antiScreenSaverTimer?.cancel();
    _logoTapTimer?.cancel();
    super.dispose();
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

  void _handleLogoTap() {
    _logoTapTimer?.cancel();
    _logoTapCount++;
    if (_logoTapCount >= 3) {
      _logoTapCount = 0;
      _resetDeviceRole();
      return;
    }
    _logoTapTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _logoTapCount = 0);
    });
  }

  String _formatMinSec(int totalSeconds) {
    final m = totalSeconds ~/ 60;
    final s = totalSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final Color primary = Theme.of(context).colorScheme.primary;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _resetDeviceRole();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: kIsWeb
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_rounded),
                  tooltip: 'Volver al inicio',
                  onPressed: _resetDeviceRole,
                )
              : null,
        title: GestureDetector(
          onTap: _handleLogoTap,
          child: Row(
            children: [
              const DynamicStoreLogo(height: 32, borderRadius: AppRadius.sm),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  'Estadísticas en Vivo',
                  style: textTheme.titleLarge?.copyWith(color: primary),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.md),
            child: StatusBadge(
              label: 'EN VIVO',
              color: AppColors.success,
              icon: Icons.circle,
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          SafeArea(
            child: ValueListenableBuilder<bool>(
              valueListenable:
                  widget.queueManager.webSocketService.connectionStatusNotifier,
              builder: (context, isConnected, _) {
                if (!isConnected) {
                  return EmptyStateWidget(
                    icon: Icons.wifi_off_rounded,
                    title: 'Conectando al servidor...',
                    subtitle:
                        'Servidor: ${widget.queueManager.webSocketService.getServerIp()}',
                    actionLabel: 'Volver al menú',
                    onAction: _resetDeviceRole,
                    accentColor: AppColors.error,
                  );
                }

                return ValueListenableBuilder<Map<String, dynamic>>(
                  valueListenable: widget.queueManager.estadisticasNotifier,
                  builder: (context, stats, _) {
                    final bool pausado = stats['pausado'] as bool? ??
                        widget.queueManager.pausadoNotifier.value;
                    final turnoActual = stats['turnoActual'] is Map
                        ? Map<String, dynamic>.from(stats['turnoActual'])
                        : null;
                    final int promedioEspera =
                        (stats['tiempoPromedioEspera'] as num?)?.toInt() ?? 0;
                    final int colaLength =
                        (stats['colaLength'] as num?)?.toInt() ?? 0;
                    final int atendidosHoy =
                        (stats['atendidosHoy'] as num?)?.toInt() ?? 0;
                    final int atendidosHora =
                        (stats['atendidosEstaHora'] as num?)?.toInt() ?? 0;
                    final Map<String, dynamic> porHora =
                        stats['turnosPorHora'] is Map
                            ? Map<String, dynamic>.from(stats['turnosPorHora'])
                            : {};

                    return Column(
                      children: [
                        if (pausado)
                          Container(
                            width: double.infinity,
                            color: AppColors.warning,
                            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                            child: const Text(
                              'SISTEMA EN PAUSA',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 15,
                                letterSpacing: 1.2,
                              ),
                            ),
                          ),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final bool isWide = constraints.maxWidth >= 680;
                              final kpis = _buildKpiCards(
                                context,
                                primary,
                                turnoActual,
                                promedioEspera,
                                colaLength,
                                atendidosHoy,
                                atendidosHora,
                              );

                              return SingleChildScrollView(
                                padding: const EdgeInsets.all(AppSpacing.md),
                                child: Center(
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 1120),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        GridView.count(
                                          shrinkWrap: true,
                                          physics: const NeverScrollableScrollPhysics(),
                                          crossAxisCount: isWide ? 2 : 1,
                                          crossAxisSpacing: AppSpacing.md,
                                          mainAxisSpacing: AppSpacing.md,
                                          mainAxisExtent: isWide ? 210 : 176,
                                          children: kpis,
                                        ),
                                        if (porHora.isNotEmpty) ...[
                                          const SizedBox(height: AppSpacing.md),
                                          _buildHourlyStrip(context, porHora, primary),
                                        ],
                                        const SizedBox(height: AppSpacing.md),
                                        Text(
                                          'Actualización automática en tiempo real',
                                          textAlign: TextAlign.center,
                                          style: textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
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
    ),
    );
  }

  List<Widget> _buildKpiCards(
    BuildContext context,
    Color primary,
    Map<String, dynamic>? turnoActual,
    int promedioEspera,
    int colaLength,
    int atendidosHoy,
    int atendidosHora,
  ) {
    final String turnoNum = turnoActual?['numeroFormateado']?.toString() ??
        turnoActual?['numero']?.toString() ??
        '';
    final String mostrador = turnoActual?['mostrador']?.toString() ?? '';

    return [
      _StatKpiCard(
        icon: Icons.timer_rounded,
        color: primary,
        label: 'TIEMPO ATENCIÓN ACTUAL',
        value: turnoActual != null ? _formatMinSec(_tiempoEnPantalla) : '--:--',
        subtitle: turnoActual != null
            ? 'Turno $turnoNum${mostrador.isNotEmpty ? ' • $mostrador' : ''}'
            : 'Sin turno activo en atención',
        monospace: true,
      ),
      _StatKpiCard(
        icon: Icons.schedule_rounded,
        color: AppColors.info,
        label: 'ESPERA PROMEDIO',
        value: promedioEspera > 0 ? _formatMinSec(promedioEspera) : '--:--',
        subtitle: 'Promedio por cliente hoy',
        monospace: true,
      ),
      _StatKpiCard(
        icon: Icons.groups_rounded,
        color: AppColors.warning,
        label: 'EN COLA AHORA',
        value: colaLength.toString(),
        subtitle: 'Clientes esperando turno',
      ),
      _StatKpiCard(
        icon: Icons.check_circle_rounded,
        color: AppColors.success,
        label: 'ATENDIDOS HOY',
        value: atendidosHoy.toString(),
        subtitle: 'Esta hora: $atendidosHora turnos',
      ),
    ];
  }

  Widget _buildHourlyStrip(
    BuildContext context,
    Map<String, dynamic> porHora,
    Color primary,
  ) {
    final entries = porHora.entries.toList()
      ..sort((a, b) =>
          (int.tryParse(a.key) ?? 0).compareTo(int.tryParse(b.key) ?? 0));

    return SectionCard(
      title: 'Distribución por Hora',
      icon: Icons.schedule_rounded,
      accentColor: primary,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: entries
              .map((e) => Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.xs),
                    child: StatusBadge(
                      label: '${e.key.padLeft(2, '0')}h: ${e.value}',
                      color: primary,
                    ),
                  ))
              .toList(),
        ),
      ),
    );
  }
}

class _StatKpiCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String subtitle;
  final bool monospace;

  const _StatKpiCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.subtitle,
    this.monospace = false,
  });

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.xs + 2),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(icon, color: color, size: 28),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              label,
              style: textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xxs),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(
                  color: color,
                  fontSize: 44,
                  fontWeight: FontWeight.w900,
                  fontFamily: monospace ? 'monospace' : null,
                  height: 1.05,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              subtitle,
              style: textTheme.bodySmall,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
