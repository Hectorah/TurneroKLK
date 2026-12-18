import 'dart:developer' as developer;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'core/models/system_config.dart';
import 'core/services/queue_manager.dart';
import 'core/services/role_service.dart';
import 'core/services/websocket_service.dart';
import 'features/analytics/presentation/seguimiento_detallado_screen.dart';
import 'features/analytics/presentation/seguimiento_pedidos_screen.dart';
import 'features/analytics/presentation/tv_stats_screen.dart';
import 'features/control_panel/presentation/control_panel_screen.dart';
import 'features/ip_configuration/presentation/ip_configuration_screen.dart';
import 'features/kiosk/presentation/kiosk_screen.dart';
import 'features/led_display/presentation/led_display_screen.dart';
import 'features/publicidad/presentation/publicidad_screen.dart';
import 'features/role_selection/presentation/role_selection_screen.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  WakelockPlus.enable();

  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  final SharedPreferences prefs = await SharedPreferences.getInstance();
  AppColors.instance.initialize(prefs);

  final RoleService roleService = RoleService(prefs);
  final QueueManager queueManager = QueueManager(prefs);
  final WebSocketService webSocketService = WebSocketService.instance;

  webSocketService.initialize(queueManager: queueManager, prefs: prefs);

  runApp(
    MyApp(
      roleService: roleService,
      queueManager: queueManager,
      webSocketService: webSocketService,
    ),
  );
}

class MyApp extends StatefulWidget {
  final RoleService roleService;
  final QueueManager queueManager;
  final WebSocketService webSocketService;

  const MyApp({
    super.key,
    required this.roleService,
    required this.queueManager,
    required this.webSocketService,
  });

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    switch (state) {
      case AppLifecycleState.resumed:
        developer.log('App vuelve al primer plano - intentando reconectar WebSocket');
        _tryReconnect();
        break;
      case AppLifecycleState.detached:
        developer.log('App cerrada - desconectando WebSocket');
        widget.webSocketService.disconnect();
        break;
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        break;
    }
  }

  void _tryReconnect() {
    if (!widget.webSocketService.isConnected) {
      widget.webSocketService.tryReconnect();
    }
  }

  Widget _buildScreenForRole(DeviceRole role) {
    switch (role) {
      case DeviceRole.kiosk:
        return KioskScreen(
          roleService: widget.roleService,
          queueManager: widget.queueManager,
        );
      case DeviceRole.led:
        return LedDisplayScreen(
          roleService: widget.roleService,
          queueManager: widget.queueManager,
        );
      case DeviceRole.control:
        return ControlPanelScreen(
          roleService: widget.roleService,
          queueManager: widget.queueManager,
        );
      case DeviceRole.publicidad:
        return PublicidadScreen(
          roleService: widget.roleService,
          queueManager: widget.queueManager,
        );
      case DeviceRole.tvStats:
        return TvStatsScreen(
          roleService: widget.roleService,
          queueManager: widget.queueManager,
        );
      case DeviceRole.seguimientoDetallado:
        return SeguimientoDetalladoScreen(
          roleService: widget.roleService,
          queueManager: widget.queueManager,
        );
      case DeviceRole.seguimientoPedidos:
        return SeguimientoPedidosScreen(
          roleService: widget.roleService,
          queueManager: widget.queueManager,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SystemConfig>(
      valueListenable: widget.queueManager.systemConfigNotifier,
      builder: (context, sysConfig, _) {
        Widget homeScreen;
        DeviceRole? activeRole;

        if (!widget.webSocketService.hasServerConfig()) {
          homeScreen = IpConfigurationScreen(
            roleService: widget.roleService,
            queueManager: widget.queueManager,
          );
        } else {
          activeRole = widget.roleService.getSelectedRole();
          if (activeRole != null && sysConfig.isScreenEnabled(activeRole)) {
            homeScreen = _buildScreenForRole(activeRole);
          } else {
            homeScreen = RoleSelectionScreen(
              roleService: widget.roleService,
              queueManager: widget.queueManager,
            );
          }
        }

        return ValueListenableBuilder<int>(
          valueListenable: AppColors.themeNotifier,
          builder: (context, _, _) {
            return MaterialApp(
              title: sysConfig.appTitle,
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: activeRole == DeviceRole.led
                  ? ThemeMode.dark
                  : ThemeMode.light,
              home: homeScreen,
            );
          },
        );
      },
    );
  }
}
