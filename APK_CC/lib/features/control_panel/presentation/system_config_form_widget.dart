import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import '../../../core/models/system_config.dart';
import '../../../core/services/queue_manager.dart';
import '../../../theme/app_colors.dart';

/// Pestaña de parametrización total del sistema dentro del Panel de Control.
/// Permite habilitar/deshabilitar pantallas, módulos operativos, mostradores
/// e identidad del cliente sin modificar código.
class SystemConfigFormWidget extends StatefulWidget {
  final QueueManager queueManager;

  const SystemConfigFormWidget({super.key, required this.queueManager});

  @override
  State<SystemConfigFormWidget> createState() => _SystemConfigFormWidgetState();
}

class _SystemConfigFormWidgetState extends State<SystemConfigFormWidget> {
  static const Color _systemTeal = Color(0xFF0D9488);
  static const Color _systemSlate = Color(0xFF475569);

  static const List<Map<String, String>> _presetColors = [
    {'name': 'Índigo', 'hex': '4F46E5'},
    {'name': 'Azul Rey', 'hex': '24306E'},
    {'name': 'Teal', 'hex': '0D9488'},
    {'name': 'Rojo Retail', 'hex': 'D32F2F'},
    {'name': 'Naranja', 'hex': 'EA580C'},
    {'name': 'Violeta', 'hex': '7C3AED'},
    {'name': 'Esmeralda', 'hex': '059669'},
    {'name': 'Grafito', 'hex': '334155'},
  ];

  late final TextEditingController _appTitleController;
  late final TextEditingController _storeNameController;
  late final TextEditingController _maxTicketController;
  late final TextEditingController _lockSecondsController;
  String _lastSyncedHash = '';

  @override
  void initState() {
    super.initState();
    final cfg = widget.queueManager.systemConfigNotifier.value;
    _appTitleController = TextEditingController(text: cfg.appTitle);
    _storeNameController = TextEditingController(text: cfg.storeName);
    _maxTicketController = TextEditingController(text: cfg.maxTicketNumber.toString());
    _lockSecondsController = TextEditingController(text: cfg.callLockSeconds.toString());
    _lastSyncedHash = '${cfg.appTitle}|${cfg.storeName}|${cfg.maxTicketNumber}|${cfg.callLockSeconds}';
  }

  @override
  void dispose() {
    _appTitleController.dispose();
    _storeNameController.dispose();
    _maxTicketController.dispose();
    _lockSecondsController.dispose();
    super.dispose();
  }

  void _syncControllersIfChanged(SystemConfig cfg) {
    final hash = '${cfg.appTitle}|${cfg.storeName}|${cfg.maxTicketNumber}|${cfg.callLockSeconds}';
    if (hash != _lastSyncedHash) {
      _lastSyncedHash = hash;
      _appTitleController.text = cfg.appTitle;
      _storeNameController.text = cfg.storeName;
      _maxTicketController.text = cfg.maxTicketNumber.toString();
      _lockSecondsController.text = cfg.callLockSeconds.toString();
    }
  }

  Future<String?> _askAdminPinIfNeeded(SystemConfig cfg) async {
    if (!cfg.hasAdminPin) return null;
    final ctrl = TextEditingController();
    return await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirmar con PIN de Administrador'),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'PIN',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
  }

  Future<void> _updateConfig(SystemConfig current, Map<String, dynamic> patch) async {
    String? pin;
    if (current.hasAdminPin) {
      pin = await _askAdminPinIfNeeded(current);
      if (pin == null) return;
    }
    widget.queueManager.updateSystemConfig(patch, adminPin: pin);
    HapticFeedback.selectionClick();
  }

  Future<void> _saveIdentity(SystemConfig cfg) async {
    final maxT = int.tryParse(_maxTicketController.text.trim()) ?? 99;
    final lockS = int.tryParse(_lockSecondsController.text.trim()) ?? 2;
    await _updateConfig(cfg, {
      'appTitle': _appTitleController.text.trim().isEmpty
          ? 'TurneroKLK'
          : _appTitleController.text.trim(),
      'storeName': _storeNameController.text.trim().isEmpty
          ? 'Turnero KLK'
          : _storeNameController.text.trim(),
      'maxTicketNumber': maxT.clamp(9, 999),
      'callLockSeconds': lockS.clamp(0, 30),
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Identidad y parámetros actualizados'),
        backgroundColor: Color(0xFF10B981),
      ),
    );
  }

