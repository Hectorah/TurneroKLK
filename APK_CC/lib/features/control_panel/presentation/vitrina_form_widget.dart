import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/models/producto_carrusel.dart';
import '../../../core/services/queue_manager.dart';
import '../../../core/services/vitrina_controller.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common/common_widgets.dart';

/// Gestión de Vitrina Digital (Colores LED del área, Logo y Carruseles A/B).
/// Organizado con revelación progresiva, selector de carrusel y tarjetas responsivas.
class VitrinaFormWidget extends StatefulWidget {
  final QueueManager queueManager;

  const VitrinaFormWidget({super.key, required this.queueManager});

  @override
  State<VitrinaFormWidget> createState() => _VitrinaFormWidgetState();
}

class _VitrinaFormWidgetState extends State<VitrinaFormWidget> {
  final ImagePicker _picker = ImagePicker();
  final VitrinaController _controller = VitrinaController.instance;

  String _selectedAreaId = '';
  String _selectedCarrusel = 'A';
  final Map<int, XFile?> _selectedImages = {};
  final Map<String, TextEditingController> _textControllers = {};
  XFile? _selectedLogo;
  final Set<int> _savingProductIds = {};
  bool _isSavingLogo = false;

  @override
  void initState() {
    super.initState();
    final areas = widget.queueManager.areasNotifier.value;
    if (areas.isNotEmpty) {
      _selectedAreaId = areas.first['id'] as String;
    }
    _controller.productosNotifier.addListener(_initControllers);
    _initControllers();
  }

