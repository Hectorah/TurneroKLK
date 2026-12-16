import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:turnero/main.dart';
import 'package:turnero/core/services/role_service.dart';
import 'package:turnero/core/services/queue_manager.dart';
import 'package:turnero/core/services/websocket_service.dart';

void main() {
  testWidgets('Prueba de humo del flujo inicial de selección de rol', (
    WidgetTester tester,
  ) async {
    // Configura valores iniciales de prueba para SharedPreferences
    // Incluye una IP de servidor para que muestre la pantalla de selección de rol
    SharedPreferences.setMockInitialValues({
      'websocket_server_ip': '192.168.1.100',
      'websocket_server_port': '8005',
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    final roleService = RoleService(prefs);
    final queueManager = QueueManager(prefs);
    final webSocketService = WebSocketService();

    // Renderiza la aplicación
    await tester.pumpWidget(
      MyApp(
        roleService: roleService,
        queueManager: queueManager,
        webSocketService: webSocketService,
      ),
    );

    // Verifica que se muestra la interfaz de selección de rol inicial
    expect(find.text('TURNEROKLK'), findsOneWidget);
    expect(find.text('Kiosco Digital'), findsOneWidget);
    expect(find.text('Visor LED'), findsOneWidget);
    expect(find.text('Panel de Control'), findsOneWidget);

    // Avanza timers iniciales y desconecta el singleton WebSocket para cierre limpio del test
    await tester.pump(const Duration(seconds: 1));
    webSocketService.disconnect();
  });
}
