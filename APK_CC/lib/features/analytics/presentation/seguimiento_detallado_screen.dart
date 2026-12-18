import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/services/queue_manager.dart';
import '../../../core/services/role_service.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common/common_widgets.dart';
import '../../role_selection/presentation/role_selection_screen.dart';
import 'seguimiento_pedidos_screen.dart';

/// Pantalla de Seguimiento Detallado por Etapas (Material 3 + grilla 8px).
class SeguimientoDetalladoScreen extends StatefulWidget {
  final RoleService roleService;
  final QueueManager queueManager;

  const SeguimientoDetalladoScreen({
    super.key,
    required this.roleService,
    required this.queueManager,
  });

  @override
  State<SeguimientoDetalladoScreen> createState() =>
      _SeguimientoDetalladoScreenState();
}

class _SeguimientoDetalladoScreenState
    extends State<SeguimientoDetalladoScreen> {
  DateTime _selectedDate = DateTime.now();
  Map<String, dynamic>? _data;
  String _source = 'local';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  String get _formattedDate =>
      '${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}';

  Future<void> _fetchData() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final res =
          await widget.queueManager.fetchSeguimientoDetallado(_formattedDate);
      final List<dynamic> rows = res['data'] as List<dynamic>? ?? [];
      if (!mounted) return;
      setState(() {
        _source = res['source']?.toString() ?? 'local';
        _data = rows.isNotEmpty ? Map<String, dynamic>.from(rows.first) : null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2023),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
      _fetchData();
    }
  }

  void _backToHome() async {
    HapticFeedback.lightImpact();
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

  void _goToPedidos() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => SeguimientoPedidosScreen(
          roleService: widget.roleService,
          queueManager: widget.queueManager,
        ),
      ),
    );
  }

  String _formatTiempo(dynamic segundos) {
    if (segundos == null) return '--';
    final int totalSeg = (segundos as num).round();
    if (totalSeg < 60) return '${totalSeg}s';
    final int horas = totalSeg ~/ 3600;
    final int mins = (totalSeg % 3600) ~/ 60;
    final int segs = totalSeg % 60;
    if (horas > 0) {
      return segs > 0 ? '${horas}h ${mins}m ${segs}s' : '${horas}h ${mins}m';
    }
    return segs > 0 ? '${mins}m ${segs}s' : '${mins}m';
  }

  @override
  Widget build(BuildContext context) {
    final Color primary = Theme.of(context).colorScheme.primary;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool canViewPedidos = widget
        .queueManager.systemConfigNotifier.value.screens.seguimientoPedidos;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _backToHome();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: kIsWeb
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: _backToHome,
                  tooltip: 'Volver al menú',
                )
              : null,
        title: Row(
          children: [
            Flexible(
              child: Text(
                'Seguimiento Detallado',
                style: textTheme.titleLarge?.copyWith(color: primary),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            StatusBadge(
              label: _source == 'sql' ? 'SQL' : 'Local',
              color: _source == 'sql' ? AppColors.success : primary,
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: _pickDate,
            icon: Icon(Icons.calendar_today_rounded, size: 16, color: primary),
            label: Text(_formattedDate),
          ),
          IconButton(
            onPressed: _fetchData,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Actualizar',
          ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? EmptyStateWidget(
                    icon: Icons.error_outline_rounded,
                    title: 'Error cargando métricas',
                    subtitle: _error!,
                    actionLabel: 'Reintentar',
                    onAction: _fetchData,
                    accentColor: AppColors.error,
                  )
                : _data == null
                    ? EmptyStateWidget(
                        icon: Icons.bar_chart_rounded,
                        title: 'Sin datos disponibles',
                        subtitle:
                            'No hay registros para la fecha $_formattedDate.',
                        actionLabel: 'Consultar hoy',
                        onAction: () {
                          setState(() => _selectedDate = DateTime.now());
                          _fetchData();
                        },
                      )
                    : RefreshIndicator(
                        onRefresh: _fetchData,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final bool isWide = constraints.maxWidth >= 720;
                            return SingleChildScrollView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: Center(
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 1120),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _buildKpiGrid(context, isWide, primary),
                                      const SizedBox(height: AppSpacing.md),
                                      if (isWide)
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Expanded(
                                              child: _buildStageAveragesCard(
                                                context,
                                              ),
                                            ),
                                            const SizedBox(width: AppSpacing.md),
                                            Expanded(
                                              child: _buildTotalTimesCard(
                                                context,
                                                primary,
                                              ),
                                            ),
                                          ],
                                        )
                                      else ...[
                                        _buildStageAveragesCard(context),
                                        const SizedBox(height: AppSpacing.md),
                                        _buildTotalTimesCard(context, primary),
                                      ],
                                      if (canViewPedidos) ...[
                                        const SizedBox(height: AppSpacing.lg),
                                        ElevatedButton.icon(
                                          onPressed: _goToPedidos,
                                          icon: const Icon(
                                            Icons.list_alt_rounded,
                                          ),
                                          label: const Text(
                                            'Ver Seguimiento por Pedido',
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
      ),
    ),
    );
  }

  Widget _buildKpiGrid(BuildContext context, bool isWide, Color primary) {
    final cards = [
      _kpiCard(
        context,
        'Total Transacciones',
        '${_data!['TotalTransaccionesHoy'] ?? 0}',
        Icons.receipt_long_rounded,
        AppColors.info,
      ),
      _kpiCard(
        context,
        'Completados',
        '${_data!['TotalProcesosCompletosHoy'] ?? 0}',
        Icons.check_circle_rounded,
        AppColors.success,
      ),
      _kpiCard(
        context,
        'Incompletos',
        '${_data!['TotalProcesosIncompletosHoy'] ?? 0}',
        Icons.pending_actions_rounded,
        AppColors.warning,
      ),
      _kpiCard(
        context,
        '% Completados',
        '${_data!['PorcentajeCompletadosHoy'] ?? 0}%',
        Icons.pie_chart_rounded,
        primary,
      ),
    ];

    return GridView.count(
      crossAxisCount: isWide ? 4 : 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: AppSpacing.sm,
      mainAxisSpacing: AppSpacing.sm,
      mainAxisExtent: 126,
      children: cards,
    );
  }

  Widget _kpiCard(
    BuildContext context,
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    title,
                    style: textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(icon, color: color, size: 20),
              ],
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStageAveragesCard(BuildContext context) {
    final bool isLocal = _source == 'local';
    final int muestras = (_data!['MuestrasPromedio'] as num?)?.toInt() ?? 0;

    return SectionCard(
      title: 'Promedio por Etapa',
      subtitle: 'Basado en $muestras procesos completos',
      icon: Icons.schedule_rounded,
      accentColor: AppColors.info,
      child: Column(
        children: [
          _metricRow(
            context,
            isLocal ? 'Espera en Cola' : 'Pedido Móvil',
            _formatTiempo(_data!['PromedioTiempoPedidoSeg']),
          ),
          _metricRow(
            context,
            isLocal ? 'Atención en Mostrador' : 'Factura',
            _formatTiempo(_data!['PromedioTiempoFacturaSeg']),
          ),
          if (!isLocal) ...[
            _metricRow(
              context,
              'Despacho',
              _formatTiempo(_data!['PromedioTiempoDespachoSeg']),
            ),
            _metricRow(
              context,
              'Espera hacia Factura',
              _formatTiempo(_data!['PromedioEsperaFacturaSeg']),
            ),
            _metricRow(
              context,
              'Espera hacia Despacho',
              _formatTiempo(_data!['PromedioEsperaDespachoSeg']),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTotalTimesCard(BuildContext context, Color primary) {
    return SectionCard(
      title: 'Tiempos Totales del Proceso',
      subtitle: 'Desde inicio hasta cierre del proceso',
      icon: Icons.speed_rounded,
      accentColor: AppColors.success,
      child: Column(
        children: [
          _metricRow(
            context,
            'Promedio Total',
            _formatTiempo(_data!['PromedioTiempoTotalSeg']),
            highlightColor: primary,
          ),
          _metricRow(
            context,
            'Tiempo Mínimo',
            _formatTiempo(_data!['TiempoMinimoTotalSeg']),
            highlightColor: AppColors.success,
          ),
          _metricRow(
            context,
            'Tiempo Máximo',
            _formatTiempo(_data!['TiempoMaximoTotalSeg']),
            highlightColor: AppColors.error,
          ),
        ],
      ),
    );
  }

  Widget _metricRow(
    BuildContext context,
    String label,
    String value, {
    Color? highlightColor,
  }) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: textTheme.bodyMedium),
          Text(
            value,
            style: textTheme.titleMedium?.copyWith(
              color: highlightColor ?? AppColors.textPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
