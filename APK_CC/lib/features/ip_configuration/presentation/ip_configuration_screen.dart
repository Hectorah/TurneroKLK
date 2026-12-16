import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/services/queue_manager.dart';
import '../../../core/services/role_service.dart';
import '../../../core/services/websocket_service.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/dynamic_store_logo.dart';
import '../../role_selection/presentation/role_selection_screen.dart';

/// Pantalla para configurar la IP del servidor WebSocket local
/// Optimizada para Android TV con control remoto
class IpConfigurationScreen extends StatefulWidget {
  final RoleService roleService;
  final QueueManager queueManager;

  const IpConfigurationScreen({
    super.key,
    required this.roleService,
    required this.queueManager,
  });

  @override
  State<IpConfigurationScreen> createState() => _IpConfigurationScreenState();
}

class _IpConfigurationScreenState extends State<IpConfigurationScreen> {
  final TextEditingController _ipController = TextEditingController();
  final TextEditingController _portController = TextEditingController();
  final WebSocketService _webSocketService = WebSocketService.instance;
  bool _isConnecting = false;
  String _connectionError = '';
  String _connectionStatus = '';
  
  // FocusNodes simplificados
  final FocusNode _ipFocusNode = FocusNode();
  final FocusNode _portFocusNode = FocusNode();
  final FocusNode _connectButtonFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _portController.text = '8005';
    _ipController.text = '192.168.1.';
    
    if (!_webSocketService.isInitialized) {
      _webSocketService.initialize(
        queueManager: widget.queueManager,
        prefs: widget.roleService.prefs,
      );
    }
    
    // Enfocar automáticamente el primer campo
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ipFocusNode.requestFocus();
      // Forzar apertura del teclado
      SystemChannels.textInput.invokeMethod('TextInput.show');
    });
  }

  @override
  void dispose() {
    _ipController.dispose();
    _portController.dispose();
    _ipFocusNode.dispose();
    _portFocusNode.dispose();
    _connectButtonFocusNode.dispose();
    super.dispose();
  }

  Future<void> _connectToServer() async {
    if (_isConnecting) return;
    
    final ip = _ipController.text.trim();
    final port = _portController.text.trim();
    
    if (ip.isEmpty) {
      setState(() => _connectionError = 'Por favor ingresa la IP del servidor');
      return;
    }
    
    if (port.isEmpty) {
      setState(() => _connectionError = 'Por favor ingresa el puerto del servidor');
      return;
    }
    
    setState(() {
      _isConnecting = true;
      _connectionError = '';
      _connectionStatus = 'Conectando...';
    });
    
    final success = await _webSocketService.connect(ip, port);
    
    if (success) {
      await Future.delayed(const Duration(seconds: 1));
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => RoleSelectionScreen(
              roleService: widget.roleService,
              queueManager: widget.queueManager,
            ),
          ),
        );
      }
    } else {
      setState(() {
        _isConnecting = false;
        _connectionStatus = 'Error de conexión';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isTv = context.isTabletOrTv;
    final double padding = isTv ? context.wp(5) : context.wp(6);
    final double logoHeight = isTv ? context.hp(8.5) : context.hp(6.5);

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white, Color(0xFFECEFF1)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(padding),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Logos
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      DynamicStoreLogo(height: logoHeight, borderRadius: 8),
                      SizedBox(width: context.wp(4)),
                      Container(
                        height: logoHeight,
                        width: logoHeight * 1.25,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: const [
                            BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2)),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.asset(
                            'assets/logos/logo_klk.png',
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: context.hp(2.5)),
                  
                  // Título
                  Text(
                    'CONFIGURACIÓN DE RED',
                    style: TextStyle(
                      fontSize: isTv ? context.sp(3.0) : context.sp(5.5),
                      fontWeight: FontWeight.w900,
                      color: AppColors.primary,
                      letterSpacing: 2.0,
                    ),
                  ),
                  SizedBox(height: context.hp(1)),
                  Text(
                    'Ingresa la IP del servidor local para sincronizar dispositivos',
                    style: TextStyle(
                      fontSize: isTv ? context.sp(1.6) : context.sp(3.2),
                      color: AppColors.kioskTextSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: context.hp(3)),

                  // Tarjeta de configuración
                  Card(
                    elevation: 3,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(context.sp(2.5)),
                      side: BorderSide(color: AppColors.kioskCardBorder, width: 1),
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(context.sp(3)),
                      child: Column(
                        children: [
                          // Campo IP
                          TextField(
                            controller: _ipController,
                            focusNode: _ipFocusNode,
                            autofocus: true,
                            decoration: InputDecoration(
                              labelText: 'IP del Servidor',
                              hintText: 'Ej: 192.168.1.10',
                              prefixIcon: Icon(Icons.computer, color: AppColors.primary),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: AppColors.primary, width: 2),
                              ),
                            ),
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9\.]'))],
                            textInputAction: TextInputAction.next,
                            onSubmitted: (_) => _portFocusNode.requestFocus(),
                          ),
                          SizedBox(height: context.hp(1.5)),

                          // Campo Puerto
                          TextField(
                            controller: _portController,
                            focusNode: _portFocusNode,
                            decoration: InputDecoration(
                              labelText: 'Puerto',
                              hintText: 'Ej: 8005',
                              prefixIcon: Icon(Icons.numbers, color: AppColors.primary),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: AppColors.primary, width: 2),
                              ),
                            ),
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _connectButtonFocusNode.requestFocus(),
                          ),
                          SizedBox(height: context.hp(2)),

                          // Mensajes de error
                          if (_connectionError.isNotEmpty)
                            Text(_connectionError, style: TextStyle(color: AppColors.error, fontSize: context.sp(1.8))),
                          if (_connectionStatus.isNotEmpty)
                            Text(_connectionStatus, style: TextStyle(color: AppColors.primary, fontSize: context.sp(1.8))),
                          SizedBox(height: context.hp(1)),

                          // Botón CONECTAR
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              focusNode: _connectButtonFocusNode,
                              onPressed: _isConnecting ? null : _connectToServer,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                padding: EdgeInsets.symmetric(vertical: context.hp(2), horizontal: context.wp(4)),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                elevation: 3,
                              ),
                              child: _isConnecting
                                  ? Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        SizedBox(
                                          width: context.sp(2),
                                          height: context.sp(2),
                                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                        ),
                                        SizedBox(width: context.wp(2)),
                                        Text('Conectando...', style: TextStyle(fontSize: context.sp(2.2), fontWeight: FontWeight.w600)),
                                      ],
                                    )
                                  : Text('CONECTAR', style: TextStyle(fontSize: context.sp(2.2), fontWeight: FontWeight.w600, letterSpacing: 1)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}