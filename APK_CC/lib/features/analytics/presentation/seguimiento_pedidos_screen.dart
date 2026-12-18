import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/services/queue_manager.dart';
import '../../../core/services/role_service.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common/common_widgets.dart';
import '../../role_selection/presentation/role_selection_screen.dart';
import 'seguimiento_detallado_screen.dart';

/// Pantalla de Seguimiento por Pedido/Turno (Material 3, responsiva Web/APK).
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
      final res =
          await widget.queueManager.fetchSeguimientoPedidos(_formattedDate);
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
        final vend =
            (item['NombreVendedorPOS'] ?? item['NombreVendedorSAP'] ?? '')
                .toString()
                .toLowerCase();
        return nombre.contains(q) || cod.contains(q) || vend.contains(q);
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final Color primary = Theme.of(context).colorScheme.primary;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool canViewResumen = widget
        .queueManager.systemConfigNotifier.value.screens.seguimientoDetallado;

    final int totalCount = _data.length;
    final int completosCount =
        _data.where((d) => d['EstadoProceso'] == 'Proceso Completo').length;
    final int incompletosCount = totalCount - completosCount;
    final filtered = _filteredData;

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
                'Seguimiento por Pedido',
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
          if (canViewResumen)
            IconButton(
              tooltip: 'Ver resumen detallado',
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
              icon: Icon(Icons.bar_chart_rounded, color: primary),
            ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bool isWide = constraints.maxWidth >= 720;

            return Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1200),
                  child: Column(
                    children: [
                      _buildFilterBar(
                        totalCount,
                        completosCount,
                        incompletosCount,
                        isWide,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Expanded(
                        child: _loading
                            ? const Center(child: CircularProgressIndicator())
                            : _error != null
                                ? EmptyStateWidget(
                                    icon: Icons.error_outline_rounded,
                                    title: 'Error cargando pedidos',
                                    subtitle: _error!,
                                    actionLabel: 'Reintentar',
                                    onAction: _fetchData,
                                    accentColor: AppColors.error,
                                  )
                                : filtered.isEmpty
                                    ? const EmptyStateWidget(
                                        icon: Icons.assignment_outlined,
                                        title: 'Sin registros',
                                        subtitle:
                                            'No hay pedidos que coincidan con el filtro o la fecha seleccionada.',
                                      )
                                    : isWide
                                        ? _buildDesktopTable(filtered, primary)
                                        : _buildMobileList(filtered, primary),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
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
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        _filterChip('TODOS', 'Todos ($total)', AppColors.info),
        _filterChip('COMPLETOS', 'Completos ($completos)', AppColors.success),
        _filterChip('INCOMPLETOS', 'Incompletos ($incompletos)', AppColors.warning),
      ],
    );

    final searchBox = SizedBox(
      width: isWide ? 300 : double.infinity,
      child: TextFormField(
        decoration: const InputDecoration(
          hintText: 'Buscar cliente, cédula o vendedor...',
          prefixIcon: Icon(Icons.search_rounded, size: 20),
          isDense: true,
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
        const SizedBox(height: AppSpacing.sm),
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
          color: selected ? Colors.white : AppColors.textPrimary,
          fontWeight: FontWeight.w700,
        ),
      ),
      selected: selected,
      selectedColor: color,
      onSelected: (_) => setState(() => _filtro = key),
    );
  }

  Widget _buildDesktopTable(List<Map<String, dynamic>> items, Color primary) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.vertical,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowColor: WidgetStateProperty.all(AppColors.background),
            columns: const [
              DataColumn(label: Text('Cliente', style: TextStyle(fontWeight: FontWeight.w800))),
              DataColumn(label: Text('Cédula / RIF', style: TextStyle(fontWeight: FontWeight.w800))),
              DataColumn(label: Text('Vendedor / Mostrador', style: TextStyle(fontWeight: FontWeight.w800))),
              DataColumn(label: Text('Ticket', style: TextStyle(fontWeight: FontWeight.w800))),
              DataColumn(label: Text('Pedido', style: TextStyle(fontWeight: FontWeight.w800))),
              DataColumn(label: Text('Factura', style: TextStyle(fontWeight: FontWeight.w800))),
              DataColumn(label: Text('Despacho', style: TextStyle(fontWeight: FontWeight.w800))),
              DataColumn(label: Text('Estado', style: TextStyle(fontWeight: FontWeight.w800))),
              DataColumn(label: Text('Total', style: TextStyle(fontWeight: FontWeight.w800))),
            ],
            rows: items.map((row) {
              final bool completo = row['EstadoProceso'] == 'Proceso Completo';
              return DataRow(cells: [
                DataCell(Text(
                  row['NomCliente']?.toString() ?? 'CLIENTE',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                )),
                DataCell(Text(row['CodCliente']?.toString() ?? '--')),
                DataCell(Text(row['NombreVendedorPOS']?.toString() ??
                    row['NombreVendedorSAP']?.toString() ??
                    '--')),
                DataCell(Text(_formatTimeOnly(row['HoraInicioTicketAtencion']))),
                DataCell(Text(_formatTiempo(row['TiempoPedidoSeg']))),
                DataCell(Text(_formatTiempo(row['TiempoFacturaSeg']))),
                DataCell(Text(_formatTiempo(row['TiempoDespachoSeg']))),
                DataCell(StatusBadge(
                  label: row['EstadoProceso']?.toString() ?? '--',
                  color: completo ? AppColors.success : AppColors.warning,
                )),
                DataCell(Text(
                  _formatTiempo(row['TiempoTotalProcesoSeg']),
                  style: TextStyle(fontWeight: FontWeight.w800, color: primary),
                )),
              ]);
            }).toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildMobileList(List<Map<String, dynamic>> items, Color primary) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    return ListView.separated(
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, index) {
        final row = items[index];
        final bool completo = row['EstadoProceso'] == 'Proceso Completo';
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        row['NomCliente']?.toString() ?? 'CLIENTE',
                        style: textTheme.titleMedium,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    StatusBadge(
                      label: row['EstadoProceso']?.toString() ?? '--',
                      color: completo ? AppColors.success : AppColors.warning,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Cédula/RIF: ${row['CodCliente'] ?? '--'}  •  Vendedor: ${row['NombreVendedorPOS'] ?? row['NombreVendedorSAP'] ?? '--'}',
                  style: textTheme.bodySmall,
                ),
                const Divider(height: AppSpacing.md),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _miniTag(context, 'Pedido', _formatTiempo(row['TiempoPedidoSeg']), primary),
                    _miniTag(context, 'Factura', _formatTiempo(row['TiempoFacturaSeg']), primary),
                    _miniTag(context, 'Despacho', _formatTiempo(row['TiempoDespachoSeg']), primary),
                    _miniTag(
                      context,
                      'Total',
                      _formatTiempo(row['TiempoTotalProcesoSeg']),
                      primary,
                      highlight: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _miniTag(
    BuildContext context,
    String label,
    String value,
    Color primary, {
    bool highlight = false,
  }) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: textTheme.bodySmall),
        Text(
          value,
          style: textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w800,
            color: highlight ? primary : AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}
