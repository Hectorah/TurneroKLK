import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/services/queue_manager.dart';
import '../../../core/services/role_service.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../role_selection/presentation/role_selection_screen.dart';
import 'seguimiento_detallado_screen.dart';

/// Pantalla de Seguimiento por Pedido/Turno (migrada de Turnero/SeguimientoPedidos.jsx).
/// Adaptativa: tabla completa en Web/Tablet y tarjetas detalladas en móvil/APK.
class SeguimientoPedidosScreen extends StatefulWidget {
  final RoleService roleService;
  final QueueManager queueManager;

  const SeguimientoPedidosScreen({
    super.key,
    required this.roleService,
    required this.queueManager,
  });

  @override
  State<SeguimientoPedidosScreen> createState() =>
      _SeguimientoPedidosScreenState();
}

class _SeguimientoPedidosScreenState extends State<SeguimientoPedidosScreen> {
  static const Color _systemStone = Color(0xFFF5F5F4);
  static const Color _systemIndigo = Color(0xFF4F46E5);
  static const Color _systemSlate = Color(0xFF475569);
  static const Color _systemTeal = Color(0xFF0D9488);

  DateTime _selectedDate = DateTime.now();
  List<Map<String, dynamic>> _data = [];
  String _source = 'local';
  String _filtro = 'TODOS';
  String _searchQuery = '';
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
      final res = await widget.queueManager.fetchSeguimientoPedidos(_formattedDate);
      final List<dynamic> rows = res['data'] as List<dynamic>? ?? [];
      if (!mounted) return;
      setState(() {
        _source = res['source']?.toString() ?? 'local';
        _data = rows.map((r) => Map<String, dynamic>.from(r)).toList();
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

  String _formatTimeOnly(dynamic val) {
    if (val == null) return '--';
    final dt = DateTime.tryParse(val.toString());
    if (dt == null) return val.toString();
    final local = dt.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}:${local.second.toString().padLeft(2, '0')}';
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

  List<Map<String, dynamic>> get _filteredData {
    return _data.where((item) {
      final estado = item['EstadoProceso']?.toString() ?? '';
      if (_filtro == 'COMPLETOS' && estado != 'Proceso Completo') return false;
      if (_filtro == 'INCOMPLETOS' && estado == 'Proceso Completo') return false;

      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.trim().toLowerCase();
        final nombre = (item['NomCliente'] ?? '').toString().toLowerCase();
        final cod = (item['CodCliente'] ?? '').toString().toLowerCase();
        final vend = (item['NombreVendedorPOS'] ?? item['NombreVendedorSAP'] ?? '')
            .toString()
            .toLowerCase();
        return nombre.contains(q) || cod.contains(q) || vend.contains(q);
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final bool isWide = context.isTabletOrTv;
    final bool canViewResumen = widget
        .queueManager.systemConfigNotifier.value.screens.seguimientoDetallado;

    final int totalCount = _data.length;
    final int completosCount =
        _data.where((d) => d['EstadoProceso'] == 'Proceso Completo').length;
    final int incompletosCount = totalCount - completosCount;
    final filtered = _filteredData;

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
            const Icon(Icons.assignment_rounded, color: Color(0xFF3B82F6)),
            const SizedBox(width: 8),
            const Flexible(
              child: Text(
                'Seguimiento por Pedido',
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
            onPressed: _fetchData,
            icon: const Icon(Icons.refresh_rounded, color: _systemSlate),
            tooltip: 'Actualizar',
          ),
          if (canViewResumen && isWide)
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
                      builder: (_) => SeguimientoDetalladoScreen(
                        roleService: widget.roleService,
                        queueManager: widget.queueManager,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.bar_chart_rounded, size: 18),
                label: const Text('Resumen'),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(isWide ? 20 : 12),
          child: Column(
            children: [
              _buildFilterBar(totalCount, completosCount, incompletosCount, isWide),
              const SizedBox(height: 12),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Center(child: Text(_error!, style: const TextStyle(color: Colors.red)))
                        : filtered.isEmpty
                            ? const Center(
                                child: Text(
                                  'No hay registros que coincidan con el filtro.',
                                  style: TextStyle(color: _systemSlate, fontSize: 15),
                                ),
                              )
                            : isWide
                                ? _buildDesktopTable(filtered)
                                : _buildMobileList(filtered),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterBar(
    int total,
    int completos,
    int incompletos,
    bool isWide,
  ) {
    final chips = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _filterChip('TODOS', 'Todos ($total)', const Color(0xFF3B82F6)),
        _filterChip('COMPLETOS', 'Completos ($completos)', const Color(0xFF10B981)),
        _filterChip('INCOMPLETOS', 'Incompletos ($incompletos)', const Color(0xFFF59E0B)),
      ],
    );

    final searchBox = SizedBox(
      width: isWide ? 280 : double.infinity,
      child: TextField(
        decoration: InputDecoration(
          hintText: 'Buscar cliente, cédula o vendedor...',
          prefixIcon: const Icon(Icons.search_rounded, size: 20),
          filled: true,
          fillColor: Colors.white,
          isDense: true,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: _systemSlate.withValues(alpha: 0.2)),
          ),
        ),
        onChanged: (v) => setState(() => _searchQuery = v),
      ),
    );

    if (isWide) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [chips, searchBox],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        chips,
        const SizedBox(height: 10),
        searchBox,
      ],
    );
  }

  Widget _filterChip(String key, String label, Color color) {
    final bool selected = _filtro == key;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          color: selected ? Colors.white : _systemSlate,
          fontWeight: FontWeight.w600,
        ),
      ),
      selected: selected,
      selectedColor: color,
      backgroundColor: Colors.white,
      onSelected: (_) => setState(() => _filtro = key),
    );
  }

  Widget _buildDesktopTable(List<Map<String, dynamic>> items) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: _systemSlate.withValues(alpha: 0.12)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.vertical,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowColor: WidgetStateProperty.all(const Color(0xFFF8FAFC)),
            columns: const [
              DataColumn(label: Text('Cliente', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Cédula / RIF', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Vendedor / Mostrador', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Ticket', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Pedido', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Factura', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Despacho', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Estado', style: TextStyle(fontWeight: FontWeight.bold))),
              DataColumn(label: Text('Tiempo Total', style: TextStyle(fontWeight: FontWeight.bold))),
            ],
            rows: items.map((row) {
              final bool completo = row['EstadoProceso'] == 'Proceso Completo';
              return DataRow(cells: [
                DataCell(Text(row['NomCliente']?.toString() ?? 'CLIENTE',
                    style: const TextStyle(fontWeight: FontWeight.w600))),
                DataCell(Text(row['CodCliente']?.toString() ?? '--')),
                DataCell(Text(row['NombreVendedorPOS']?.toString() ??
                    row['NombreVendedorSAP']?.toString() ??
                    '--')),
                DataCell(Text(_formatTimeOnly(row['HoraInicioTicketAtencion']))),
                DataCell(Text(_formatTiempo(row['TiempoPedidoSeg']))),
                DataCell(Text(_formatTiempo(row['TiempoFacturaSeg']))),
                DataCell(Text(_formatTiempo(row['TiempoDespachoSeg']))),
                DataCell(Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: completo
                        ? const Color(0xFF10B981).withValues(alpha: 0.12)
                        : const Color(0xFFF59E0B).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    row['EstadoProceso']?.toString() ?? '--',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: completo ? const Color(0xFF059669) : const Color(0xFFD97706),
                    ),
                  ),
                )),
                DataCell(Text(
                  _formatTiempo(row['TiempoTotalProcesoSeg']),
                  style: const TextStyle(fontWeight: FontWeight.bold, color: _systemIndigo),
                )),
              ]);
            }).toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildMobileList(List<Map<String, dynamic>> items) {
    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (context, index) {
        final row = items[index];
        final bool completo = row['EstadoProceso'] == 'Proceso Completo';
        return Card(
          elevation: 0,
          color: Colors.white,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: _systemSlate.withValues(alpha: 0.12)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        row['NomCliente']?.toString() ?? 'CLIENTE',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: completo
                            ? const Color(0xFF10B981).withValues(alpha: 0.12)
                            : const Color(0xFFF59E0B).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        row['EstadoProceso']?.toString() ?? '--',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: completo ? const Color(0xFF059669) : const Color(0xFFD97706),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Cédula/RIF: ${row['CodCliente'] ?? '--'}  •  Vendedor: ${row['NombreVendedorPOS'] ?? row['NombreVendedorSAP'] ?? '--'}',
                  style: TextStyle(fontSize: 12, color: _systemSlate.withValues(alpha: 0.8)),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _miniTag('Pedido', _formatTiempo(row['TiempoPedidoSeg'])),
                    _miniTag('Factura', _formatTiempo(row['TiempoFacturaSeg'])),
                    _miniTag('Despacho', _formatTiempo(row['TiempoDespachoSeg'])),
                    _miniTag('Total', _formatTiempo(row['TiempoTotalProcesoSeg']), highlight: true),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _miniTag(String label, String value, {bool highlight = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: _systemSlate.withValues(alpha: 0.7))),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: highlight ? _systemIndigo : const Color(0xFF0F172A),
          ),
        ),
      ],
    );
  }
}
