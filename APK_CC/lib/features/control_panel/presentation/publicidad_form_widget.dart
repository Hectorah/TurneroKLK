import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../../core/models/system_config.dart';
import '../../../core/services/queue_manager.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common/common_widgets.dart';

/// Módulo de gestión multimedia (Imágenes y Videos de Publicidad) bajo Material 3.
/// Conserva intacto el flujo de carga HTTP multipart y sincronización WebSocket.
class PublicidadFormWidget extends StatefulWidget {
  final QueueManager queueManager;

  const PublicidadFormWidget({super.key, required this.queueManager});

  @override
  State<PublicidadFormWidget> createState() => _PublicidadFormWidgetState();
}

class _PublicidadFormWidgetState extends State<PublicidadFormWidget> {
  bool _isUploading = false;
  int? _uploadingSectionIndex;

  void _addSection() {
    final formKey = GlobalKey<FormState>();
    final TextEditingController nameController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nueva Sección Publicitaria'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: nameController,
            decoration: const InputDecoration(
              labelText: 'Nombre de la categoría',
              hintText: 'Ej: Ofertas, Combos, Promociones',
              prefixIcon: Icon(Icons.folder_outlined),
            ),
            textCapitalization: TextCapitalization.words,
            autofocus: true,
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Ingresa un nombre' : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () {
              if (!(formKey.currentState?.validate() ?? false)) return;
              final name = nameController.text.trim();
              final current = List<dynamic>.from(
                widget.queueManager.publicidadSeccionesNotifier.value,
              );
              current.add({
                'id': DateTime.now().millisecondsSinceEpoch.toString(),
                'nombre': name,
                'imagenes': [],
              });
              widget.queueManager.updatePublicidadSecciones(current);
              Navigator.pop(ctx);
              AppSnackBar.show(
                context,
                message: 'Sección "$name" creada.',
                type: AppFeedbackType.success,
              );
            },
            child: const Text('Crear'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteSection(int index, String nombre) async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Eliminar Sección',
      message:
          '¿Estás seguro de eliminar "$nombre" y todos sus archivos multimedia?',
      confirmLabel: 'Eliminar',
      icon: Icons.delete_outline_rounded,
    );
    if (confirmed && mounted) {
      final current = List<dynamic>.from(
        widget.queueManager.publicidadSeccionesNotifier.value,
      );
      current.removeAt(index);
      widget.queueManager.updatePublicidadSecciones(current);
      AppSnackBar.show(
        context,
        message: 'Sección "$nombre" eliminada.',
        type: AppFeedbackType.info,
      );
    }
  }

  Future<void> _addMedia(int sectionIndex) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.media,
        withData: true,
      );

      if (result == null || result.files.isEmpty) return;

      final file = result.files.first;
      if (file.bytes == null) {
        if (mounted) {
          AppSnackBar.show(
            context,
            message: 'No se pudo leer el archivo seleccionado.',
            type: AppFeedbackType.error,
          );
        }
        return;
      }

      await _uploadFile(sectionIndex, file.bytes!, file.name);
    } catch (e) {
      if (mounted) {
        AppSnackBar.show(
          context,
          message: 'Error al abrir el selector: $e',
          type: AppFeedbackType.error,
        );
      }
    }
  }

  Future<void> _uploadFile(
    int sectionIndex,
    List<int> bytes,
    String filename,
  ) async {
    if (!mounted) return;
    setState(() {
      _isUploading = true;
      _uploadingSectionIndex = sectionIndex;
    });

    try {
      final serverIp = widget.queueManager.webSocketService.getServerIp();
      final baseUrl = serverIp.startsWith('http') ? serverIp : 'http://$serverIp';
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/api/publicidad/upload'),
      );

      request.files.add(
        http.MultipartFile.fromBytes('imagen', bytes, filename: filename),
      );

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        final jsonResponse = jsonDecode(response.body);
        if (jsonResponse['success'] == true) {
          final imageUrl = jsonResponse['data']['imageUrl'] as String;
          final current = List<dynamic>.from(
            widget.queueManager.publicidadSeccionesNotifier.value,
          );
          final section = Map<String, dynamic>.from(current[sectionIndex]);
          final imagenes = List<dynamic>.from(section['imagenes'] ?? []);
          imagenes.add(imageUrl);
          section['imagenes'] = imagenes;
          current[sectionIndex] = section;
          widget.queueManager.updatePublicidadSecciones(current);
          if (mounted) {
            AppSnackBar.show(
              context,
              message: 'Archivo "$filename" subido correctamente.',
              type: AppFeedbackType.success,
            );
          }
        }
      } else {
        throw Exception('HTTP ${response.statusCode}');
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.show(
          context,
          message: 'Error subiendo archivo: $e',
          type: AppFeedbackType.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
          _uploadingSectionIndex = null;
        });
      }
    }
  }

  Future<void> _deleteImage(int sectionIndex, int imageIndex) async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Eliminar Archivo',
      message: '¿Deseas quitar este archivo multimedia de la sección?',
      confirmLabel: 'Eliminar',
      icon: Icons.delete_outline_rounded,
    );
    if (!confirmed || !mounted) return;

    final current = List<dynamic>.from(
      widget.queueManager.publicidadSeccionesNotifier.value,
    );
    final section = Map<String, dynamic>.from(current[sectionIndex]);
    final imagenes = List<dynamic>.from(section['imagenes'] ?? []);
    imagenes.removeAt(imageIndex);
    section['imagenes'] = imagenes;
    current[sectionIndex] = section;
    widget.queueManager.updatePublicidadSecciones(current);
    AppSnackBar.show(
      context,
      message: 'Archivo eliminado de la sección.',
      type: AppFeedbackType.info,
    );
  }

  Future<String?> _askAdminPinIfNeeded(SystemConfig cfg) async {
    if (!cfg.hasAdminPin) return null;
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('PIN de Administrador'),
        content: TextFormField(
          controller: ctrl,
          obscureText: true,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Ingresa el PIN para guardar',
            prefixIcon: Icon(Icons.lock_outline_rounded),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
  }

  Future<void> _updateKioskIdleConfig(
    SystemConfig cfg,
    Map<String, dynamic> patch,
  ) async {
    final pin = await _askAdminPinIfNeeded(cfg);
    if (cfg.hasAdminPin && pin == null) return;
    widget.queueManager.updateSystemConfig(patch, adminPin: pin);
    if (mounted) {
      AppSnackBar.show(
        context,
        message: 'Configuración de publicidad en Kiosco actualizada.',
        type: AppFeedbackType.success,
        duration: const Duration(seconds: 2),
      );
    }
  }

  String _formatIdleTimeLabel(int seconds) {
    if (seconds < 60) return '$seconds segundos';
    final mins = seconds ~/ 60;
    final rem = seconds % 60;
    if (rem == 0) return mins == 1 ? '1 minuto' : '$mins minutos';
    return '$mins min ${rem}s';
  }

  String _buildImageUrl(String url) {
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    String baseUrl = widget.queueManager.webSocketService.getServerIp();
    if (!baseUrl.startsWith('http')) baseUrl = 'http://$baseUrl';
    return '$baseUrl$url';
  }

  @override
  Widget build(BuildContext context) {
    final Color primary = Theme.of(context).colorScheme.primary;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return ValueListenableBuilder<List<dynamic>>(
      valueListenable: widget.queueManager.publicidadSeccionesNotifier,
      builder: (context, secciones, _) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1020),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. CONFIGURACIÓN GLOBAL DE REPRODUCCIÓN (REVELACIÓN PROGRESIVA)
                  ValueListenableBuilder<Map<String, dynamic>>(
                    valueListenable: widget.queueManager.publicidadConfigNotifier,
                    builder: (context, config, _) {
                      final int tiempo = config['tiempoSegundos'] ?? 5;
                      final String transicion = config['transicionTipo'] ?? 'fade';

                      return SectionCard(
                        title: 'Configuración de Reproducción TV',
                        subtitle:
                            'Duración por imagen ($tiempo s) y efecto de transición',
                        icon: Icons.slideshow_rounded,
                        accentColor: primary,
                        collapsible: true,
                        initiallyExpanded: false,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final bool isWide = constraints.maxWidth >= 520;
                            final tiempoField = DropdownButtonFormField<int>(
                              initialValue: tiempo,
                              decoration: const InputDecoration(
                                labelText: 'Tiempo por imagen',
                                prefixIcon: Icon(Icons.timer_outlined),
                              ),
                              items: [3, 5, 10, 15, 20, 30].map((int seconds) {
                                return DropdownMenuItem<int>(
                                  value: seconds,
                                  child: Text('$seconds segundos'),
                                );
                              }).toList(),
                              onChanged: (val) {
                                if (val != null) {
                                  final newConfig =
                                      Map<String, dynamic>.from(config);
                                  newConfig['tiempoSegundos'] = val;
                                  widget.queueManager
                                      .updatePublicidadConfig(newConfig);
                                }
                              },
                            );

                            final transitionField =
                                DropdownButtonFormField<String>(
                              initialValue: transicion,
                              decoration: const InputDecoration(
                                labelText: 'Efecto de transición',
                                prefixIcon: Icon(Icons.auto_awesome_motion_rounded),
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'fade',
                                  child: Text('Desvanecer (Fade)'),
                                ),
                                DropdownMenuItem(
                                  value: 'slide_h',
                                  child: Text('Deslizar Horizontal'),
                                ),
                                DropdownMenuItem(
                                  value: 'slide_v',
                                  child: Text('Deslizar Vertical'),
                                ),
                                DropdownMenuItem(
                                  value: 'scale',
                                  child: Text('Acercar (Zoom)'),
                                ),
                                DropdownMenuItem(
                                  value: 'none',
                                  child: Text('Sin transición'),
                                ),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  final newConfig =
                                      Map<String, dynamic>.from(config);
                                  newConfig['transicionTipo'] = val;
                                  widget.queueManager
                                      .updatePublicidadConfig(newConfig);
                                }
                              },
                            );

                            if (isWide) {
                              return Row(
                                children: [
                                  Expanded(child: tiempoField),
                                  const SizedBox(width: AppSpacing.md),
                                  Expanded(child: transitionField),
                                ],
                              );
                            }
                            return Column(
                              children: [
                                tiempoField,
                                const SizedBox(height: AppSpacing.sm),
                                transitionField,
                              ],
                            );
                          },
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),

                  // 1B. PUBLICIDAD POR INACTIVIDAD EN KIOSCO DIGITAL
                  ValueListenableBuilder<SystemConfig>(
                    valueListenable: widget.queueManager.systemConfigNotifier,
                    builder: (context, sysCfg, _) {
                      final bool idleEnabled = sysCfg.kioskIdleEnabled;
                      final int idleSeconds = sysCfg.kioskIdleSeconds;
                      final String selectedSectionId = sysCfg.kioskIdleSectionId;

                      final List<int> allowedSeconds = [
                        15,
                        30,
                        60,
                        120,
                        180,
                        300,
                        if (![15, 30, 60, 120, 180, 300]
                            .contains(idleSeconds))
                          idleSeconds,
                      ]..sort();

                      final validSectionIds = secciones
                          .map((s) => s['id']?.toString() ?? '')
                          .where((id) => id.isNotEmpty)
                          .toSet();
                      final String currentSectionValue =
                          validSectionIds.contains(selectedSectionId)
                              ? selectedSectionId
                              : '';

                      return SectionCard(
                        title: 'Publicidad en Kiosco (Inactividad)',
                        subtitle: idleEnabled
                            ? 'Activa tras ${_formatIdleTimeLabel(idleSeconds)} sin interacción'
                            : 'Desactivada actualmente',
                        icon: Icons.touch_app_rounded,
                        accentColor: const Color(0xFF0D9488),
                        collapsible: true,
                        initiallyExpanded: false,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SettingSwitchTile(
                              title: 'Mostrar carrusel al estar inactivo',
                              subtitle:
                                  'Reproduce videos e imágenes en Kiosco hasta que el cliente toque la pantalla',
                              icon: Icons.play_lesson_rounded,
                              value: idleEnabled,
                              activeColor: const Color(0xFF0D9488),
                              onChanged: (val) => _updateKioskIdleConfig(
                                sysCfg,
                                {'kioskIdleEnabled': val},
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final bool isWide = constraints.maxWidth >= 520;
                                final timeField = DropdownButtonFormField<int>(
                                  initialValue: idleSeconds,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Tiempo de inactividad',
                                    prefixIcon: Icon(Icons.hourglass_bottom_rounded),
                                  ),
                                  items: allowedSeconds.map((sec) {
                                    return DropdownMenuItem<int>(
                                      value: sec,
                                      child: Text(_formatIdleTimeLabel(sec)),
                                    );
                                  }).toList(),
                                  onChanged: idleEnabled
                                      ? (val) {
                                          if (val != null) {
                                            _updateKioskIdleConfig(
                                              sysCfg,
                                              {'kioskIdleSeconds': val},
                                            );
                                          }
                                        }
                                      : null,
                                );

                                final sectionField =
                                    DropdownButtonFormField<String>(
                                  initialValue: currentSectionValue,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Contenido a mostrar',
                                    prefixIcon: Icon(Icons.perm_media_rounded),
                                  ),
                                  items: [
                                    const DropdownMenuItem<String>(
                                      value: '',
                                      child: Text(
                                        'Todas las secciones (imágenes y videos)',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    ...secciones.map((s) {
                                      final id = s['id']?.toString() ?? '';
                                      final nombre =
                                          s['nombre']?.toString() ?? 'Sección';
                                      final count =
                                          (s['imagenes'] as List<dynamic>? ?? [])
                                              .length;
                                      return DropdownMenuItem<String>(
                                        value: id,
                                        child: Text(
                                          '$nombre ($count archivos)',
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      );
                                    }),
                                  ],
                                  onChanged: idleEnabled
                                      ? (val) {
                                          if (val != null) {
                                            _updateKioskIdleConfig(
                                              sysCfg,
                                              {'kioskIdleSectionId': val},
                                            );
                                          }
                                        }
                                      : null,
                                );

                                if (isWide) {
                                  return Row(
                                    children: [
                                      Expanded(child: timeField),
                                      const SizedBox(width: AppSpacing.md),
                                      Expanded(child: sectionField),
                                    ],
                                  );
                                }
                                return Column(
                                  children: [
                                    timeField,
                                    const SizedBox(height: AppSpacing.sm),
                                    sectionField,
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),

                  // 2. ENCABEZADO Y RECOMENDACIÓN DE FORMATO
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Secciones Multimedia',
                              style: textTheme.titleLarge,
                            ),
                            Text(
                              'Imágenes JPG/WebP 1920x1080 (16:9) o videos MP4/WebM',
                              style: textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      ElevatedButton.icon(
                        onPressed: _addSection,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Nueva Sección'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),

                  if (secciones.isEmpty)
                    Card(
                      child: EmptyStateWidget(
                        icon: Icons.perm_media_outlined,
                        title: 'Sin secciones publicitarias',
                        subtitle:
                            'Crea una sección para organizar y subir tus imágenes y videos.',
                        actionLabel: 'Crear primera sección',
                        onAction: _addSection,
                      ),
                    )
                  else
                    ...secciones.asMap().entries.map((entry) {
                      final index = entry.key;
                      final seccion = Map<String, dynamic>.from(entry.value);
                      final nombre = seccion['nombre']?.toString() ?? 'Sin nombre';
                      final imagenes =
                          List<dynamic>.from(seccion['imagenes'] ?? []);
                      final bool uploadingHere =
                          _isUploading && _uploadingSectionIndex == index;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: SectionCard(
                          title: nombre.toUpperCase(),
                          subtitle:
                              '${imagenes.length} ${imagenes.length == 1 ? 'archivo' : 'archivos'} cargados',
                          icon: Icons.folder_copy_rounded,
                          accentColor: primary,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ElevatedButton.icon(
                                onPressed: _isUploading
                                    ? null
                                    : () => _addMedia(index),
                                icon: uploadingHere
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(Icons.upload_file_rounded,
                                        size: 18),
                                label: Text(
                                    uploadingHere ? 'Subiendo...' : 'Subir'),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              IconButton(
                                onPressed: () => _deleteSection(index, nombre),
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  color: AppColors.error,
                                ),
                                tooltip: 'Eliminar sección',
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (uploadingHere) ...[
                                const LinearProgressIndicator(),
                                const SizedBox(height: AppSpacing.sm),
                              ],
                              if (imagenes.isEmpty)
                                EmptyStateWidget(
                                  icon: Icons.add_photo_alternate_outlined,
                                  title: 'Sin archivos en "$nombre"',
                                  subtitle:
                                      'Sube imágenes o videos para reproducir en esta categoría.',
                                  actionLabel: 'Subir imagen o video',
                                  onAction: () => _addMedia(index),
                                )
                              else
                                LayoutBuilder(
                                  builder: (context, constraints) {
                                    final double w = constraints.maxWidth;
                                    final int cols = w >= 820
                                        ? 4
                                        : w >= 540
                                            ? 3
                                            : w >= 340
                                                ? 2
                                                : 1;
                                    return GridView.builder(
                                      shrinkWrap: true,
                                      physics:
                                          const NeverScrollableScrollPhysics(),
                                      itemCount: imagenes.length,
                                      gridDelegate:
                                          SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: cols,
                                        crossAxisSpacing: AppSpacing.sm,
                                        mainAxisSpacing: AppSpacing.sm,
                                        childAspectRatio: 1.28,
                                      ),
                                      itemBuilder: (_, imgIndex) {
                                        final imgUrl =
                                            imagenes[imgIndex].toString();
                                        return MediaCard(
                                          url: _buildImageUrl(imgUrl),
                                          onDelete: () =>
                                              _deleteImage(index, imgIndex),
                                        );
                                      },
                                    );
                                  },
                                ),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
