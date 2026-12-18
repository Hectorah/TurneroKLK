import '../services/role_service.dart';

/// Banderas de visibilidad/acceso para cada pantalla del sistema.
class ScreenFlags {
  final bool kiosk;
  final bool led;
  final bool control;
  final bool publicidad;
  final bool tvStats;
  final bool seguimientoDetallado;
  final bool seguimientoPedidos;

  const ScreenFlags({
    this.kiosk = true,
    this.led = true,
    this.control = true,
    this.publicidad = true,
    this.tvStats = true,
    this.seguimientoDetallado = true,
    this.seguimientoPedidos = true,
  });

  factory ScreenFlags.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const ScreenFlags();
    return ScreenFlags(
      kiosk: json['kiosk'] as bool? ?? true,
      led: json['led'] as bool? ?? true,
      control: json['control'] as bool? ?? true,
      publicidad: json['publicidad'] as bool? ?? true,
      tvStats: json['tvStats'] as bool? ?? true,
      seguimientoDetallado: json['seguimientoDetallado'] as bool? ?? true,
      seguimientoPedidos: json['seguimientoPedidos'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
        'kiosk': kiosk,
        'led': led,
        'control': control,
        'publicidad': publicidad,
        'tvStats': tvStats,
        'seguimientoDetallado': seguimientoDetallado,
        'seguimientoPedidos': seguimientoPedidos,
      };

  ScreenFlags copyWith({
    bool? kiosk,
    bool? led,
    bool? control,
    bool? publicidad,
    bool? tvStats,
    bool? seguimientoDetallado,
    bool? seguimientoPedidos,
  }) {
    return ScreenFlags(
      kiosk: kiosk ?? this.kiosk,
      led: led ?? this.led,
      control: control ?? this.control,
      publicidad: publicidad ?? this.publicidad,
      tvStats: tvStats ?? this.tvStats,
      seguimientoDetallado: seguimientoDetallado ?? this.seguimientoDetallado,
      seguimientoPedidos: seguimientoPedidos ?? this.seguimientoPedidos,
    );
  }

  bool isEnabled(DeviceRole role) {
    switch (role) {
      case DeviceRole.kiosk:
        return kiosk;
      case DeviceRole.led:
        return led;
      case DeviceRole.control:
        return control;
      case DeviceRole.publicidad:
        return publicidad;
      case DeviceRole.tvStats:
        return tvStats;
      case DeviceRole.seguimientoDetallado:
        return seguimientoDetallado;
      case DeviceRole.seguimientoPedidos:
        return seguimientoPedidos;
    }
  }
}

/// Banderas de funcionalidades modulares del sistema.
class FeatureFlags {
  final bool vitrina;
  final bool mostradores;
  final bool turnoRapido;
  final bool cedulaKiosk;
  final bool pausaSistema;
  final bool autoAvanceMostrador;
  final bool showClientOnLed;
  final bool showMostradorOnLed;
  final bool dbEnabled;

  const FeatureFlags({
    this.vitrina = true,
    this.mostradores = true,
    this.turnoRapido = false,
    this.cedulaKiosk = true,
    this.pausaSistema = true,
    this.autoAvanceMostrador = false,
    this.showClientOnLed = true,
    this.showMostradorOnLed = true,
    this.dbEnabled = false,
  });

  factory FeatureFlags.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const FeatureFlags();
    return FeatureFlags(
      vitrina: json['vitrina'] as bool? ?? true,
      mostradores: json['mostradores'] as bool? ?? true,
      turnoRapido: json['turnoRapido'] as bool? ?? false,
      cedulaKiosk: json['cedulaKiosk'] as bool? ?? true,
      pausaSistema: json['pausaSistema'] as bool? ?? true,
      autoAvanceMostrador: json['autoAvanceMostrador'] as bool? ?? false,
      showClientOnLed: json['showClientOnLed'] as bool? ?? true,
      showMostradorOnLed: json['showMostradorOnLed'] as bool? ?? true,
      dbEnabled: json['dbEnabled'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'vitrina': vitrina,
        'mostradores': mostradores,
        'turnoRapido': turnoRapido,
        'cedulaKiosk': cedulaKiosk,
        'pausaSistema': pausaSistema,
        'autoAvanceMostrador': autoAvanceMostrador,
        'showClientOnLed': showClientOnLed,
        'showMostradorOnLed': showMostradorOnLed,
        'dbEnabled': dbEnabled,
      };

  FeatureFlags copyWith({
    bool? vitrina,
    bool? mostradores,
    bool? turnoRapido,
    bool? cedulaKiosk,
    bool? pausaSistema,
    bool? autoAvanceMostrador,
    bool? showClientOnLed,
    bool? showMostradorOnLed,
    bool? dbEnabled,
  }) {
    return FeatureFlags(
      vitrina: vitrina ?? this.vitrina,
      mostradores: mostradores ?? this.mostradores,
      turnoRapido: turnoRapido ?? this.turnoRapido,
      cedulaKiosk: cedulaKiosk ?? this.cedulaKiosk,
      pausaSistema: pausaSistema ?? this.pausaSistema,
      autoAvanceMostrador: autoAvanceMostrador ?? this.autoAvanceMostrador,
      showClientOnLed: showClientOnLed ?? this.showClientOnLed,
      showMostradorOnLed: showMostradorOnLed ?? this.showMostradorOnLed,
      dbEnabled: dbEnabled ?? this.dbEnabled,
    );
  }
}

/// Configuración global parametrizable del cliente (.env + servidor).
class SystemConfig {
  final String appTitle;
  final String storeName;
  final String primaryColor;
  final int maxTicketNumber;
  final int callLockSeconds;
  final bool kioskIdleEnabled;
  final int kioskIdleSeconds;
  final String kioskIdleSectionId;
  final bool hasAdminPin;
  final bool envForceOverrides;
  final ScreenFlags screens;
  final FeatureFlags features;

