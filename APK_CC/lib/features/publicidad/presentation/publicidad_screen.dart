import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/services/role_service.dart';
import '../../../core/services/queue_manager.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../theme/app_colors.dart';
import '../../role_selection/presentation/role_selection_screen.dart';
import 'publicidad_carousel_screen.dart';

/// Pantalla de selección de categorías publicitarias rediseñada
/// con identidad visual distintiva para sistemas comerciales.
class PublicidadScreen extends StatefulWidget {
  final RoleService roleService;
  final QueueManager queueManager;

  const PublicidadScreen({
    super.key,
    required this.roleService,
    required this.queueManager,
  });

  @override
  State<PublicidadScreen> createState() => _PublicidadScreenState();
}

class _PublicidadScreenState extends State<PublicidadScreen> {
  // Paleta de colores distintiva - coherente con el diseño del sistema
  static const Color _systemTeal = Color(0xFF0D9488);
  static const Color _systemSlate = Color(0xFF475569);
  static const Color _systemAmber = Color(0xFFF59E0B);
  static const Color _systemStone = Color(0xFFF5F5F4);
  static const Color _systemIndigo = Color(0xFF4F46E5);
  static const Color _systemViolet = Color(0xFF8B5CF6);
  static const Color _systemEmerald = Color(0xFF10B981);

