import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/services/queue_manager.dart';
import '../../../core/services/role_service.dart';
import '../../../core/services/websocket_service.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common/common_widgets.dart';
import '../../../widgets/dynamic_store_logo.dart';
import '../../role_selection/presentation/role_selection_screen.dart';

/// Pantalla para configurar la IP del servidor WebSocket local.
/// Responsiva, accesible (WCAG AA) y con validación de formulario.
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
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _ipController = TextEditingController();
  final TextEditingController _portController = TextEditingController();
  final WebSocketService _webSocketService = WebSocketService.instance;

  bool _isConnecting = false;
  String _connectionError = '';
  String _connectionStatus = '';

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

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ipFocusNode.requestFocus();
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
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final ip = _ipController.text.trim();
    final port = _portController.text.trim();

    setState(() {
      _isConnecting = true;
      _connectionError = '';
      _connectionStatus = 'Estableciendo conexión con $ip:$port...';
    });

    final success = await _webSocketService.connect(ip, port);

    if (success) {
      await Future.delayed(const Duration(milliseconds: 600));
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
      if (!mounted) return;
      setState(() {
        _isConnecting = false;
        _connectionStatus = '';
        _connectionError = 'No se pudo conectar al servidor. Verifica la IP, el puerto y la red Wi-Fi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final Color primary = Theme.of(context).colorScheme.primary;
    final bool isWide = context.isTabletOrTv;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.all(isWide ? AppSpacing.xl : AppSpacing.md),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const DynamicStoreLogo(height: 56, borderRadius: AppRadius.sm),
                      const SizedBox(width: AppSpacing.md),
                      Container(
                        height: 56,
                        width: 72,
                        padding: const EdgeInsets.all(AppSpacing.xs),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Image.asset(
                          'assets/logos/logo_klk.png',
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => Icon(
                            Icons.business_rounded,
                            color: primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Configuración de Red',
                    style: textTheme.headlineMedium?.copyWith(color: primary),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Ingresa la IP y el puerto del servidor local para sincronizar los dispositivos.',
                    style: textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  SectionCard(
                    title: 'Conexión al Servidor',
                    subtitle: 'Comunicación en tiempo real por WebSocket',
                    icon: Icons.lan_rounded,
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            controller: _ipController,
                            focusNode: _ipFocusNode,
                            autofocus: true,
                            decoration: const InputDecoration(
                              labelText: 'Dirección IP del Servidor',
                              hintText: 'Ej: 192.168.1.10',
                              prefixIcon: Icon(Icons.dns_rounded),
                            ),
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(RegExp(r'[0-9\.]')),
                            ],
                            textInputAction: TextInputAction.next,
                            validator: (val) {
                              if (val == null || val.trim().isEmpty) {
                                return 'Ingresa la IP del servidor';
                              }
                              return null;
                            },
                            onFieldSubmitted: (_) => _portFocusNode.requestFocus(),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TextFormField(
                            controller: _portController,
                            focusNode: _portFocusNode,
                            decoration: const InputDecoration(
                              labelText: 'Puerto',
                              hintText: 'Ej: 8005',
                              prefixIcon: Icon(Icons.settings_ethernet_rounded),
                            ),
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            textInputAction: TextInputAction.done,
                            validator: (val) {
                              final p = int.tryParse(val?.trim() ?? '');
                              if (p == null || p < 1 || p > 65535) {
                                return 'Ingresa un puerto válido (1-65535)';
                              }
                              return null;
                            },
                            onFieldSubmitted: (_) =>
                                _connectButtonFocusNode.requestFocus(),
                          ),
                          if (_connectionError.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.md),
                            Container(
                              padding: const EdgeInsets.all(AppSpacing.sm),
                              decoration: BoxDecoration(
                                color: AppColors.errorSoft,
                                borderRadius: BorderRadius.circular(AppRadius.sm),
                                border: Border.all(
                                  color: AppColors.error.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.error_outline_rounded,
                                    color: AppColors.error,
                                    size: 20,
                                  ),
                                  const SizedBox(width: AppSpacing.xs),
                                  Expanded(
                                    child: Text(
                                      _connectionError,
                                      style: textTheme.bodySmall?.copyWith(
                                        color: AppColors.error,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (_connectionStatus.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.md),
                            Container(
                              padding: const EdgeInsets.all(AppSpacing.sm),
                              decoration: BoxDecoration(
                                color: AppColors.infoSoft,
                                borderRadius: BorderRadius.circular(AppRadius.sm),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.sync_rounded,
                                    color: AppColors.info,
                                    size: 18,
                                  ),
                                  const SizedBox(width: AppSpacing.xs),
                                  Expanded(
                                    child: Text(
                                      _connectionStatus,
                                      style: textTheme.bodySmall?.copyWith(
                                        color: AppColors.info,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.lg),
                          ElevatedButton.icon(
                            focusNode: _connectButtonFocusNode,
                            onPressed: _isConnecting ? null : _connectToServer,
                            icon: _isConnecting
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.4,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.link_rounded),
                            label: Text(_isConnecting ? 'Conectando...' : 'Conectar'),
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