  const SystemConfig({
    this.appTitle = 'TurneroKLK',
    this.storeName = 'Turnero KLK',
    this.primaryColor = '4F46E5',
    this.maxTicketNumber = 99,
    this.callLockSeconds = 2,
    this.kioskIdleEnabled = true,
    this.kioskIdleSeconds = 60,
    this.kioskIdleSectionId = '',
    this.hasAdminPin = false,
    this.envForceOverrides = false,
    this.screens = const ScreenFlags(),
    this.features = const FeatureFlags(),
  });

  factory SystemConfig.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const SystemConfig();
    final pin = json['adminPin']?.toString() ?? '';
    return SystemConfig(
      appTitle: json['appTitle']?.toString() ?? 'TurneroKLK',
      storeName: json['storeName']?.toString() ?? 'Turnero KLK',
      primaryColor: json['primaryColor']?.toString() ?? '4F46E5',
      maxTicketNumber: (json['maxTicketNumber'] as num?)?.toInt() ?? 99,
      callLockSeconds: (json['callLockSeconds'] as num?)?.toInt() ?? 2,
      kioskIdleEnabled: json['kioskIdleEnabled'] as bool? ?? true,
      kioskIdleSeconds:
          ((json['kioskIdleSeconds'] as num?)?.toInt() ?? 60).clamp(10, 1800),
      kioskIdleSectionId: json['kioskIdleSectionId']?.toString() ?? '',
      hasAdminPin: (json['hasAdminPin'] as bool?) ?? pin.isNotEmpty,
      envForceOverrides: json['envForceOverrides'] as bool? ?? false,
      screens: ScreenFlags.fromJson(
        json['screens'] is Map ? Map<String, dynamic>.from(json['screens']) : null,
      ),
      features: FeatureFlags.fromJson(
        json['features'] is Map ? Map<String, dynamic>.from(json['features']) : null,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        'appTitle': appTitle,
        'storeName': storeName,
        'primaryColor': primaryColor,
        'maxTicketNumber': maxTicketNumber,
        'callLockSeconds': callLockSeconds,
        'kioskIdleEnabled': kioskIdleEnabled,
        'kioskIdleSeconds': kioskIdleSeconds,
        'kioskIdleSectionId': kioskIdleSectionId,
        'envForceOverrides': envForceOverrides,
        'screens': screens.toJson(),
        'features': features.toJson(),
      };

  SystemConfig copyWith({
    String? appTitle,
    String? storeName,
    String? primaryColor,
    int? maxTicketNumber,
    int? callLockSeconds,
    bool? kioskIdleEnabled,
    int? kioskIdleSeconds,
    String? kioskIdleSectionId,
    bool? hasAdminPin,
    bool? envForceOverrides,
    ScreenFlags? screens,
    FeatureFlags? features,
  }) {
    return SystemConfig(
      appTitle: appTitle ?? this.appTitle,
      storeName: storeName ?? this.storeName,
      primaryColor: primaryColor ?? this.primaryColor,
      maxTicketNumber: maxTicketNumber ?? this.maxTicketNumber,
      callLockSeconds: callLockSeconds ?? this.callLockSeconds,
      kioskIdleEnabled: kioskIdleEnabled ?? this.kioskIdleEnabled,
      kioskIdleSeconds: kioskIdleSeconds ?? this.kioskIdleSeconds,
      kioskIdleSectionId: kioskIdleSectionId ?? this.kioskIdleSectionId,
      hasAdminPin: hasAdminPin ?? this.hasAdminPin,
      envForceOverrides: envForceOverrides ?? this.envForceOverrides,
      screens: screens ?? this.screens,
      features: features ?? this.features,
    );
  }

  bool isScreenEnabled(DeviceRole role) => screens.isEnabled(role);
}