  Future<void> _applyPrimaryHex(SystemConfig cfg, String hex) async {
    final cleanHex = hex.trim().replaceFirst('#', '').toUpperCase();
    if (cleanHex.length != 6) return;
    String? pin;
    if (cfg.hasAdminPin) {
      pin = await _askAdminPinIfNeeded(cfg);
      if (pin == null) return;
    }
    widget.queueManager.updateGlobalColors({'primaryColor': cleanHex});
    widget.queueManager.updateSystemConfig({'primaryColor': cleanHex}, adminPin: pin);
    HapticFeedback.selectionClick();
  }

  void _openColorPickerDialog(SystemConfig cfg) {
    Color pickerColor = AppColors.primary;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Elegir Color Principal'),
        content: SingleChildScrollView(
          child: ColorPicker(
            pickerColor: pickerColor,
            onColorChanged: (c) => pickerColor = c,
            enableAlpha: false,
            labelTypes: const [],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () {
              final hex = (pickerColor.toARGB32() & 0xFFFFFF)
                  .toRadixString(16)
                  .padLeft(6, '0')
                  .toUpperCase();
              Navigator.pop(ctx);
              _applyPrimaryHex(cfg, hex);
            },
            child: const Text('Aplicar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SystemConfig>(
      valueListenable: widget.queueManager.systemConfigNotifier,
      builder: (context, cfg, _) {
        _syncControllersIfChanged(cfg);
        final bool lockedByEnv = cfg.envForceOverrides;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (lockedByEnv)
                    Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFF59E0B)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.lock_outline_rounded, color: Color(0xFFD97706)),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'ENV_FORCE_OVERRIDES=true en .env: Las banderas de pantallas y módulos están bloqueadas por el archivo .env del servidor.',
                              style: TextStyle(
                                color: Color(0xFF92400E),
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // 1. IDENTIDAD Y PARÁMETROS GENERALES
                  _sectionCard(
                    title: 'Identidad del Cliente y Parámetros',
                    icon: Icons.store_rounded,
                    color: AppColors.primary,
                    child: Column(
                      children: [
                        TextField(
                          controller: _appTitleController,
                          decoration: const InputDecoration(
                            labelText: 'Título del Sistema',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _storeNameController,
                          decoration: const InputDecoration(
                            labelText: 'Nombre Visible de la Tienda / Cliente',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _maxTicketController,
                                keyboardType: TextInputType.number,
                                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                decoration: const InputDecoration(
                                  labelText: 'Turno Máximo (99 o 999)',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextField(
                                controller: _lockSecondsController,
                                keyboardType: TextInputType.number,
                                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                decoration: const InputDecoration(
                                  labelText: 'Bloqueo Anti-Colisión (seg)',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Align(
                          alignment: Alignment.centerRight,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () => _saveIdentity(cfg),
                            icon: const Icon(Icons.save_rounded),
                            label: const Text('Guardar Parámetros'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 1B. COLOR PRINCIPAL GLOBAL (Todas las pantallas excepto Visor LED)
                  _sectionCard(
                    title: 'Color Principal Global (Excepto Visor LED)',
                    icon: Icons.palette_rounded,
                    color: AppColors.primary,
                    trailing: TextButton.icon(
                      onPressed: () => _openColorPickerDialog(cfg),
                      icon: const Icon(Icons.colorize_rounded),
                      label: const Text('Personalizar'),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.black12),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Color actual: #${AppColors.primaryHex} — Se aplica en Kiosco, Panel, Estadísticas, Seguimiento y Publicidad.',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: _systemSlate,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: _presetColors.map((preset) {
                            final hex = preset['hex']!;
                            final color = AppColors.parseHex(hex);
                            final isSelected = AppColors.primaryHex == hex;
                            return InkWell(
                              onTap: () => _applyPrimaryHex(cfg, hex),
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? color.withValues(alpha: 0.12)
                                      : const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: isSelected ? color : Colors.black12,
                                    width: isSelected ? 2 : 1,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CircleAvatar(backgroundColor: color, radius: 9),
                                    const SizedBox(width: 6),
                                    Text(
                                      preset['name']!,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: isSelected
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: _systemSlate,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 2. PANTALLAS HABILITADAS
                  _sectionCard(
                    title: 'Pantallas Habilitadas (.env + Sistema)',
                    icon: Icons.desktop_windows_rounded,
                    color: _systemTeal,
                    child: Column(
                      children: [
                        _screenSwitch(
                          cfg,
                          lockedByEnv,
                          'Kiosco Digital',
                          'Registro de clientes y emisión de tickets',
                          'kiosk',
                          cfg.screens.kiosk,
                        ),
                        _screenSwitch(
                          cfg,
                          lockedByEnv,
                          'Visor LED / TV Turnos',
                          'Pantalla pública de llamado de turnos',
                          'led',
                          cfg.screens.led,
                        ),
                        _screenSwitch(
                          cfg,
                          lockedByEnv,
                          'Panel de Control',
                          'Operación, áreas, mostradores y configuración',
                          'control',
                          cfg.screens.control,
                        ),
                        _screenSwitch(
                          cfg,
                          lockedByEnv,
                          'Publicidad',
                          'Categorías y carruseles multimedia',
                          'publicidad',
                          cfg.screens.publicidad,
                        ),
                        _screenSwitch(
                          cfg,
                          lockedByEnv,
                          'TV Estadísticas en Vivo',
                          'Monitor de tiempos de atención, espera y cola',
                          'tvStats',
                          cfg.screens.tvStats,
                        ),
                        _screenSwitch(
                          cfg,
                          lockedByEnv,
                          'Seguimiento Detallado',
                          'Resumen por etapas (Pedido, Factura, Despacho)',
                          'seguimientoDetallado',
                          cfg.screens.seguimientoDetallado,
                        ),
                        _screenSwitch(
                          cfg,
                          lockedByEnv,
                          'Seguimiento por Pedido',
                          'Detalle cliente por cliente desde ticket a despacho',
                          'seguimientoPedidos',
                          cfg.screens.seguimientoPedidos,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 3. MÓDULOS OPERATIVOS
                  _sectionCard(
                    title: 'Módulos y Comportamiento Operativo',
                    icon: Icons.tune_rounded,
                    color: const Color(0xFF8B5CF6),
                    child: Column(
                      children: [
                        _featureSwitch(
                          cfg,
                          lockedByEnv,
                          'Vitrina de Productos en TV',
                          'Carruseles laterales de productos en Visor LED',
                          'vitrina',
                          cfg.features.vitrina,
                        ),
                        _featureSwitch(
                          cfg,
                          lockedByEnv,
                          'Mostradores / Cajas',
                          'Permite al vendedor elegir mostrador y anunciarlo',
                          'mostradores',
                          cfg.features.mostradores,
                        ),
                        _featureSwitch(
                          cfg,
                          lockedByEnv,
                          'Solicitar Cédula en Kiosco',
                          'Si se desactiva, el Kiosco emite turnos con un toque',
                          'cedulaKiosk',
                          cfg.features.cedulaKiosk,
                        ),
                        _featureSwitch(
                          cfg,
                          lockedByEnv,
                          'Botón de Turno Rápido',
                          'Opción de emitir turno sin cédula en Kiosco',
                          'turnoRapido',
                          cfg.features.turnoRapido,
                        ),
                        _featureSwitch(
                          cfg,
                          lockedByEnv,
                          'Pausa Global del Sistema',
                          'Permite pausar la recepción de turnos temporalmente',
                          'pausaSistema',
                          cfg.features.pausaSistema,
                        ),
                        _featureSwitch(
                          cfg,
                          lockedByEnv,
                          'Mostrar Cliente / Cédula en Visor LED',
                          'Muestra datos del cliente debajo del número de turno',
                          'showClientOnLed',
                          cfg.features.showClientOnLed,
                        ),
                        _featureSwitch(
                          cfg,
                          lockedByEnv,
                          'Mostrar Mostrador en Visor LED',
                          'Resalta el mostrador que llama el turno en TV',
                          'showMostradorOnLed',
                          cfg.features.showMostradorOnLed,
                        ),
                        _featureSwitch(
                          cfg,
                          lockedByEnv,
                          'Auto-avance al Finalizar Turno',
                          'Llama al siguiente automáticamente 3s después de atender',
                          'autoAvanceMostrador',
                          cfg.features.autoAvanceMostrador,
                        ),
                        ListTile(
                          leading: Icon(
                            Icons.storage_rounded,
                            color: cfg.features.dbEnabled
                                ? AppColors.success
                                : _systemSlate,
                          ),
                          title: const Text(
                            'Integración SQL Server (KLKPOS)',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            cfg.features.dbEnabled
                                ? 'ACTIVA desde .env (DB_ENABLED=true)'
                                : 'DESACTIVADA en .env — operando en modo local autónomo',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 4. RESUMEN DE MOSTRADORES POR ÁREA
                  _sectionCard(
                    title: 'Mostradores por Área',
                    icon: Icons.storefront_rounded,
                    color: const Color(0xFFEA580C),
                    child: ValueListenableBuilder<List<dynamic>>(
                      valueListenable: widget.queueManager.areasNotifier,
                      builder: (context, areas, _) {
                        return ValueListenableBuilder<List<dynamic>>(
                          valueListenable: widget.queueManager.mostradoresNotifier,
                          builder: (context, _, _) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Los mostradores se crean y administran dentro de cada área en la pestaña ÁREAS (si un área no tiene mostradores creados, utiliza 1 por defecto).',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: _systemSlate,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                ...areas.map((a) {
                                  final areaId = a['id']?.toString() ?? '';
                                  final areaNombre = a['nombre']?.toString() ?? '';
                                  final mostradoresArea =
                                      widget.queueManager.getMostradoresForArea(areaId);
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Icon(Icons.location_on_rounded,
                                            color: Color(0xFFEA580C), size: 18),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                areaNombre,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 15,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 6,
                                                children: mostradoresArea
                                                    .map((m) => Chip(
                                                          label: Text(
                                                            m['nombre']?.toString() ?? '',
                                                            style: const TextStyle(
                                                              fontSize: 13,
                                                              fontWeight: FontWeight.w600,
                                                            ),
                                                          ),
                                                          visualDensity:
                                                              VisualDensity.compact,
                                                        ))
                                                    .toList(),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }),
                              ],
                            );
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 5. RESTAURAR DESDE .ENV
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.error,
                      side: BorderSide(color: AppColors.error.withValues(alpha: 0.5)),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Restaurar desde .env'),
                          content: const Text(
                            '¿Deseas restablecer la configuración de pantallas y módulos a los valores iniciales del archivo .env del servidor?',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('Cancelar'),
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.error,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('Restaurar'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed == true) {
                        final pin = await _askAdminPinIfNeeded(cfg);
                        if (cfg.hasAdminPin && pin == null) return;
                        widget.queueManager.resetSystemConfig(adminPin: pin);
                      }
                    },
                    icon: const Icon(Icons.settings_backup_restore_rounded),
                    label: const Text('Restaurar configuración inicial desde .env'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required Color color,
    required Widget child,
    Widget? trailing,
  }) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: _systemSlate.withValues(alpha: 0.14)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                ),
                if (trailing != null) trailing,
              ],
            ),
            const Divider(height: 22),
            child,
          ],
        ),
      ),
    );
  }

  Widget _screenSwitch(
    SystemConfig cfg,
    bool locked,
    String title,
    String subtitle,
    String keyName,
    bool value,
  ) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 13.5)),
      value: value,
      activeThumbColor: _systemTeal,
      onChanged: locked
          ? null
          : (val) => _updateConfig(cfg, {
                'screens': {keyName: val},
              }),
    );
  }

  Widget _featureSwitch(
    SystemConfig cfg,
    bool locked,
    String title,
    String subtitle,
    String keyName,
    bool value,
  ) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 13.5)),
      value: value,
      activeThumbColor: const Color(0xFF8B5CF6),
      onChanged: locked
          ? null
          : (val) => _updateConfig(cfg, {
                'features': {keyName: val},
              }),
    );
  }
}