  void _resetDeviceRole(BuildContext context) async {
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

  void _navigateToCarousel(Map<String, dynamic> seccion) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PublicidadCarouselScreen(
          seccion: seccion,
          queueManager: widget.queueManager,
        ),
      ),
    );
  }

  /// Obtiene un color distintivo para cada categoría basado en su índice
  Color _getCategoryColor(int index) {
    final List<Color> categoryColors = [
      _systemTeal,
      _systemIndigo,
      _systemAmber,
      _systemViolet,
      _systemEmerald,
      const Color(0xFFEC4899), // Rosa
      const Color(0xFF6366F1), // Índigo claro
      const Color(0xFF14B8A6), // Verde turquesa
    ];
    return categoryColors[index % categoryColors.length];
  }

  /// Obtiene un ícono distintivo para cada categoría
  IconData _getCategoryIcon(int index) {
    final List<IconData> categoryIcons = [
      Icons.storefront_rounded,
      Icons.local_offer_rounded,
      Icons.campaign_rounded,
      Icons.newspaper_rounded,
      Icons.photo_library_rounded,
      Icons.video_library_rounded,
      Icons.branding_watermark_rounded,
      Icons.ads_click_rounded,
    ];
    return categoryIcons[index % categoryIcons.length];
  }

  @override
  Widget build(BuildContext context) {
    

    return Scaffold(
      backgroundColor: _systemStone,
      body: SafeArea(
        child: Column(
          children: [
            // CABECERA DISTINTIVA
            _buildHeader(context),
            
            // CONTENIDO PRINCIPAL
            Expanded(
              child: ValueListenableBuilder<List<dynamic>>(
                valueListenable: widget.queueManager.publicidadSeccionesNotifier,
                builder: (context, secciones, _) {
                  if (secciones.isEmpty) {
                    return _buildEmptyState(context);
                  }

                  return _buildCategoriesGrid(context, secciones);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Construye la cabecera de la pantalla
  Widget _buildHeader(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: context.wp(4),
            vertical: context.hp(1.5),
          ),
          child: Row(
            children: [
              // Botón de retroceso
              GestureDetector(
                onTap: () => _resetDeviceRole(context),
                onLongPress: () => _resetDeviceRole(context),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _systemSlate.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.arrow_back_rounded,
                    color: _systemSlate,
                    size: context.sp(2.5),
                  ),
                ),
              ),
              
              SizedBox(width: context.wp(3)),
              
              // Título y descripción
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CONTENIDO PUBLICITARIO',
                      style: TextStyle(
                        fontSize: context.isTabletOrTv ? context.sp(1.9) : context.sp(2.6),
                        fontWeight: FontWeight.w800,
                        color: _systemIndigo,
                        letterSpacing: 0.8,
                      ),
                    ),
                    SizedBox(height: context.hp(0.3)),
                    Text(
                      'Explora categorías de contenido visual',
                      style: TextStyle(
                        fontSize: context.isTabletOrTv ? context.sp(1.3) : context.sp(1.7),
                        color: _systemSlate.withValues(alpha: 0.7),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Construye el estado vacío cuando no hay categorías
  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(context.wp(8)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: EdgeInsets.all(context.sp(3)),
              decoration: BoxDecoration(
                color: _systemSlate.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.category_rounded,
                size: context.sp(6),
                color: _systemSlate.withValues(alpha: 0.5),
              ),
            ),
            SizedBox(height: context.hp(2)),
            Text(
              'No hay categorías configuradas',
              style: TextStyle(
                fontSize: context.isTabletOrTv ? context.sp(2) : context.sp(2.5),
                fontWeight: FontWeight.w600,
                color: _systemSlate,
              ),
            ),
            SizedBox(height: context.hp(1)),
            Text(
              'Configura las categorías publicitarias en el panel de control',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: context.isTabletOrTv ? context.sp(1.4) : context.sp(1.8),
                color: _systemSlate.withValues(alpha: 0.6),
                
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Construye la cuadrícula de categorías
  Widget _buildCategoriesGrid(BuildContext context, List<dynamic> secciones) {
    
    final int crossAxisCount = context.isTabletOrTv ? 3 : 2;

    return Padding(
      padding: EdgeInsets.all(context.sp(2.5)),
      child: GridView.builder(
        padding: EdgeInsets.zero,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          crossAxisSpacing: context.sp(2.5),
          mainAxisSpacing: context.sp(2.5),
          childAspectRatio: 0.9,
        ),
        itemCount: secciones.length,
        itemBuilder: (context, index) {
          final seccion = Map<String, dynamic>.from(secciones[index]);
          final nombre = seccion['nombre']?.toString() ?? 'Sin nombre';
          final imagenes = seccion['imagenes'] as List<dynamic>? ?? [];
          final categoryColor = _getCategoryColor(index);
          final categoryIcon = _getCategoryIcon(index);

          return _buildCategoryCard(
            context: context,
            nombre: nombre,
            imagenes: imagenes,
            color: categoryColor,
            icon: categoryIcon,
            seccion: seccion,
          );
        },
      ),
    );
  }

  /// Construye una tarjeta de categoría individual
  Widget _buildCategoryCard({
    required BuildContext context,
    required String nombre,
    required List<dynamic> imagenes,
    required Color color,
    required IconData icon,
    required Map<String, dynamic> seccion,
  }) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: color.withValues(alpha: 0.15),
          width: 1.5,
        ),
      ),
      child: InkWell(
        onTap: () => _navigateToCarousel(seccion),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: EdgeInsets.all(context.sp(2)),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Ícono de categoría
              Container(
                padding: EdgeInsets.all(context.sp(1.5)),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: context.isTabletOrTv ? context.sp(3.5) : context.sp(4.5),
                  color: color,
                ),
              ),
              
              SizedBox(height: context.hp(1.2)),
              
              // Nombre de categoría
              Text(
                nombre.toUpperCase(),
                style: TextStyle(
                  fontSize: context.isTabletOrTv ? context.sp(1.6) : context.sp(2.2),
                  fontWeight: FontWeight.w700,
                  color: _systemSlate,
                  letterSpacing: 0.5,
                ),
                
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              
              SizedBox(height: context.hp(0.8)),
              
              // Contador de imágenes
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.photo_library_rounded,
                      size: context.sp(1.4),
                      color: color,
                    ),
                    SizedBox(width: 4),
                    Text(
                      '${imagenes.length} ${imagenes.length == 1 ? 'imagen' : 'imágenes'}',
                      style: TextStyle(
                        fontSize: context.isTabletOrTv ? context.sp(1.2) : context.sp(1.4),
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
              
              SizedBox(height: context.hp(0.8)),
              
              // Indicador de acción
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _systemSlate.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Ver contenido',
                  style: TextStyle(
                    fontSize: context.isTabletOrTv ? context.sp(1.1) : context.sp(1.3),
                    color: _systemSlate.withValues(alpha: 0.8),
                    fontWeight: FontWeight.w500,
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