  @override
  void dispose() {
    _controller.productosNotifier.removeListener(_initControllers);
    for (final controller in _textControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _initControllers() {
    final productos = _controller.productosNotifier.value;
    for (final p in productos) {
      _getOrCreateController('tag_${p.id}', p.tag);
      _getOrCreateController('nombre_${p.id}', p.nombre);
      _getOrCreateController('desc_${p.id}', p.descripcion);
      _getOrCreateController('precio_${p.id}', p.precio);
    }
    if (mounted) setState(() {});
  }

  TextEditingController _getOrCreateController(String key, String initialValue) {
    if (!_textControllers.containsKey(key)) {
      _textControllers[key] = TextEditingController(text: initialValue);
    }
    return _textControllers[key]!;
  }

  Future<void> _pickImageForProduct(int productId) async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );
      if (image != null && mounted) {
        setState(() => _selectedImages[productId] = image);
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.show(
          context,
          message: 'Error al seleccionar imagen: $e',
          type: AppFeedbackType.error,
        );
      }
    }
  }

  Future<void> _pickLogoImage() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 90,
      );
      if (image != null && mounted) {
        setState(() => _selectedLogo = image);
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.show(
          context,
          message: 'Error al seleccionar logo: $e',
          type: AppFeedbackType.error,
        );
      }
    }
  }

  Future<void> _saveProduct(ProductoCarrusel producto) async {
    if (_savingProductIds.contains(producto.id)) return;

    setState(() => _savingProductIds.add(producto.id));

    final updated = producto.copyWith(
      tag: _textControllers['tag_${producto.id}']?.text ?? producto.tag,
      nombre: _textControllers['nombre_${producto.id}']?.text ?? producto.nombre,
      descripcion:
          _textControllers['desc_${producto.id}']?.text ?? producto.descripcion,
      precio: _textControllers['precio_${producto.id}']?.text ?? producto.precio,
    );

    final bool success = await _controller.updateProducto(
      updated,
      imagenFile: _selectedImages[producto.id],
    );

    if (!mounted) return;
    setState(() {
      _savingProductIds.remove(producto.id);
      if (success) _selectedImages.remove(producto.id);
    });

    HapticFeedback.mediumImpact();
    AppSnackBar.show(
      context,
      message: success
          ? '${updated.nombre} actualizado correctamente.'
          : 'Error al actualizar ${updated.nombre}.',
      type: success ? AppFeedbackType.success : AppFeedbackType.error,
    );
  }

  Future<void> _saveLogo() async {
    if (_selectedLogo == null || _isSavingLogo) return;
    setState(() => _isSavingLogo = true);

    final bool success = await _controller.updateLogo(_selectedLogo!);

    if (!mounted) return;
    setState(() {
      _isSavingLogo = false;
      if (success) _selectedLogo = null;
    });

    HapticFeedback.mediumImpact();
    AppSnackBar.show(
      context,
      message: success
          ? 'Logo actualizado correctamente.'
          : 'Error al actualizar el logo.',
      type: success ? AppFeedbackType.success : AppFeedbackType.error,
    );
  }

  void _showColorPicker(
    BuildContext context,
    Color initialColor,
    String title,
    void Function(Color) onColorSelected,
  ) {
    Color pickerColor = initialColor;
    final hexController = TextEditingController(
      text: colorToHex(initialColor, includeHashSign: true),
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.palette_rounded, color: Theme.of(ctx).colorScheme.primary),
            const SizedBox(width: AppSpacing.xs),
            Expanded(child: Text(title)),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ColorPicker(
                pickerColor: pickerColor,
                onColorChanged: (c) {
                  pickerColor = c;
                  hexController.text = colorToHex(c, includeHashSign: true);
                },
                enableAlpha: false,
                labelTypes: const [],
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: hexController,
                decoration: const InputDecoration(
                  labelText: 'Código HEX',
                  hintText: '#FF0000',
                  prefixIcon: Icon(Icons.tag_rounded),
                ),
                onFieldSubmitted: (val) {
                  try {
                    final hex = val.replaceAll('#', '');
                    final parsed = Color(int.parse('FF$hex', radix: 16));
                    pickerColor = parsed;
                    hexController.text = colorToHex(parsed, includeHashSign: true);
                  } catch (_) {}
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () {
              onColorSelected(pickerColor);
              Navigator.pop(ctx);
            },
            child: const Text('Aplicar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Color primary = Theme.of(context).colorScheme.primary;

    return ValueListenableBuilder<List<ProductoCarrusel>>(
      valueListenable: _controller.productosNotifier,
      builder: (context, productos, _) {
        if (productos.isEmpty) {
          return EmptyStateWidget(
            icon: Icons.storefront_outlined,
            title: 'Cargando productos de la vitrina',
            subtitle:
                'Verifica que el servidor esté conectado o crea un área para inicializar productos.',
            actionLabel: 'Reintentar',
            onAction: () => _controller.fetchProductos(),
          );
        }

        final productosDelArea =
            productos.where((p) => p.areaId == _selectedAreaId).toList();
        final productosA =
            productosDelArea.where((p) => p.carrusel == 'A').toList();
        final productosB =
            productosDelArea.where((p) => p.carrusel == 'B').toList();
        final activeList = _selectedCarrusel == 'A' ? productosA : productosB;

        return SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1080),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. SELECTOR DE ÁREA
                  ValueListenableBuilder<List<dynamic>>(
                    valueListenable: widget.queueManager.areasNotifier,
                    builder: (context, areas, _) {
                      if (areas.isEmpty) return const SizedBox.shrink();
                      final areaIds = areas.map((a) => a['id'] as String).toList();
                      final currentAreaId = areaIds.contains(_selectedAreaId)
                          ? _selectedAreaId
                          : areaIds.first;
                      if (_selectedAreaId != currentAreaId) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) setState(() => _selectedAreaId = currentAreaId);
                        });
                      }

                      return DropdownButtonFormField<String>(
                        initialValue: currentAreaId,
                        decoration: const InputDecoration(
                          labelText: 'Área de la Vitrina',
                          prefixIcon: Icon(Icons.store_rounded),
                        ),
                        items: areas.map<DropdownMenuItem<String>>((area) {
                          return DropdownMenuItem<String>(
                            value: area['id'] as String,
                            child: Text(
                              area['nombre'] as String? ?? area['id'] as String,
                            ),
                          );
                        }).toList(),
                        onChanged: (newAreaId) {
                          if (newAreaId != null) {
                            setState(() => _selectedAreaId = newAreaId);
                          }
                        },
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),

                  // 2. COLORES DEL VISOR LED (COLAPSABLE)
                  _buildLedColorsSection(context),
                  const SizedBox(height: AppSpacing.md),

                  // 3. LOGO DE LA TIENDA (COLAPSABLE)
                  _buildLogoSection(context, primary),
                  const SizedBox(height: AppSpacing.md),

                  // 4. SELECTOR DE CARRUSEL (A / B)
                  SectionCard(
                    title: 'Productos de la Vitrina',
                    subtitle: 'Edita los carruseles laterales del Visor LED',
                    icon: Icons.view_carousel_rounded,
                    accentColor: primary,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SegmentedButton<String>(
                          segments: [
                            ButtonSegment<String>(
                              value: 'A',
                              icon: const Icon(Icons.west_rounded),
                              label: Text('Carrusel Izquierdo (${productosA.length})'),
                            ),
                            ButtonSegment<String>(
                              value: 'B',
                              icon: const Icon(Icons.east_rounded),
                              label: Text('Carrusel Derecho (${productosB.length})'),
                            ),
                          ],
                          selected: {_selectedCarrusel},
                          onSelectionChanged: (selection) {
                            setState(() => _selectedCarrusel = selection.first);
                          },
                        ),
                        const SizedBox(height: AppSpacing.md),
                        if (activeList.isEmpty)
                          const EmptyStateWidget(
                            icon: Icons.inventory_2_outlined,
                            title: 'Sin productos en este carrusel',
                            subtitle:
                                'No hay productos asignados al carrusel seleccionado para esta área.',
                          )
                        else
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final bool isTwoCol = constraints.maxWidth >= 760;
                              if (!isTwoCol) {
                                return Column(
                                  children: activeList
                                      .map((p) => Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: AppSpacing.sm,
                                            ),
                                            child: _buildProductCard(context, p),
                                          ))
                                      .toList(),
                                );
                              }
                              return Wrap(
                                spacing: AppSpacing.md,
                                runSpacing: AppSpacing.md,
                                children: activeList.map((p) {
                                  return SizedBox(
                                    width: (constraints.maxWidth - AppSpacing.md) / 2,
                                    child: _buildProductCard(context, p),
                                  );
                                }).toList(),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLedColorsSection(BuildContext context) {
    return ValueListenableBuilder<List<dynamic>>(
      valueListenable: widget.queueManager.areasNotifier,
      builder: (context, areas, _) {
        final areaData = areas.firstWhere(
          (a) => a['id'] == _selectedAreaId,
          orElse: () => <String, dynamic>{},
        );
        if (areaData.isEmpty) return const SizedBox.shrink();

        Color parsedPrimary;
        Color parsedSecondary;
        try {
          final pStr = (areaData['ledColorPrimary'] as String? ?? '0xFFD32F2F')
              .replaceFirst('0x', '');
          parsedPrimary = Color(int.parse(pStr, radix: 16));
        } catch (_) {
          parsedPrimary = const Color(0xFFD32F2F);
        }
        try {
          final sStr = (areaData['ledColorSecondary'] as String? ?? '0xFFFFD600')
              .replaceFirst('0x', '');
          parsedSecondary = Color(int.parse(sStr, radix: 16));
        } catch (_) {
          parsedSecondary = const Color(0xFFFFD600);
        }

        return SectionCard(
          title: 'Colores del Visor LED',
          subtitle: 'Configuración independiente de esta pantalla de TV',
          icon: Icons.tv_rounded,
          accentColor: parsedPrimary,
          collapsible: true,
          initiallyExpanded: false,
          child: Row(
            children: [
              Expanded(
                child: _colorTileButton(
                  label: 'Color Primario',
                  hint: 'Bordes, luces y divisores',
                  color: parsedPrimary,
                  textColor: Colors.white,
                  onTap: () {
                    _showColorPicker(context, parsedPrimary, 'Color Primario LED',
                        (newColor) {
                      final hex =
                          '0xFF${newColor.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
                      final secondary =
                          '0xFF${parsedSecondary.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
                      widget.queueManager
                          .updateAreaColors(_selectedAreaId, hex, secondary);
                    });
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: _colorTileButton(
                  label: 'Color Secundario',
                  hint: 'Títulos y etiquetas',
                  color: parsedSecondary,
                  textColor: Colors.black87,
                  onTap: () {
                    _showColorPicker(
                        context, parsedSecondary, 'Color Secundario LED',
                        (newColor) {
                      final primary =
                          '0xFF${parsedPrimary.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
                      final hex =
                          '0xFF${newColor.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
                      widget.queueManager
                          .updateAreaColors(_selectedAreaId, primary, hex);
                    });
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _colorTileButton({
    required String label,
    required String hint,
    required Color color,
    required Color textColor,
    required VoidCallback onTap,
  }) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: textTheme.labelLarge),
        Text(hint, style: textTheme.bodySmall),
        const SizedBox(height: AppSpacing.xs),
        Material(
          color: color,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: onTap,
            child: Container(
              height: 48,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: Colors.black12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.colorize_rounded, color: textColor, size: 18),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    'Cambiar',
                    style: TextStyle(
                      color: textColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLogoSection(BuildContext context, Color primary) {
    return SectionCard(
      title: 'Logo Corporativo de la Tienda',
      subtitle: 'Se muestra en Kiosco, Estadísticas y Selección de Rol',
      icon: Icons.storefront_rounded,
      accentColor: primary,
      collapsible: true,
      initiallyExpanded: false,
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: _buildLogoPreview(),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                  onPressed: _pickLogoImage,
                  icon: const Icon(Icons.photo_library_rounded, size: 18),
                  label: Text(
                    _selectedLogo != null ? 'Cambiar Selección' : 'Seleccionar Logo',
                  ),
                ),
                if (_selectedLogo != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  ElevatedButton.icon(
                    onPressed: _isSavingLogo ? null : _saveLogo,
                    icon: _isSavingLogo
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.cloud_upload_rounded, size: 18),
                    label: Text(_isSavingLogo ? 'Subiendo...' : 'Subir Logo'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLogoPreview() {
    const double size = 76;

    if (_selectedLogo != null) {
      return kIsWeb
          ? Image.network(_selectedLogo!.path,
              width: size, height: size, fit: BoxFit.cover)
          : Image.file(File(_selectedLogo!.path),
              width: size, height: size, fit: BoxFit.cover);
    }

    return ValueListenableBuilder<String>(
      valueListenable: _controller.logoUrlNotifier,
      builder: (context, logoUrl, _) {
        if (logoUrl.isNotEmpty) {
          return CachedNetworkImage(
            imageUrl: logoUrl,
            width: size,
            height: size,
            fit: BoxFit.cover,
            placeholder: (_, _) => const ShimmerBox(width: size, height: size),
            errorWidget: (_, _, _) => _buildDefaultLogoPlaceholder(size),
          );
        }
        return _buildDefaultLogoPlaceholder(size);
      },
    );
  }

  Widget _buildDefaultLogoPlaceholder(double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Icon(
        Icons.add_photo_alternate_rounded,
        color: AppColors.textMuted,
        size: 32,
      ),
    );
  }

  Widget _buildProductCard(BuildContext context, ProductoCarrusel producto) {
    final bool isSaving = _savingProductIds.contains(producto.id);
    final XFile? selectedImage = _selectedImages[producto.id];
    final Color primary = Theme.of(context).colorScheme.primary;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: () => _pickImageForProduct(producto.id),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    child: Stack(
                      children: [
                        _buildProductImage(producto, selectedImage),
                        Positioned.fill(
                          child: Container(
                            color: Colors.black.withValues(alpha: 0.28),
                            child: const Center(
                              child: Icon(
                                Icons.camera_alt_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    children: [
                      TextFormField(
                        controller: _textControllers['tag_${producto.id}']!,
                        decoration: const InputDecoration(
                          labelText: 'Etiqueta',
                          prefixIcon: Icon(Icons.label_outline_rounded, size: 18),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      TextFormField(
                        controller: _textControllers['nombre_${producto.id}']!,
                        decoration: const InputDecoration(
                          labelText: 'Nombre del Producto',
                          prefixIcon: Icon(Icons.title_rounded, size: 18),
                          isDense: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            TextFormField(
              controller: _textControllers['desc_${producto.id}']!,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Descripción',
                prefixIcon: Icon(Icons.description_outlined, size: 18),
                isDense: true,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _textControllers['precio_${producto.id}']!,
                    decoration: const InputDecoration(
                      labelText: 'Precio',
                      prefixIcon: Icon(Icons.attach_money_rounded, size: 18),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                ElevatedButton.icon(
                  onPressed: isSaving ? null : () => _saveProduct(producto),
                  icon: isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_rounded, size: 18),
                  label: Text(isSaving ? 'Guardando...' : 'Guardar'),
                ),
              ],
            ),
            if (selectedImage != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 16, color: primary),
                  const SizedBox(width: AppSpacing.xxs),
                  Expanded(
                    child: Text(
                      'Nueva imagen seleccionada. Presiona Guardar para subir.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: primary,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildProductImage(ProductoCarrusel producto, XFile? selectedImage) {
    const double imgSize = 88;

    if (selectedImage != null) {
      return kIsWeb
          ? Image.network(selectedImage.path,
              width: imgSize, height: imgSize, fit: BoxFit.cover)
          : Image.file(File(selectedImage.path),
              width: imgSize, height: imgSize, fit: BoxFit.cover);
    }

    return CachedNetworkImage(
      imageUrl: producto.imagenUrl,
      width: imgSize,
      height: imgSize,
      fit: BoxFit.cover,
      placeholder: (_, _) => const ShimmerBox(width: imgSize, height: imgSize),
      errorWidget: (_, _, _) => Container(
        width: imgSize,
        height: imgSize,
        color: AppColors.background,
        child: Icon(
          Icons.image_not_supported_rounded,
          color: AppColors.textMuted,
          size: 28,
        ),
      ),
    );
  }
}
