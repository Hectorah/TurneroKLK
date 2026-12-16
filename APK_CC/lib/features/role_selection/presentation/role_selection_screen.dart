import 'package:flutter/material.dart';
import '../../../core/models/system_config.dart';
import '../../../core/services/queue_manager.dart';
import '../../../core/services/role_service.dart';
import '../../../core/services/websocket_service.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/dynamic_store_logo.dart';
import '../../analytics/presentation/seguimiento_detallado_screen.dart';
import '../../analytics/presentation/seguimiento_pedidos_screen.dart';
import '../../analytics/presentation/tv_stats_screen.dart';
import '../../control_panel/presentation/control_panel_screen.dart';
import '../../ip_configuration/presentation/ip_configuration_screen.dart';
import '../../kiosk/presentation/kiosk_screen.dart';
import '../../led_display/presentation/led_display_screen.dart';
import '../../publicidad/presentation/publicidad_screen.dart';

/// Pantalla de selección de rol con identidad visual distintiva y tarjetas
/// completamente parametrizables desde .env y Panel de Control.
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

  static const Color _systemTeal = Color(0xFF0D9488);
  static const Color _systemSlate = Color(0xFF475569);
  static const Color _systemAmber = Color(0xFFF59E0B);
  static const Color _systemStone = Color(0xFFF5F5F4);
  Color get _primary => AppColors.primary;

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
        content: TextField(
          controller: controller,
          obscureText: true,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Ingresa el PIN para acceder al Panel',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (val) => Navigator.of(ctx).pop(val),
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('PIN incorrecto'),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
    }
    return valid;
  }

  /// Guarda el rol seleccionado y navega a la pantalla correspondiente.
  void _selectRole(BuildContext context, DeviceRole role) async {
    final authorized = await _confirmAdminPinIfNeeded(role);
    if (!authorized || !context.mounted) return;

    await widget.roleService.saveRole(role);
    if (!context.mounted) return;

    Widget nextScreen;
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
    await Future.delayed(const Duration(milliseconds: 500));

    if (mounted) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Restablecer configuración'),
          content: const Text(
            '¿Deseas limpiar la IP del servidor y volver a configurarla?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Restablecer'),
            ),
          ],
        ),
      );

      if (confirmed == true) {
        await _webSocketService.clearServerConfig();
        if (mounted) {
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
    final double padding = isWide ? context.wp(4) : context.wp(5);
    final double logoHeight = isWide ? context.hp(7) : context.hp(6);

    return Scaffold(
      backgroundColor: _systemStone,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(padding),
            child: ValueListenableBuilder<SystemConfig>(
              valueListenable: widget.queueManager.systemConfigNotifier,
              builder: (context, sysConfig, _) {
                return Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _buildHeroHeader(context, logoHeight, sysConfig),
                    SizedBox(height: context.hp(2)),
                    _buildConnectionInfo(context),
                    SizedBox(height: context.hp(3)),
                    _buildRoleGrid(context, sysConfig),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroHeader(
    BuildContext context,
    double logoHeight,
    SystemConfig sysConfig,
  ) {
    final bool isWide = context.isTabletOrTv;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              height: logoHeight,
              width: logoHeight * 1.5,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: DynamicStoreLogo(
                  height: logoHeight - 16,
                  borderRadius: 4,
                ),
              ),
            ),
            SizedBox(width: context.wp(3)),
            Container(
              height: logoHeight,
              width: logoHeight * 1.5,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.asset(
                  'assets/logos/logo_klk.png',
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) {
                    return Center(
                      child: Icon(
                        Icons.business_rounded,
                        color: _systemTeal,
                        size: logoHeight * 0.4,
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: context.hp(2.5)),
        GestureDetector(
          onLongPress: _handleTitleLongPress,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            decoration: BoxDecoration(
              color: _isLongPressing
                  ? _systemTeal.withValues(alpha: 0.1)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Text(
                  sysConfig.appTitle.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: isWide ? context.sp(2.8) : context.sp(4.5),
                    fontWeight: FontWeight.w800,
                    color: _primary,
                    letterSpacing: 1.2,
                  ),
                ),
                SizedBox(height: context.hp(0.5)),
                Text(
                  '${sysConfig.storeName} • Selecciona el modo de operación',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: isWide ? context.sp(1.4) : context.sp(2.2),
                    color: _systemSlate,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildConnectionInfo(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _webSocketService.connectionStatusNotifier,
      builder: (context, isConnected, _) {
        final serverIp = _webSocketService.getServerIp();
        final isConnecting = _webSocketService.isConnecting;

        return Container(
          constraints: const BoxConstraints(maxWidth: 520),
          padding: EdgeInsets.symmetric(
            horizontal: context.wp(4),
            vertical: context.hp(1.5),
          ),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _systemSlate.withValues(alpha: 0.1),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: isConnected
                          ? _systemTeal.withValues(alpha: 0.1)
                          : isConnecting
                              ? _systemAmber.withValues(alpha: 0.1)
                              : const Color(0xFFEF4444).withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isConnected
                          ? Icons.check_circle_rounded
                          : isConnecting
                              ? Icons.sync_rounded
                              : Icons.wifi_off_rounded,
                      color: isConnected
                          ? _systemTeal
                          : isConnecting
                              ? _systemAmber
                              : const Color(0xFFEF4444),
                      size: context.sp(2.2),
                    ),
                  ),
                  SizedBox(width: context.wp(2)),
                  Text(
                    isConnecting
                        ? 'Conectando al servidor...'
                        : isConnected
                            ? 'Conexión establecida'
                            : 'Servidor desconectado',
                    style: TextStyle(
                      fontSize: context.sp(1.8),
                      fontWeight: FontWeight.w600,
                      color: isConnected
                          ? _systemTeal
                          : isConnecting
                              ? _systemAmber
                              : const Color(0xFFEF4444),
                    ),
                  ),
                ],
              ),
              SizedBox(height: context.hp(0.8)),
              Text(
                serverIp.isNotEmpty
                    ? 'Servidor: $serverIp'
                    : 'Sin servidor configurado',
                style: TextStyle(
                  fontSize: context.sp(1.5),
                  color: _systemSlate,
                ),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: context.hp(1)),
              GestureDetector(
                onTap: _navigateToIpConfig,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'Configurar conexión',
                    style: TextStyle(
                      fontSize: context.sp(1.4),
                      color: _primary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRoleGrid(BuildContext context, SystemConfig sysConfig) {
    final cards = _buildRoleCards(context, sysConfig);
    if (cards.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _systemAmber.withValues(alpha: 0.3)),
        ),
        child: const Text(
          'Todas las pantallas están deshabilitadas en la configuración actual (.env / sistema).',
          textAlign: TextAlign.center,
          style: TextStyle(color: _systemSlate, fontWeight: FontWeight.w600),
        ),
      );
    }

    if (context.isTabletOrTv) {
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1200),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: context.wp(2.2),
          runSpacing: context.hp(2),
          children: cards,
        ),
      );
    }
    return Column(children: cards);
  }

  List<Widget> _buildRoleCards(BuildContext context, SystemConfig sysConfig) {
    final bool isWide = context.isTabletOrTv;
    final double cardWidth = isWide ? 250 : double.infinity;
    final screens = sysConfig.screens;
    final List<Widget> cards = [];

    if (screens.kiosk) {
      cards.add(_buildRoleCard(
        context: context,
        title: 'Kiosco Digital',
        description: 'Registro de clientes y emisión de tickets de turno',
        icon: Icons.point_of_sale_rounded,
        color: _primary,
        role: DeviceRole.kiosk,
        width: cardWidth,
      ));
    }

    if (screens.led) {
      cards.add(_buildRoleCard(
        context: context,
        title: 'Visor LED',
        description: 'Pantalla informativa para visualización de turnos',
        icon: Icons.tv_rounded,
        color: _primary,
        role: DeviceRole.led,
        width: cardWidth,
      ));
    }

    if (screens.control) {
      cards.add(_buildRoleCard(
        context: context,
        title: 'Panel de Control',
        description: 'Gestión operativa, áreas, mostradores y configuración',
        icon: Icons.control_camera_rounded,
        color: const Color(0xFF8B5CF6),
        role: DeviceRole.control,
        width: cardWidth,
      ));
    }

    if (screens.publicidad) {
      cards.add(_buildRoleCard(
        context: context,
        title: 'Publicidad',
        description: 'Contenido publicitario organizado por categorías',
        icon: Icons.ads_click_rounded,
        color: _systemAmber,
        role: DeviceRole.publicidad,
        width: cardWidth,
      ));
    }

    if (screens.tvStats) {
      cards.add(_buildRoleCard(
        context: context,
        title: 'Estadísticas en Vivo',
        description: 'Monitor TV de tiempos de espera, cola y atendidos',
        icon: Icons.trending_up_rounded,
        color: const Color(0xFFEC4899),
        role: DeviceRole.tvStats,
        width: cardWidth,
      ));
    }

    if (screens.seguimientoDetallado) {
      cards.add(_buildRoleCard(
        context: context,
        title: 'Seguimiento Detallado',
        description: 'Resumen por etapas del día y promedios operativos',
        icon: Icons.bar_chart_rounded,
        color: const Color(0xFFEA580C),
        role: DeviceRole.seguimientoDetallado,
        width: cardWidth,
      ));
    }

    if (screens.seguimientoPedidos) {
      cards.add(_buildRoleCard(
        context: context,
        title: 'Seguimiento por Pedido',
        description: 'Trazabilidad completa desde ticket hasta despacho',
        icon: Icons.assignment_rounded,
        color: const Color(0xFF2563EB),
        role: DeviceRole.seguimientoPedidos,
        width: cardWidth,
      ));
    }

    return cards;
  }

  Widget _buildRoleCard({
    required BuildContext context,
    required String title,
    required String description,
    required IconData icon,
    required Color color,
    required DeviceRole role,
    required double width,
  }) {
    final bool isWide = context.isTabletOrTv;

    return Container(
      width: width,
      margin: EdgeInsets.symmetric(
        vertical: isWide ? 0 : context.hp(1.2),
        horizontal: isWide ? 0 : context.wp(1),
      ),
      child: Card(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: color.withValues(alpha: 0.18),
            width: 1.5,
          ),
        ),
        child: InkWell(
          onTap: () => _selectRole(context, role),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: EdgeInsets.all(isWide ? 20 : context.sp(2.5)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: EdgeInsets.all(isWide ? 14 : context.sp(2)),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon,
                    size: isWide ? 34 : context.sp(5),
                    color: color,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: isWide ? 17 : context.sp(2.8),
                    fontWeight: FontWeight.w700,
                    color: _systemSlate,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: isWide ? 13 : context.sp(1.9),
                    color: _systemSlate.withValues(alpha: 0.72),
                    height: 1.35,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Seleccionar',
                    style: TextStyle(
                      fontSize: isWide ? 12 : context.sp(1.6),
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
