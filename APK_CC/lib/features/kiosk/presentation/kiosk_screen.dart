import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import '../../../core/models/system_config.dart';
import '../../../core/services/role_service.dart';
import '../../../core/services/queue_manager.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/custom_numeric_keyboard.dart';
import '../../../widgets/dynamic_store_logo.dart';
import '../../../widgets/ticket_dialog.dart';
import '../../role_selection/presentation/role_selection_screen.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;

/// Pantalla 1: Registro de Cliente (Kiosco Digital).
/// Permite al cliente introducir su cédula mediante un teclado táctil personalizado.
/// Rediseñado de acuerdo al 100% al diseño premium de la plantilla React con ajustes de UI.
class KioskScreen extends StatefulWidget {
  final RoleService roleService;
  final QueueManager queueManager;

  const KioskScreen({
    super.key,
    required this.roleService,
    required this.queueManager,
  });

  @override
  State<KioskScreen> createState() => _KioskScreenState();
}

class _KioskScreenState extends State<KioskScreen> {
  String _idNumber = '';
  String? _selectedAreaId;
  bool _isValidating = false;
  
  // Para detección de triple tap en el logo
  int _logoTapCount = 0;
  Timer? _logoTapTimer;

  /// Maneja las pulsaciones del teclado (Límite físico estricto de 8 dígitos).
  void _onKeyPress(String digit) {
    if (_idNumber.length < 8) {
      setState(() {
        _idNumber += digit;
      });
      HapticFeedback.lightImpact();
    }
  }

  /// Borra el último dígito ingresado.
  void _onDelete() {
    if (_idNumber.isNotEmpty) {
      setState(() {
        _idNumber = _idNumber.substring(0, _idNumber.length - 1);
      });
      HapticFeedback.mediumImpact();
    }
  }

