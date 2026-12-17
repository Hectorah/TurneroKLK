import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import '../../../core/models/system_config.dart';
import '../../../core/services/queue_manager.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common/common_widgets.dart';

/// Pestaña de parametrización total del sistema con revelación progresiva.
/// Agrupa identidad/apariencia, pantallas visibles, módulos operativos y parámetros avanzados.
class SystemConfigFormWidget extends StatefulWidget {
  final QueueManager queueManager;

  const SystemConfigFormWidget({super.key, required this.queueManager});

  @override
  State<SystemConfigFormWidget> createState() => _SystemConfigFormWidgetState();
}

class _SystemConfigFormWidgetState extends State<SystemConfigFormWidget> {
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

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _appTitleController;
  late final TextEditingController _storeNameController;
  late final TextEditingController _maxTicketController;
  late final TextEditingController _lockSecondsController;
  String _lastSyncedHash = '';
  bool _savingParams = false;

  @override
  void initState() {
    super.initState();
    final cfg = widget.queueManager.systemConfigNotifier.value;
    _appTitleController = TextEditingController(text: cfg.appTitle);
    _storeNameController = TextEditingController(text: cfg.storeName);
    _maxTicketController = TextEditingController(text: cfg.maxTicketNumber.toString());
    _lockSecondsController = TextEditingController(text: cfg.callLockSeconds.toString());
    _lastSyncedHash =
        '${cfg.appTitle}|${cfg.storeName}|${cfg.maxTicketNumber}|${cfg.callLockSeconds}';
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
    final hash =
        '${cfg.appTitle}|${cfg.storeName}|${cfg.maxTicketNumber}|${cfg.callLockSeconds}';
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
        title: const Text('PIN de Administrador'),
        content: TextFormField(
          controller: ctrl,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Ingresa el PIN para confirmar',
            prefixIcon: Icon(Icons.lock_outline_rounded),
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
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _savingParams = true);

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
    setState(() => _savingParams = false);
    AppSnackBar.show(
      context,
      message: 'Identidad y parámetros guardados correctamente.',
      type: AppFeedbackType.success,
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
    final Color primary = Theme.of(context).colorScheme.primary;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return ValueListenableBuilder<SystemConfig>(
      valueListenable: widget.queueManager.systemConfigNotifier,
      builder: (context, cfg, _) {
        _syncControllersIfChanged(cfg);
        final bool lockedByEnv = cfg.envForceOverrides;

        return SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (lockedByEnv)
                      Container(
                        margin: const EdgeInsets.only(bottom: AppSpacing.md),
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: AppColors.warningSoft,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          border: Border.all(
                            color: AppColors.warning.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.lock_outline_rounded,
                                color: AppColors.warning),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                'ENV_FORCE_OVERRIDES=true en .env: Las banderas de pantallas y módulos están bloqueadas por el servidor.',
                                style: textTheme.bodySmall?.copyWith(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // 1. IDENTIDAD Y COLOR PRINCIPAL
                    SectionCard(
                      title: 'Identidad y Apariencia Global',
                      subtitle:
                          'Nombre del cliente y color principal (excepto Visor LED)',
                      icon: Icons.palette_rounded,
                      accentColor: primary,
                      trailing: TextButton.icon(
                        onPressed: () => _openColorPickerDialog(cfg),
                        icon: const Icon(Icons.colorize_rounded, size: 18),
                        label: const Text('Personalizar'),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final isWide = constraints.maxWidth >= 600;
                              if (isWide) {
                                return Row(
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        controller: _appTitleController,
                                        decoration: const InputDecoration(
                                          labelText: 'Título del Sistema',
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    Expanded(
                                      child: TextFormField(
                                        controller: _storeNameController,
                                        decoration: const InputDecoration(
                                          labelText: 'Nombre Visible del Cliente',
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              }
                              return Column(
                                children: [
                                  TextFormField(
                                    controller: _appTitleController,
                                    decoration: const InputDecoration(
                                      labelText: 'Título del Sistema',
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  TextFormField(
                                    controller: _storeNameController,
                                    decoration: const InputDecoration(
                                      labelText: 'Nombre Visible del Cliente',
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Row(
                            children: [
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.sm),
                                  border: Border.all(color: AppColors.border),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  'Color activo: #${AppColors.primaryHex}',
                                  style: textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            spacing: AppSpacing.xs,
                            runSpacing: AppSpacing.xs,
                            children: _presetColors.map((preset) {
                              final hex = preset['hex']!;
                              final color = AppColors.parseHex(hex);
                              final isSelected = AppColors.primaryHex == hex;
                              return ChoiceChip(
                                selected: isSelected,
                                selectedColor: color.withValues(alpha: 0.16),
                                side: BorderSide(
                                  color: isSelected ? color : AppColors.border,
                                  width: isSelected ? 1.8 : 1,
                                ),
                                avatar: CircleAvatar(
                                  backgroundColor: color,
                                  radius: 8,
                                ),
                                label: Text(preset['name']!),
                                onSelected: (_) => _applyPrimaryHex(cfg, hex),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Align(
                            alignment: Alignment.centerRight,
                            child: ElevatedButton.icon(
                              onPressed: _savingParams
                                  ? null
                                  : () => _saveIdentity(cfg),
                              icon: _savingParams
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.save_rounded),
                              label: Text(
                                  _savingParams ? 'Guardando...' : 'Guardar Identidad'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),

                    // 2. PANTALLAS HABILITADAS
                    SectionCard(
                      title: 'Pantallas Visibles',
                      subtitle:
                          'Activa o desactiva roles del menú inicial (.env + sistema)',
                      icon: Icons.desktop_windows_rounded,
                      accentColor: const Color(0xFF0D9488),
                      child: Column(
                        children: [
                          _screenSwitch(
                            cfg,
                            lockedByEnv,
                            Icons.point_of_sale_rounded,
                            'Kiosco Digital',
                            'Registro de clientes y emisión de tickets',
                            'kiosk',
                            cfg.screens.kiosk,
                          ),
                          _screenSwitch(
                            cfg,
                            lockedByEnv,
                            Icons.tv_rounded,
                            'Visor LED / TV Turnos',
                            'Pantalla pública de llamado de turnos',
                            'led',
                            cfg.screens.led,
                          ),
                          _screenSwitch(
                            cfg,
                            lockedByEnv,
                            Icons.tune_rounded,
                            'Panel de Control',
                            'Operación, áreas, mostradores y configuración',
                            'control',
                            cfg.screens.control,
                          ),
                          _screenSwitch(
                            cfg,
                            lockedByEnv,
                            Icons.campaign_rounded,
                            'Publicidad',
                            'Categorías y carruseles multimedia',
                            'publicidad',
                            cfg.screens.publicidad,
                          ),
                          _screenSwitch(
                            cfg,
                            lockedByEnv,
                            Icons.trending_up_rounded,
                            'TV Estadísticas en Vivo',
                            'Monitor de tiempos de atención, espera y cola',
                            'tvStats',
                            cfg.screens.tvStats,
                          ),
                          _screenSwitch(
                            cfg,
                            lockedByEnv,
                            Icons.bar_chart_rounded,
                            'Seguimiento Detallado',
                            'Resumen por etapas (Pedido, Factura, Despacho)',
                            'seguimientoDetallado',
                            cfg.screens.seguimientoDetallado,
                          ),
                          _screenSwitch(
                            cfg,
                            lockedByEnv,
                            Icons.assignment_rounded,
                            'Seguimiento por Pedido',
                            'Detalle cliente por cliente desde ticket a despacho',
                            'seguimientoPedidos',
                            cfg.screens.seguimientoPedidos,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),

                    // 3. MÓDULOS OPERATIVOS (REVELACIÓN PROGRESIVA)
                    SectionCard(
                      title: 'Módulos Operativos',
                      subtitle:
                          'Comportamiento de Kiosco, Visor LED y mostradores',
                      icon: Icons.extension_rounded,
                      accentColor: const Color(0xFF7C3AED),
                      collapsible: true,
                      initiallyExpanded: false,
                      child: Column(
                        children: [
                          _featureSwitch(
                            cfg,
                            lockedByEnv,
                            Icons.view_carousel_rounded,
                            'Vitrina de Productos en TV',
                            'Carruseles laterales de productos en Visor LED',
                            'vitrina',
                            cfg.features.vitrina,
                          ),
                          _featureSwitch(
                            cfg,
                            lockedByEnv,
                            Icons.storefront_rounded,
                            'Mostradores / Cajas',
                            'Permite al vendedor elegir mostrador y anunciarlo',
                            'mostradores',
                            cfg.features.mostradores,
                          ),
                          _featureSwitch(
                            cfg,
                            lockedByEnv,
                            Icons.badge_rounded,
                            'Solicitar Cédula en Kiosco',
                            'Si se desactiva, el Kiosco emite turnos con un toque',
                            'cedulaKiosk',
                            cfg.features.cedulaKiosk,
                          ),
                          _featureSwitch(
                            cfg,
                            lockedByEnv,
                            Icons.flash_on_rounded,
                            'Botón de Turno Rápido',
                            'Opción de emitir turno sin cédula en Kiosco',
                            'turnoRapido',
                            cfg.features.turnoRapido,
                          ),
                          _featureSwitch(
                            cfg,
                            lockedByEnv,
                            Icons.pause_circle_outline_rounded,
                            'Pausa Global del Sistema',
                            'Permite pausar la recepción de turnos temporalmente',
                            'pausaSistema',
                            cfg.features.pausaSistema,
                          ),
                          _featureSwitch(
                            cfg,
                            lockedByEnv,
                            Icons.person_outline_rounded,
                            'Mostrar Cliente / Cédula en Visor LED',
                            'Muestra datos del cliente debajo del número de turno',
                            'showClientOnLed',
                            cfg.features.showClientOnLed,
                          ),
                          _featureSwitch(
                            cfg,
                            lockedByEnv,
                            Icons.point_of_sale_rounded,
                            'Mostrar Mostrador en Visor LED',
                            'Resalta el mostrador que llama el turno en TV',
                            'showMostradorOnLed',
                            cfg.features.showMostradorOnLed,
                          ),
                          _featureSwitch(
                            cfg,
                            lockedByEnv,
                            Icons.fast_forward_rounded,
                            'Auto-avance al Finalizar Turno',
                            'Llama al siguiente automáticamente 3s después de atender',
                            'autoAvanceMostrador',
                            cfg.features.autoAvanceMostrador,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),

                    // 4. PARÁMETROS TÉCNICOS Y RESUMEN (REVELACIÓN PROGRESIVA)
                    SectionCard(
                      title: 'Ajustes Técnicos y Base de Datos',
                      subtitle:
                          'Numeración máxima, anti-colisión, mostradores y respaldo .env',
                      icon: Icons.settings_applications_rounded,
                      accentColor: AppColors.secondary,
                      collapsible: true,
                      initiallyExpanded: false,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: _maxTicketController,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                  ],
                                  decoration: const InputDecoration(
                                    labelText: 'Turno Máximo (99 o 999)',
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: TextFormField(
                                  controller: _lockSecondsController,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                  ],
                                  decoration: const InputDecoration(
                                    labelText: 'Bloqueo Anti-Colisión (seg)',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Align(
                            alignment: Alignment.centerRight,
                            child: ElevatedButton.icon(
                              onPressed: () => _saveIdentity(cfg),
                              icon: const Icon(Icons.save_rounded),
                              label: const Text('Guardar Parámetros'),
                            ),
                          ),
                          const Divider(),
                          SettingInfoTile(
                            icon: Icons.storage_rounded,
                            iconColor: cfg.features.dbEnabled
                                ? AppColors.success
                                : AppColors.textMuted,
                            title: 'Integración SQL Server (KLKPOS)',
                            subtitle: cfg.features.dbEnabled
                                ? 'Activa desde .env (DB_ENABLED=true)'
                                : 'Desactivada en .env — operando en modo local',
                            trailing: StatusBadge(
                              label: cfg.features.dbEnabled ? 'SQL' : 'Local',
                              color: cfg.features.dbEnabled
                                  ? AppColors.success
                                  : AppColors.textMuted,
                            ),
                          ),
                          const Divider(),
                          ValueListenableBuilder<List<dynamic>>(
                            valueListenable: widget.queueManager.areasNotifier,
                            builder: (context, areas, _) {
                              return ValueListenableBuilder<List<dynamic>>(
                                valueListenable:
                                    widget.queueManager.mostradoresNotifier,
                                builder: (context, _, _) {
                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Resumen de Mostradores por Área',
                                        style: textTheme.labelLarge,
                                      ),
                                      const SizedBox(height: AppSpacing.xs),
                                      ...areas.map((a) {
                                        final areaId = a['id']?.toString() ?? '';
                                        final areaNombre =
                                            a['nombre']?.toString() ?? '';
                                        final mostradoresArea = widget.queueManager
                                            .getMostradoresForArea(areaId);
                                        return Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: AppSpacing.xs,
                                          ),
                                          child: Text(
                                            '$areaNombre: ${mostradoresArea.map((m) => m['nombre']).join(', ')}',
                                            style: textTheme.bodySmall,
                                          ),
                                        );
                                      }),
                                    ],
                                  );
                                },
                              );
                            },
                          ),
                          const SizedBox(height: AppSpacing.md),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.error,
                              side: BorderSide(
                                color: AppColors.error.withValues(alpha: 0.5),
                              ),
                            ),
                            onPressed: () async {
                              final confirmed = await ConfirmDialog.show(
                                context,
                                title: 'Restaurar desde .env',
                                message:
                                    '¿Deseas restablecer pantallas, módulos y color principal a los valores del archivo .env?',
                                confirmLabel: 'Restaurar',
                                icon: Icons.settings_backup_restore_rounded,
                              );
                              if (confirmed) {
                                final pin = await _askAdminPinIfNeeded(cfg);
                                if (cfg.hasAdminPin && pin == null) return;
                                widget.queueManager.resetSystemConfig(adminPin: pin);
                              }
                            },
                            icon: const Icon(Icons.settings_backup_restore_rounded),
                            label: const Text(
                                'Restaurar configuración inicial desde .env'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _screenSwitch(
    SystemConfig cfg,
    bool locked,
    IconData icon,
    String title,
    String subtitle,
    String keyName,
    bool value,
  ) {
    return SettingSwitchTile(
      icon: icon,
      title: title,
      subtitle: subtitle,
      value: value,
      activeColor: const Color(0xFF0D9488),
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
    IconData icon,
    String title,
    String subtitle,
    String keyName,
    bool value,
  ) {
    return SettingSwitchTile(
      icon: icon,
      title: title,
      subtitle: subtitle,
      value: value,
      activeColor: const Color(0xFF7C3AED),
      onChanged: locked
          ? null
          : (val) => _updateConfig(cfg, {
                'features': {keyName: val},
              }),
    );
  }
}
