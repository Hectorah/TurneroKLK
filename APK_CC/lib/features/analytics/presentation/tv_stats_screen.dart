import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/services/queue_manager.dart';
import '../../../core/services/role_service.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../widgets/dynamic_store_logo.dart';
import '../../role_selection/presentation/role_selection_screen.dart';

/// Pantalla TV de Estadísticas en Vivo (migrada de Turnero/TVStats.jsx).
/// Diseño oscuro de alto contraste para TV/Monitor Web y responsivo para móvil/APK.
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
    final bool isWide = context.isTabletOrTv;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Stack(
        children: [
          SafeArea(
            child: ValueListenableBuilder<bool>(
              valueListenable: widget.queueManager.webSocketService.connectionStatusNotifier,
              builder: (context, isConnected, _) {
                if (!isConnected) {
                  return _buildDisconnectedView(context);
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
                    final Map<String, dynamic> porHora = stats['turnosPorHora'] is Map
                        ? Map<String, dynamic>.from(stats['turnosPorHora'])
                        : {};

                    return Column(
                      children: [
                        if (pausado)
                          Container(
                            width: double.infinity,
                            color: const Color(0xFFF59E0B),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: const Text(
                              'SISTEMA EN PAUSA',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Color(0xFF0F172A),
                                fontWeight: FontWeight.w900,
                                fontSize: 18,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ),
                        _buildHeader(context),
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: isWide ? 28 : 16,
                              vertical: 12,
                            ),
                            child: isWide
                                ? Column(
                                    children: [
                                      Expanded(
                                        child: GridView.count(
                                          crossAxisCount: 2,
                                          crossAxisSpacing: 20,
                                          mainAxisSpacing: 20,
                                          childAspectRatio: 2.0,
                                          children: _buildKpiCards(
                                            context,
                                            turnoActual,
                                            promedioEspera,
                                            colaLength,
                                            atendidosHoy,
                                            atendidosHora,
                                          ),
                                        ),
                                      ),
                                      if (porHora.isNotEmpty) ...[
                                        const SizedBox(height: 12),
                                        _buildHourlyStrip(porHora),
                                      ],
                                    ],
                                  )
                                : ListView(
                                    children: [
                                      ..._buildKpiCards(
                                        context,
                                        turnoActual,
                                        promedioEspera,
                                        colaLength,
                                        atendidosHoy,
                                        atendidosHora,
                                      ).map((c) => Padding(
                                            padding: const EdgeInsets.only(bottom: 14),
                                            child: SizedBox(height: 175, child: c),
                                          )),
                                      if (porHora.isNotEmpty) _buildHourlyStrip(porHora),
                                    ],
                                  ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            'Actualización en tiempo real • Toca 3 veces el logo o usa Inicio para volver',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.45),
                              fontSize: 12,
                            ),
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
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(
        children: [
          InkWell(
            onTap: _resetDeviceRole,
            borderRadius: BorderRadius.circular(30),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: Colors.white12),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.arrow_back_rounded, color: Colors.white, size: 18),
                  SizedBox(width: 6),
                  Text('Inicio', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
          const Spacer(),
          GestureDetector(
            onTap: _handleLogoTap,
            child: Row(
              children: [
                const DynamicStoreLogo(height: 36, borderRadius: 6),
                const SizedBox(width: 12),
                const Icon(Icons.analytics_rounded, color: Color(0xFFFB923C), size: 28),
                const SizedBox(width: 8),
                Text(
                  'Estadísticas en Vivo',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: context.isTabletOrTv ? 26 : 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.4)),
            ),
            child: const Row(
              children: [
                Icon(Icons.circle, color: Color(0xFF10B981), size: 10),
                SizedBox(width: 6),
                Text('EN VIVO', style: TextStyle(color: Color(0xFF34D399), fontSize: 12, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildKpiCards(
    BuildContext context,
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
      _buildStatCard(
        icon: Icons.timer_rounded,
        color: const Color(0xFFFB923C),
        label: 'TIEMPO ATENCIÓN ACTUAL',
        value: turnoActual != null ? _formatMinSec(_tiempoEnPantalla) : '--:--',
        subtitle: turnoActual != null
            ? 'Turno $turnoNum${mostrador.isNotEmpty ? ' • $mostrador' : ''}'
            : 'Sin turno activo en atención',
        monospace: true,
      ),
      _buildStatCard(
        icon: Icons.schedule_rounded,
        color: const Color(0xFF60A5FA),
        label: 'ESPERA PROMEDIO',
        value: promedioEspera > 0 ? _formatMinSec(promedioEspera) : '--:--',
        subtitle: 'Promedio por cliente hoy',
        monospace: true,
      ),
      _buildStatCard(
        icon: Icons.groups_rounded,
        color: const Color(0xFFFACC15),
        label: 'EN COLA AHORA',
        value: colaLength.toString(),
        subtitle: 'Clientes esperando turno',
      ),
      _buildStatCard(
        icon: Icons.trending_up_rounded,
        color: const Color(0xFF4ADE80),
        label: 'ATENDIDOS HOY',
        value: atendidosHoy.toString(),
        subtitle: 'Esta hora: $atendidosHora turnos',
      ),
    ];
  }

  Widget _buildStatCard({
    required IconData icon,
    required Color color,
    required String label,
    required String value,
    required String subtitle,
    bool monospace = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B).withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: color.withValues(alpha: 0.25), width: 1.5),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 36),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.65),
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 54,
                fontWeight: FontWeight.w900,
                fontFamily: monospace ? 'monospace' : null,
                height: 1.05,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.6),
              fontSize: 13,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildHourlyStrip(Map<String, dynamic> porHora) {
    final entries = porHora.entries.toList()
      ..sort((a, b) => (int.tryParse(a.key) ?? 0).compareTo(int.tryParse(b.key) ?? 0));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B).withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white10),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            const Text(
              'Por hora: ',
              style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(width: 8),
            ...entries.map((e) => Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Text(
                    '${e.key.padLeft(2, '0')}h: ${e.value}',
                    style: const TextStyle(color: Color(0xFF93C5FD), fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                )),
          ],
        ),
      ),
    );
  }

  Widget _buildDisconnectedView(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.wifi_off_rounded, color: Color(0xFFEF4444), size: 72),
          const SizedBox(height: 16),
          const Text(
            'Conectando al servidor...',
            style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Servidor: ${widget.queueManager.webSocketService.getServerIp()}',
            style: const TextStyle(color: Colors.white54, fontSize: 15),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _resetDeviceRole,
            icon: const Icon(Icons.arrow_back_rounded),
            label: const Text('Volver al menú'),
          ),
        ],
      ),
    );
  }
}
