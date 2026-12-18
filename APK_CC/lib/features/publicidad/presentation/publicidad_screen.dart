import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/services/queue_manager.dart';
import '../../../core/services/role_service.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common/common_widgets.dart';
import '../../role_selection/presentation/role_selection_screen.dart';
import 'publicidad_carousel_screen.dart';

/// Pantalla de selección de categorías publicitarias con diseño limpio Material 3.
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

  Color _getCategoryColor(BuildContext context, int index) {
    final List<Color> categoryColors = [
      Theme.of(context).colorScheme.primary,
      const Color(0xFF0D9488),
      AppColors.warning,
      const Color(0xFF7C3AED),
      AppColors.success,
      const Color(0xFFEC4899),
      AppColors.info,
    ];
    return categoryColors[index % categoryColors.length];
  }

  IconData _getCategoryIcon(int index) {
    const List<IconData> categoryIcons = [
      Icons.storefront_rounded,
      Icons.local_offer_rounded,
      Icons.campaign_rounded,
      Icons.photo_library_rounded,
      Icons.video_library_rounded,
      Icons.ads_click_rounded,
    ];
    return categoryIcons[index % categoryIcons.length];
  }

  @override
  Widget build(BuildContext context) {
    final Color primary = Theme.of(context).colorScheme.primary;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _resetDeviceRole(context);
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: kIsWeb
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_rounded),
                  tooltip: 'Volver al inicio',
                  onPressed: () => _resetDeviceRole(context),
                )
              : null,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Contenido Publicitario',
              style: textTheme.titleLarge?.copyWith(color: primary),
            ),
            Text(
              'Explora categorías de contenido visual',
              style: textTheme.bodySmall,
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: ValueListenableBuilder<List<dynamic>>(
          valueListenable: widget.queueManager.publicidadSeccionesNotifier,
          builder: (context, secciones, _) {
            if (secciones.isEmpty) {
              return EmptyStateWidget(
                icon: Icons.perm_media_rounded,
                title: 'No hay categorías configuradas',
                subtitle:
                    'Crea secciones y sube imágenes o videos desde el Panel de Control.',
                actionLabel: 'Volver al inicio',
                onAction: () => _resetDeviceRole(context),
              );
            }

            return LayoutBuilder(
              builder: (context, constraints) {
                final double width = constraints.maxWidth;
                final int crossAxisCount = width >= 960
                    ? 4
                    : width >= 620
                        ? 3
                        : width >= 380
                            ? 2
                            : 1;

                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1120),
                    child: GridView.builder(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: crossAxisCount,
                        crossAxisSpacing: AppSpacing.md,
                        mainAxisSpacing: AppSpacing.md,
                        mainAxisExtent: 210,
                      ),
                      itemCount: secciones.length,
                      itemBuilder: (context, index) {
                        final seccion = Map<String, dynamic>.from(secciones[index]);
                        final nombre = seccion['nombre']?.toString() ?? 'Sin nombre';
                        final imagenes = seccion['imagenes'] as List<dynamic>? ?? [];
                        final categoryColor = _getCategoryColor(context, index);
                        final categoryIcon = _getCategoryIcon(index);

                        return Card(
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => _navigateToCarousel(seccion),
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(AppSpacing.sm),
                                    decoration: BoxDecoration(
                                      color: categoryColor.withValues(alpha: 0.1),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      categoryIcon,
                                      size: 32,
                                      color: categoryColor,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  Text(
                                    nombre.toUpperCase(),
                                    textAlign: TextAlign.center,
                                    style: textTheme.titleMedium,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  StatusBadge(
                                    label:
                                        '${imagenes.length} ${imagenes.length == 1 ? 'archivo' : 'archivos'}',
                                    color: categoryColor,
                                    icon: Icons.photo_library_rounded,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    ),
    );
  }
}
