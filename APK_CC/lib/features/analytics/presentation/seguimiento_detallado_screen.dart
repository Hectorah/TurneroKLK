import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/services/queue_manager.dart';
import '../../../core/services/role_service.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../role_selection/presentation/role_selection_screen.dart';
import 'seguimiento_pedidos_screen.dart';

/// Pantalla de Seguimiento Detallado por Etapas (migrada de Turnero/SeguimientoDetallado.jsx).
/// Funciona con SQL Server (KLKPOS) si está habilitado, o con métricas locales del turnero.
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

class _SeguimientoDetalladoScreenState extends State<SeguimientoDetalladoScreen> {
  static const Color _systemStone = Color(0xFFF5F5F4);
  static const Color _systemIndigo = Color(0xFF4F46E5);
  static const Color _systemSlate = Color(0xFF475569);
  static const Color _systemTeal = Color(0xFF0D9488);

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
      final res = await widget.queueManager.fetchSeguimientoDetallado(_formattedDate);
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
    final bool isWide = context.isTabletOrTv;
    final bool canViewPedidos =
        widget.queueManager.systemConfigNotifier.value.screens.seguimientoPedidos;

    return Scaffold(
      backgroundColor: _systemStone,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 1,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: _systemSlate),
          onPressed: _backToHome,
          tooltip: 'Volver al menú',
        ),
        title: Row(
          children: [
            const Icon(Icons.bar_chart_rounded, color: Color(0xFFF59E0B)),
            const SizedBox(width: 8),
            const Flexible(
              child: Text(
                'Seguimiento Detallado',
                style: TextStyle(
                  color: _systemIndigo,
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: _source == 'sql'
                    ? _systemTeal.withValues(alpha: 0.12)
                    : _systemIndigo.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _source == 'sql' ? 'SQL Server' : 'Local',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: _source == 'sql' ? _systemTeal : _systemIndigo,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_today_rounded, size: 16, color: _systemIndigo),
            label: Text(
              _formattedDate,
              style: const TextStyle(color: _systemSlate, fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            onPressed: () {
              setState(() => _selectedDate = DateTime.now());
              _fetchData();
            },
            icon: const Icon(Icons.today_rounded, color: _systemTeal),
            tooltip: 'Hoy',
          ),
          IconButton(
            onPressed: _fetchData,
            icon: const Icon(Icons.refresh_rounded, color: _systemSlate),
            tooltip: 'Actualizar',
          ),
          if (canViewPedidos && isWide)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _systemIndigo,
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (_) => SeguimientoPedidosScreen(
                        roleService: widget.roleService,
                        queueManager: widget.queueManager,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.list_alt_rounded, size: 18),
                label: const Text('Ver por Pedido'),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? _buildErrorState()
                : _data == null
                    ? _buildEmptyState()
                    : RefreshIndicator(
                        onRefresh: _fetchData,
                        child: SingleChildScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.all(isWide ? 24 : 14),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1280),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildKpiGrid(isWide),
                                  const SizedBox(height: 18),
                                  if (isWide)
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Expanded(child: _buildStageAveragesCard()),
                                        const SizedBox(width: 18),
                                        Expanded(child: _buildTotalTimesCard()),
                                      ],
                                    )
                                  else ...[
                                    _buildStageAveragesCard(),
                                    const SizedBox(height: 14),
                                    _buildTotalTimesCard(),
                                  ],
                                  if (canViewPedidos && !isWide) ...[
                                    const SizedBox(height: 16),
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: _systemIndigo,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(vertical: 14),
                                      ),
                                      onPressed: () {
                                        Navigator.of(context).pushReplacement(
                                          MaterialPageRoute(
                                            builder: (_) => SeguimientoPedidosScreen(
                                              roleService: widget.roleService,
                                              queueManager: widget.queueManager,
                                            ),
                                          ),
                                        );
                                      },
                                      icon: const Icon(Icons.list_alt_rounded),
                                      label: const Text('Ver Seguimiento por Pedido'),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
      ),
    );
  }

  Widget _buildKpiGrid(bool isWide) {
    final cards = [
      _kpiCard(
        'Total Transacciones',
        '${_data!['TotalTransaccionesHoy'] ?? 0}',
        Icons.receipt_long_rounded,
        const Color(0xFF3B82F6),
      ),
      _kpiCard(
        'Completados',
        '${_data!['TotalProcesosCompletosHoy'] ?? 0}',
        Icons.check_circle_rounded,
        const Color(0xFF10B981),
      ),
      _kpiCard(
        'Incompletos',
        '${_data!['TotalProcesosIncompletosHoy'] ?? 0}',
        Icons.pending_actions_rounded,
        const Color(0xFFF59E0B),
      ),
      _kpiCard(
        '% Completados',
        '${_data!['PorcentajeCompletadosHoy'] ?? 0}%',
        Icons.pie_chart_rounded,
        _systemIndigo,
      ),
    ];

    if (isWide) {
      return Row(
        children: cards
            .map((c) => Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: c,
                  ),
                ))
            .toList(),
      );
    }

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 1.45,
      children: cards,
    );
  }

  Widget _kpiCard(String title, String value, IconData icon, Color color) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: color.withValues(alpha: 0.2), width: 1.2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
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
                    style: TextStyle(
                      color: _systemSlate.withValues(alpha: 0.8),
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
                Icon(icon, color: color, size: 22),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStageAveragesCard() {
    final bool isLocal = _source == 'local';
    final int muestras = (_data!['MuestrasPromedio'] as num?)?.toInt() ?? 0;

    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: _systemSlate.withValues(alpha: 0.12)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.schedule_rounded, color: Color(0xFF3B82F6)),
                const SizedBox(width: 8),
                const Text(
                  'Promedio por Etapa',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Basado en $muestras procesos completos',
              style: TextStyle(fontSize: 13, color: _systemSlate.withValues(alpha: 0.7)),
            ),
            const SizedBox(height: 16),
            _metricRow(
              isLocal ? 'Espera en Cola' : 'Pedido Móvil',
              _formatTiempo(_data!['PromedioTiempoPedidoSeg']),
            ),
            _metricRow(
              isLocal ? 'Atención en Mostrador' : 'Factura',
              _formatTiempo(_data!['PromedioTiempoFacturaSeg']),
            ),
            if (!isLocal) ...[
              _metricRow('Despacho', _formatTiempo(_data!['PromedioTiempoDespachoSeg'])),
              _metricRow('Espera hacia Factura', _formatTiempo(_data!['PromedioEsperaFacturaSeg'])),
              _metricRow('Espera hacia Despacho', _formatTiempo(_data!['PromedioEsperaDespachoSeg'])),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTotalTimesCard() {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: _systemSlate.withValues(alpha: 0.12)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.speed_rounded, color: _systemTeal),
                const SizedBox(width: 8),
                const Text(
                  'Tiempos Totales del Proceso',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Desde inicio hasta cierre del proceso',
              style: TextStyle(fontSize: 13, color: _systemSlate.withValues(alpha: 0.7)),
            ),
            const SizedBox(height: 16),
            _metricRow('Promedio Total', _formatTiempo(_data!['PromedioTiempoTotalSeg']),
                highlightColor: _systemIndigo),
            _metricRow('Tiempo Mínimo', _formatTiempo(_data!['TiempoMinimoTotalSeg']),
                highlightColor: const Color(0xFF10B981)),
            _metricRow('Tiempo Máximo', _formatTiempo(_data!['TiempoMaximoTotalSeg']),
                highlightColor: const Color(0xFFEF4444)),
          ],
        ),
      ),
    );
  }

  Widget _metricRow(String label, String value, {Color? highlightColor}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: _systemSlate.withValues(alpha: 0.1))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 15, color: _systemSlate, fontWeight: FontWeight.w500),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: highlightColor ?? const Color(0xFF0F172A),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded, color: Color(0xFFEF4444), size: 56),
            const SizedBox(height: 12),
            Text(
              _error ?? 'Error desconocido',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _systemSlate, fontSize: 15),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _fetchData,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return const Center(
      child: Text(
        'No hay datos disponibles para la fecha seleccionada.',
        style: TextStyle(color: _systemSlate, fontSize: 16),
      ),
    );
  }
}