  /// Procesa la confirmación del número de cédula (Mínimo 1 y Máximo 8 dígitos).
  Future<void> _onConfirm() async {
    if (_idNumber.isEmpty || _idNumber.length > 8) {
      HapticFeedback.vibrate();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Cédula no válida. Ingrese entre 1 y 8 dígitos',
            style: TextStyle(
              fontSize: context.isTabletOrTv
                  ? context.sp(1.6)
                  : context.sp(3.2),
              fontWeight: FontWeight.bold,
              color: AppColors.white,
            ),
            textAlign: TextAlign.center,
          ),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(context.sp(1.5)),
          ),
          margin: EdgeInsets.all(context.sp(2.0)),
          duration: const Duration(seconds: 3),
        ),
      );
      return;
    }

    HapticFeedback.mediumImpact();

    if (_selectedAreaId == null) return;
    
    // Si la validación API está activada para esta área, validar primero
    String customerName = '';
    
    // Leer configuración API del área seleccionada
    final currentArea = widget.queueManager.getArea(_selectedAreaId!);
    final bool areaApiEnabled = (currentArea?['apiEnabled'] as bool?) ?? false;
    final String areaApiUrl = (currentArea?['apiUrl'] as String?) ?? '';
    
    if (areaApiEnabled && areaApiUrl.isNotEmpty) {
      setState(() {
        _isValidating = true;
      });
      
      try {
        // Timeout corto para no bloquear a los clientes
        final response = await http.get(Uri.parse('$areaApiUrl$_idNumber'))
            .timeout(const Duration(seconds: 4));
            
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          // Intentar extraer el nombre de campos comunes
          customerName = data['nombre'] ?? data['name'] ?? data['cliente'] ?? data['razon_social'] ?? '';
        }
      } catch (e) {
        debugPrint('Error en validación API: $e');
      } finally {
        if (mounted) {
          setState(() {
            _isValidating = false;
          });
        }
      }
    }

    // Si no hubo nombre por API y SQL Server está activo, consultar en backend
    final sysConfig = widget.queueManager.systemConfigNotifier.value;
    if (customerName.isEmpty && sysConfig.features.dbEnabled) {
      if (mounted) setState(() => _isValidating = true);
      try {
        final dbCliente = await widget.queueManager.buscarClienteBackend(_idNumber);
        if (dbCliente != null && dbCliente['nombre'] != null) {
          customerName = dbCliente['nombre'].toString();
        }
      } finally {
        if (mounted) setState(() => _isValidating = false);
      }
    }
    
    // Emite el nuevo turno de forma circular
    final int newTicketNumber = widget.queueManager.issueNewTicket(
      _selectedAreaId!,
      cedula: _idNumber,
      nombre: customerName.isEmpty ? null : customerName,
      rapido: false,
    );

    // Guarda la cédula asociada al turno (y el nombre si existe)
    final displayIdCard = customerName.isNotEmpty ? '$_idNumber - $customerName' : _idNumber;
    widget.queueManager.setTicketIdCard(_selectedAreaId!, newTicketNumber, displayIdCard);

    // Muestra el diálogo circular del ticket (se auto-cierra tras 3 segundos)
    if (mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) {
          return TicketDialog(ticketNumber: newTicketNumber, idCard: displayIdCard);
        },
      ).then((_) {
        // Al cerrar el diálogo, se limpia el estado local
        if (mounted) {
          setState(() {
            _idNumber = '';
            _selectedAreaId = null;
          });
        }
      });
    }
  }

  /// Emite un turno rápido sin solicitar cédula.
  void _onQuickTicket() {
    if (_selectedAreaId == null || _isValidating) return;
    HapticFeedback.mediumImpact();

    final int newTicketNumber = widget.queueManager.issueNewTicket(
      _selectedAreaId!,
      rapido: true,
    );

    if (mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) {
          return TicketDialog(
            ticketNumber: newTicketNumber,
            idCard: 'TURNO RÁPIDO',
          );
        },
      ).then((_) {
        if (mounted) {
          setState(() {
            _idNumber = '';
            _selectedAreaId = null;
          });
        }
      });
    }
  }

  /// Restablece el rol del dispositivo al presionar prolongadamente el encabezado.
  void _resetDeviceRole() async {
    HapticFeedback.heavyImpact();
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

  /// Maneja el triple tap en el logo para salir del modo kiosco
  void _handleLogoTap() {
    // Cancelar timer anterior si existe
    _logoTapTimer?.cancel();
    
    // Incrementar contador
    _logoTapCount++;
    
    // Mostrar feedback visual
    if (_logoTapCount == 1) {
      // Primer tap - mostrar mensaje
      _showTapFeedback('Toca 2 veces más para salir');
    } else if (_logoTapCount == 2) {
      // Segundo tap
      _showTapFeedback('Una vez más para salir');
    } else if (_logoTapCount >= 3) {
      // Triple tap completado - salir del modo kiosco
      _logoTapCount = 0;
      _resetDeviceRole();
      return;
    }
    
    // Configurar timer para resetear contador después de 1.5 segundos
    _logoTapTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) {
        setState(() {
          _logoTapCount = 0;
        });
      }
    });
  }

  /// Muestra feedback visual para los taps
  void _showTapFeedback(String message) {
    // Mostrar snackbar
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: TextStyle(
            fontSize: context.isTabletOrTv
                ? context.sp(1.6)
                : context.sp(2.4),
            fontWeight: FontWeight.bold,
          ),
        ),
        duration: const Duration(milliseconds: 800),
        backgroundColor: const Color(0xFFD32F2F),
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.all(context.sp(2.0)),
      ),
    );
  }

  /// Formatea la cédula mostrada agregando separadores de puntos (.) automáticamente.
  String _formatIdNumber(String raw) {
    if (raw.isEmpty) return '';
    final buffer = StringBuffer();
    for (int i = 0; i < raw.length; i++) {
      if (i > 0 && (raw.length - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(raw[i]);
    }
    return buffer.toString();
  }

  @override
  void dispose() {
    _logoTapTimer?.cancel(); // Limpiar timer de triple tap
    super.dispose();
  }

  Widget _buildAreaSelection(List<dynamic> areas, double displayHeight, bool isLandscape) {
    if (areas.length == 1) {
      // Si solo hay un área, la seleccionamos automáticamente en el próximo frame
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _selectedAreaId == null) {
          setState(() {
            _selectedAreaId = areas.first['id'];
          });
        }
      });
      return const Center(child: CircularProgressIndicator());
    }

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: context.wp(4.0),
        vertical: context.hp(3.0),
      ),
      child: Column(
        children: [
          Text(
            'Seleccione el Área',
            style: TextStyle(
              fontSize: context.isTabletOrTv ? context.sp(3.2) : context.sp(4.8),
              fontWeight: FontWeight.w900,
              color: const Color(0xFF111111),
            ),
          ),
          SizedBox(height: context.hp(3.0)),
          Wrap(
            spacing: 16,
            runSpacing: 16,
            alignment: WrapAlignment.center,
            children: areas.map((area) {
              return InkWell(
                onTap: () {
                  setState(() {
                    _selectedAreaId = area['id'];
                  });
                },
                child: Container(
                  width: isLandscape ? 300 : context.wp(74),
                  height: isLandscape ? 150 : 120,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [
                      BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 4))
                    ],
                  ),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        area['nombre'].toString().toUpperCase(),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: context.isTabletOrTv ? 26 : 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildIdInput(
    double displayHeight,
    bool isLandscape,
    SystemConfig sysConfig,
  ) {
    final bool requireCedula = sysConfig.features.cedulaKiosk;
    final bool allowQuickTurn = sysConfig.features.turnoRapido;

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: context.wp(4.0),
        vertical: context.hp(3.0),
      ),
      child: Column(
        children: [
          // Botón volver si hay más de 1 área
          if ((widget.queueManager.areasNotifier.value).length > 1)
            Align(
              alignment: Alignment.topLeft,
              child: TextButton.icon(
                onPressed: () {
                  setState(() {
                    _selectedAreaId = null;
                    _idNumber = '';
                  });
                },
                icon: Icon(Icons.arrow_back, color: AppColors.primary),
                label: Text('Volver a Áreas', style: TextStyle(color: AppColors.primary)),
              ),
            ),

          if (requireCedula) ...[
            // Título
            Text(
              'Ingrese su Cédula',
              style: TextStyle(
                fontSize: context.isTabletOrTv ? context.sp(3.2) : context.sp(4.8),
                fontWeight: FontWeight.w900,
                color: const Color(0xFF111111),
              ),
            ),
            SizedBox(height: context.hp(2.5)),

            // Campo de ingreso de cédula centrado y compacto (Responsive)
            Container(
              constraints: BoxConstraints(
                maxWidth: isLandscape ? 420 : double.infinity,
              ),
              height: displayHeight,
              padding: EdgeInsets.symmetric(horizontal: context.wp(4.0)),
              decoration: BoxDecoration(
                color: const Color(0xFFF7F7F7),
                borderRadius: BorderRadius.circular(context.sp(1.5)),
                border: Border.all(color: AppColors.primary, width: 2.5),
              ),
              child: Center(
                child: _isValidating
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircularProgressIndicator(color: AppColors.primary),
                          const SizedBox(width: 16),
                          Text(
                            'Validando...',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                          )
                        ],
                      )
                    : Text(
                        _idNumber.isEmpty ? '_ _ _ _ _ _ _ _' : _formatIdNumber(_idNumber),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: context.isTabletOrTv ? context.sp(4.2) : context.sp(5.8),
                          fontWeight: FontWeight.w900,
                          color: _idNumber.isEmpty ? const Color(0xFFBBBBBB) : const Color(0xFF111111),
                          letterSpacing: 2.0,
                        ),
                      ),
              ),
            ),
            SizedBox(height: context.hp(3.0)),

            // Teclado Numérico
            CustomNumericKeyboard(
              onKeyPressed: _onKeyPress,
              onDeletePressed: _onDelete,
              onConfirmPressed: _onConfirm,
            ),
            if (allowQuickTurn) ...[
              SizedBox(height: context.hp(2.0)),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: isLandscape ? 420 : double.infinity,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _onQuickTicket,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      side: BorderSide(color: AppColors.primary, width: 2),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.flash_on_rounded, size: 24),
                    label: Text(
                      'TURNO RÁPIDO (SIN CÉDULA)',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: context.isTabletOrTv ? context.sp(1.5) : context.sp(2.2),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ] else ...[
            SizedBox(height: context.hp(4.0)),
            Icon(
              Icons.confirmation_number_rounded,
              size: context.isTabletOrTv ? context.sp(8.0) : context.sp(12.0),
              color: AppColors.primary,
            ),
            SizedBox(height: context.hp(2.5)),
            Text(
              'Presione el botón para obtener su turno',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: context.isTabletOrTv ? context.sp(2.4) : context.sp(3.4),
                fontWeight: FontWeight.w800,
                color: const Color(0xFF111111),
              ),
            ),
            SizedBox(height: context.hp(3.5)),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isLandscape ? 420 : double.infinity,
              ),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _onQuickTicket,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 22),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 28),
                  label: Text(
                    'OBTENER TURNO',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: context.isTabletOrTv ? context.sp(2.0) : context.sp(2.8),
                    ),
                  ),
                ),
              ),
            ),
          ],
          SizedBox(height: context.hp(2.5)),

          // Nota de privacidad de pie de página
          Text(
            'Sus datos serán utilizados únicamente para la gestión de turnos.\nPrivacidad garantizada.',
            style: TextStyle(
              fontSize: context.isTabletOrTv ? context.sp(1.0) : context.sp(1.6),
              fontWeight: FontWeight.w500,
              color: const Color(0xFF888888),
              height: 1.4,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final double outerPadding = context.isTabletOrTv
        ? context.wp(6.0)
        : context.wp(4.0);
    final double logoHeight = context.isTabletOrTv
        ? context.hp(7.5)
        : context.hp(5.8);
    final double displayHeight = context.isTabletOrTv
        ? context.hp(9.5)
        : context.hp(8.2);

    return Scaffold(
      backgroundColor: AppColors.kioskBackground,
      resizeToAvoidBottomInset: false, // Evita desbordamiento por teclado
      body: SafeArea(
        child: SingleChildScrollView(
          child: Container(
            constraints: BoxConstraints(minHeight: context.hp(95)),
            padding: EdgeInsets.symmetric(
              horizontal: outerPadding,
              vertical: context.hp(2.0),
            ),
            child: ValueListenableBuilder<SystemConfig>(
              valueListenable: widget.queueManager.systemConfigNotifier,
              builder: (context, sysConfig, _) {
                return ValueListenableBuilder<bool>(
                  valueListenable: widget.queueManager.pausadoNotifier,
                  builder: (context, isPaused, _) {
                    return ValueListenableBuilder<List<dynamic>>(
                      valueListenable: widget.queueManager.areasNotifier,
                      builder: (context, areas, _) {
                        // Determinar si el kiosco del área seleccionada está activo
                        bool isEnabled = !isPaused;
                        if (isEnabled && _selectedAreaId != null) {
                          final selectedArea = areas.firstWhere(
                            (a) => a['id'] == _selectedAreaId,
                            orElse: () => <String, dynamic>{},
                          );
                          isEnabled = (selectedArea['kioskEnabled'] as bool?) ?? true;
                        }

                        if (!isEnabled) {
                          return Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(height: context.hp(10)),
                              GestureDetector(
                                onTap: _handleLogoTap,
                                onLongPress: _resetDeviceRole,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    DynamicStoreLogo(height: logoHeight),
                                    Container(
                                      width: 1.5,
                                      height: 48,
                                      color: const Color(0xFFD32F2F).withValues(alpha: 0.3),
                                      margin: EdgeInsets.symmetric(horizontal: context.wp(3)),
                                    ),
                                    _buildAssetLogo(
                                      path: 'assets/logos/logo_klk.png',
                                      height: logoHeight,
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(height: context.hp(5.0)),
                              Card(
                                color: AppColors.white,
                                elevation: 4,
                                shadowColor: Colors.black.withValues(alpha: 0.08),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(context.sp(2.5)),
                                ),
                                child: Padding(
                                  padding: EdgeInsets.all(context.wp(6.0)),
                                  child: Column(
                                    children: [
                                      Icon(
                                        isPaused
                                            ? Icons.pause_circle_filled_rounded
                                            : Icons.no_accounts_rounded,
                                        size: context.isTabletOrTv
                                            ? context.sp(7.0)
                                            : context.sp(12.0),
                                        color: AppColors.primary,
                                      ),
                                      SizedBox(height: context.hp(3.0)),
                                      Text(
                                        isPaused ? 'SISTEMA EN PAUSA' : 'COLA SUSPENDIDA',
                                        style: TextStyle(
                                          fontSize: context.isTabletOrTv
                                              ? context.sp(2.6)
                                              : context.sp(4.5),
                                          fontWeight: FontWeight.w900,
                                          color: const Color(0xFF111111),
                                          letterSpacing: 1.0,
                                        ),
                                      ),
                                      SizedBox(height: context.hp(1.5)),
                                      Text(
                                        isPaused
                                            ? 'El sistema está temporalmente en pausa. Por favor espere un momento.'
                                            : 'Disculpe las molestias. El mostrador ha deshabilitado la cola temporalmente por saturación o cierre de jornada.',
                                        style: TextStyle(
                                          fontSize: context.isTabletOrTv
                                              ? context.sp(1.4)
                                              : context.sp(2.4),
                                          color: const Color(0xFF666666),
                                          fontWeight: FontWeight.w500,
                                          height: 1.4,
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              SizedBox(height: context.hp(4.0)),
                              TextButton.icon(
                                onPressed: _resetDeviceRole,
                                icon: Icon(
                                  Icons.settings_backup_restore_rounded,
                                  color: AppColors.primary,
                                ),
                                label: Text(
                                  'Reconfigurar Rol',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ],
                          );
                        }

                        return Column(
                          children: [
                            GestureDetector(
                              onTap: _handleLogoTap,
                              onLongPress: _resetDeviceRole,
                              behavior: HitTestBehavior.opaque,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  DynamicStoreLogo(height: logoHeight),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Container(
                                      height: logoHeight * 0.9,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: AppColors.primary,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      padding: const EdgeInsets.symmetric(horizontal: 10),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          '${sysConfig.appTitle.toUpperCase()} — GESTOR DE TURNOS',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: context.isTabletOrTv ? 16 : 14,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 1.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  _buildAssetLogo(
                                    path: 'assets/logos/logo_klk.png',
                                    height: logoHeight,
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: context.hp(2.5)),
                            Card(
                              color: AppColors.white,
                              elevation: 6,
                              shadowColor: Colors.black.withValues(alpha: 0.08),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(context.sp(2.5)),
                              ),
                              child: _selectedAreaId == null
                                  ? _buildAreaSelection(areas, displayHeight, isLandscape)
                                  : _buildIdInput(displayHeight, isLandscape, sysConfig),
                            ),
                          ],
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  /// Construye los logotipos con proporciones responsivas de alta definición.
  Widget _buildAssetLogo({required String path, required double height}) {
    return Container(
      height: height,
      width: height * 1.35,
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(8.0),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8.0),
        child: Image.asset(
          path,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) {
            return Center(
              child: Icon(
                Icons.image_not_supported_rounded,
                color: const Color(0xFFD32F2F),
                size: height * 0.45,
              ),
            );
          },
        ),
      ),
    );
  }
}
