import 'package:flutter/material.dart';
import '../../../core/models/system_config.dart';
import '../../../core/services/queue_manager.dart';
import '../../../core/services/role_service.dart';
import '../../../core/services/websocket_service.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common/common_widgets.dart';
import '../../../widgets/dynamic_store_logo.dart';
import '../../analytics/presentation/seguimiento_detallado_screen.dart';
import '../../analytics/presentation/seguimiento_pedidos_screen.dart';
import '../../analytics/presentation/tv_stats_screen.dart';
import '../../control_panel/presentation/control_panel_screen.dart';
import '../../ip_configuration/presentation/ip_configuration_screen.dart';
import '../../kiosk/presentation/kiosk_screen.dart';
import '../../led_display/presentation/led_display_screen.dart';
import '../../publicidad/presentation/publicidad_screen.dart';

/// Pantalla de selección de rol con diseño limpio Material 3, grilla responsiva
/// y tarjetas dinámicas controladas por la parametrización del sistema.
class RoleSelectionScreen extends StatefulWidget {
  final RoleService roleService;
  final QueueManager queueManager;

  const RoleSelectionScreen({
    super.key,
    required this.roleService,
    required this.queueManager,
  });

  @override
  State<RoleSelectionScreen> createState() => _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen> {
  final WebSocketService _webSocketService = WebSocketService();
  bool _isLongPressing = false;

  @override
  void initState() {
    super.initState();
    _webSocketService.initialize(
      queueManager: widget.queueManager,
      prefs: widget.roleService.prefs,
    );
  }

  Future<bool> _confirmAdminPinIfNeeded(DeviceRole role) async {
    if (role != DeviceRole.control) return true;
    final hasPin = widget.queueManager.systemConfigNotifier.value.hasAdminPin;
    if (!hasPin) return true;

    final controller = TextEditingController();
    final pin = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('PIN de Administrador'),
        content: TextFormField(
          controller: controller,
          obscureText: true,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Ingresa el PIN para acceder al Panel',
            prefixIcon: Icon(Icons.lock_outline_rounded),
          ),
          onFieldSubmitted: (val) => Navigator.of(ctx).pop(val),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('Ingresar'),
          ),
        ],
      ),
    );

    if (pin == null) return false;
    final valid = await widget.queueManager.verifyAdminPin(pin);
    if (!valid && mounted) {
      AppSnackBar.show(
        context,
        message: 'PIN de administrador incorrecto',
        type: AppFeedbackType.error,
      );
    }
    return valid;
  }

  void _selectRole(BuildContext context, DeviceRole role) async {
    final authorized = await _confirmAdminPinIfNeeded(role);
    if (!authorized || !context.mounted) return;

    await widget.roleService.saveRole(role);
    if (!context.mounted) return;

    final Widget nextScreen;
    switch (role) {
      case DeviceRole.kiosk:
        nextScreen = KioskScreen(
          roleService: widget.roleService,
          queueManager: widget.queueManager,
        );
        break;
      case DeviceRole.led:
        nextScreen = LedDisplayScreen(
          roleService: widget.roleService,
          queueManager: widget.queueManager,
        );
        break;
      case DeviceRole.control:
        nextScreen = ControlPanelScreen(
          roleService: widget.roleService,
          queueManager: widget.queueManager,
        );
        break;
      case DeviceRole.publicidad:
        nextScreen = PublicidadScreen(
          roleService: widget.roleService,
          queueManager: widget.queueManager,
        );
        break;
      case DeviceRole.tvStats:
        nextScreen = TvStatsScreen(
          roleService: widget.roleService,
          queueManager: widget.queueManager,
        );
        break;
      case DeviceRole.seguimientoDetallado:
        nextScreen = SeguimientoDetalladoScreen(
          roleService: widget.roleService,
          queueManager: widget.queueManager,
        );
        break;
      case DeviceRole.seguimientoPedidos:
        nextScreen = SeguimientoPedidosScreen(
          roleService: widget.roleService,
          queueManager: widget.queueManager,
        );
        break;
    }

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => nextScreen),
    );
  }

  void _handleTitleLongPress() async {
    setState(() => _isLongPressing = true);
    await Future.delayed(const Duration(milliseconds: 350));

    if (mounted) {
      final confirmed = await ConfirmDialog.show(
        context,
        title: 'Restablecer conexión',
        message: '¿Deseas limpiar la IP del servidor y volver a configurarla?',
        confirmLabel: 'Restablecer',
        icon: Icons.settings_backup_restore_rounded,
      );

      if (confirmed && mounted) {
        await _webSocketService.clearServerConfig();
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => IpConfigurationScreen(
              roleService: widget.roleService,
              queueManager: widget.queueManager,
            ),
          ),
        );
      }
    }

    if (mounted) {
      setState(() => _isLongPressing = false);
    }
  }

  void _navigateToIpConfig() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => IpConfigurationScreen(
          roleService: widget.roleService,
          queueManager: widget.queueManager,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isWide = context.isTabletOrTv;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(isWide ? AppSpacing.xl : AppSpacing.md),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: ValueListenableBuilder<SystemConfig>(
                valueListenable: widget.queueManager.systemConfigNotifier,
                builder: (context, sysConfig, _) {
                  return Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildHeroHeader(context, sysConfig),
                      const SizedBox(height: AppSpacing.md),
                      _buildConnectionCard(context),
                      const SizedBox(height: AppSpacing.lg),
                      _buildRoleGrid(context, sysConfig),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroHeader(BuildContext context, SystemConfig sysConfig) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final Color primary = Theme.of(context).colorScheme.primary;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              height: 56,
              width: 84,
              padding: const EdgeInsets.all(AppSpacing.xs),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: AppColors.border),
              ),
              child: const DynamicStoreLogo(
                height: 40,
                borderRadius: AppRadius.sm,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Container(
              height: 56,
              width: 84,
              padding: const EdgeInsets.all(AppSpacing.xs),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: AppColors.border),
              ),
              child: Image.asset(
                'assets/logos/logo_klk.png',
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => Icon(
                  Icons.business_rounded,
                  color: primary,
                  size: 28,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        GestureDetector(
          onLongPress: _handleTitleLongPress,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: _isLongPressing
                  ? primary.withValues(alpha: 0.08)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Column(
              children: [
                Text(
                  sysConfig.appTitle.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: textTheme.headlineMedium?.copyWith(
                    color: primary,
                    fontSize: context.isTabletOrTv ? 30 : 25,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  '${sysConfig.storeName} • Selecciona el modo de operación',
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildConnectionCard(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final Color primary = Theme.of(context).colorScheme.primary;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ValueListenableBuilder<bool>(
          valueListenable: _webSocketService.connectionStatusNotifier,
          builder: (context, isConnected, _) {
            final serverIp = _webSocketService.getServerIp();
            final isConnecting = _webSocketService.isConnecting;

            final Color statusColor = isConnected
                ? AppColors.success
                : isConnecting
                    ? AppColors.warning
                    : AppColors.error;
            final String statusLabel = isConnecting
                ? 'Conectando...'
                : isConnected
                    ? 'Conexión establecida'
                    : 'Servidor desconectado';
            final IconData statusIcon = isConnecting
                ? Icons.sync_rounded
                : isConnected
                    ? Icons.check_circle_rounded
                    : Icons.wifi_off_rounded;

            return Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        StatusBadge(
                          label: statusLabel,
                          color: statusColor,
                          icon: statusIcon,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Flexible(
                          child: Text(
                            serverIp.isNotEmpty ? serverIp : 'Sin servidor',
                            style: textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    TextButton.icon(
                      onPressed: _navigateToIpConfig,
                      icon: Icon(Icons.settings_ethernet_rounded,
                          size: 18, color: primary),
                      label: const Text('Configurar red'),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildRoleGrid(BuildContext context, SystemConfig sysConfig) {
    final items = _buildRoleItems(context, sysConfig);
    if (items.isEmpty) {
      return const EmptyStateWidget(
        icon: Icons.visibility_off_rounded,
        title: 'Sin pantallas habilitadas',
        subtitle:
            'Todas las pantallas están desactivadas en la configuración actual (.env / sistema).',
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final double width = constraints.maxWidth;
        final int crossAxisCount = width >= 960
            ? 4
            : width >= 620
                ? 2
                : 1;

        if (crossAxisCount == 1) {
          return Column(
            children: items
                .map((item) => Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: item,
                    ))
                .toList(),
          );
        }

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: AppSpacing.md,
            mainAxisSpacing: AppSpacing.md,
            mainAxisExtent: 224,
          ),
          itemBuilder: (_, index) => items[index],
        );
      },
    );
  }

  List<Widget> _buildRoleItems(BuildContext context, SystemConfig sysConfig) {
    final Color primary = Theme.of(context).colorScheme.primary;
    final screens = sysConfig.screens;
    final List<Widget> cards = [];

    if (screens.kiosk) {
      cards.add(_RoleCard(
        title: 'Kiosco Digital',
        description: 'Registro de clientes y emisión de tickets de turno',
        icon: Icons.point_of_sale_rounded,
        color: primary,
        onTap: () => _selectRole(context, DeviceRole.kiosk),
      ));
    }

    if (screens.led) {
      cards.add(_RoleCard(
        title: 'Visor LED',
        description: 'Pantalla informativa para visualización de turnos',
        icon: Icons.tv_rounded,
        color: primary,
        onTap: () => _selectRole(context, DeviceRole.led),
      ));
    }

    if (screens.control) {
      cards.add(_RoleCard(
        title: 'Panel de Control',
        description: 'Gestión operativa, áreas, mostradores y configuración',
        icon: Icons.tune_rounded,
        color: const Color(0xFF7C3AED),
        onTap: () => _selectRole(context, DeviceRole.control),
      ));
    }

    if (screens.publicidad) {
      cards.add(_RoleCard(
        title: 'Publicidad',
        description: 'Contenido publicitario organizado por categorías',
        icon: Icons.campaign_rounded,
        color: AppColors.warning,
        onTap: () => _selectRole(context, DeviceRole.publicidad),
      ));
    }

    if (screens.tvStats) {
      cards.add(_RoleCard(
        title: 'Estadísticas en Vivo',
        description: 'Monitor de tiempos de espera, cola y atendidos',
        icon: Icons.trending_up_rounded,
        color: const Color(0xFF0D9488),
        onTap: () => _selectRole(context, DeviceRole.tvStats),
      ));
    }

    if (screens.seguimientoDetallado) {
      cards.add(_RoleCard(
        title: 'Seguimiento Detallado',
        description: 'Resumen por etapas del día y promedios operativos',
        icon: Icons.bar_chart_rounded,
        color: const Color(0xFFEA580C),
        onTap: () => _selectRole(context, DeviceRole.seguimientoDetallado),
      ));
    }

    if (screens.seguimientoPedidos) {
      cards.add(_RoleCard(
        title: 'Seguimiento por Pedido',
        description: 'Trazabilidad completa desde ticket hasta despacho',
        icon: Icons.assignment_rounded,
        color: AppColors.info,
        onTap: () => _selectRole(context, DeviceRole.seguimientoPedidos),
      ));
    }

    return cards;
  }
}

class _RoleCard extends StatelessWidget {
  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _RoleCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(icon, size: 32, color: color),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                title,
                style: textTheme.titleMedium,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                description,
                style: textTheme.bodySmall,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xxs + 2,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppRadius.xl),
                ),
                child: Text(
                  'Seleccionar',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
