import 'package:flutter/material.dart';
import '../../../core/services/queue_manager.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common/common_widgets.dart';

/// Gestión de Áreas y sus Mostradores asociados bajo Material 3.
/// Cada área puede tener 1 mostrador por defecto o múltiples mostradores.
class AreasFormWidget extends StatefulWidget {
  final QueueManager queueManager;

  const AreasFormWidget({super.key, required this.queueManager});

  @override
  State<AreasFormWidget> createState() => _AreasFormWidgetState();
}

class _AreasFormWidgetState extends State<AreasFormWidget> {
  void _showAreaDialog([Map<String, dynamic>? area]) {
    final bool isEditing = area != null;
    final formKey = GlobalKey<FormState>();
    final idController = TextEditingController(text: area?['id'] ?? '');
    final nameController = TextEditingController(text: area?['nombre'] ?? '');
    final newMostradorController = TextEditingController();

    final List<String> mostradoresTemp = isEditing
        ? widget.queueManager
            .getMostradoresForArea(area['id'].toString())
            .map((m) => m['nombre'].toString())
            .toList()
        : <String>[];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          void addMostradorTemp() {
            final nombre = newMostradorController.text.trim();
            if (nombre.isEmpty) return;
            if (!mostradoresTemp.any((m) => m.toLowerCase() == nombre.toLowerCase())) {
              setDialogState(() {
                mostradoresTemp.add(nombre);
                newMostradorController.clear();
              });
            }
          }

          return AlertDialog(
            title: Text(
              isEditing ? 'Editar Área y Mostradores' : 'Nueva Área y Mostradores',
            ),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: idController,
                        enabled: !isEditing,
                        decoration: const InputDecoration(
                          labelText: 'ID del Área',
                          hintText: 'Ej: ferreteria (sin espacios)',
                          prefixIcon: Icon(Icons.tag_rounded),
                        ),
                        validator: (v) {
                          if (!isEditing && (v == null || v.trim().isEmpty)) {
                            return 'Ingresa un ID válido';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      TextFormField(
                        controller: nameController,
                        decoration: const InputDecoration(
                          labelText: 'Nombre Visible',
                          hintText: 'Ej: Ferretería',
                          prefixIcon: Icon(Icons.category_rounded),
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return 'Ingresa un nombre visible';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Mostradores de esta área',
                        style: Theme.of(ctx).textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        'Si no agregas mostradores, utilizará 1 por defecto (Mostrador 1).',
                        style: Theme.of(ctx).textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: newMostradorController,
                              decoration: const InputDecoration(
                                labelText: 'Nuevo mostrador',
                                hintText: 'Ej: Mostrador 1 o Caja 2',
                                isDense: true,
                              ),
                              onFieldSubmitted: (_) => addMostradorTemp(),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          ElevatedButton.icon(
                            onPressed: addMostradorTemp,
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('Agregar'),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (mostradoresTemp.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.sm),
                          decoration: BoxDecoration(
                            color: AppColors.infoSoft,
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.info_outline_rounded,
                                  color: AppColors.info, size: 18),
                              const SizedBox(width: AppSpacing.xs),
                              Expanded(
                                child: Text(
                                  'Se creará automáticamente: Mostrador 1',
                                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                                        color: AppColors.info,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          children: mostradoresTemp.asMap().entries.map((entry) {
                            return Chip(
                              label: Text(entry.value),
                              deleteIcon: const Icon(Icons.close_rounded, size: 18),
                              onDeleted: () {
                                setDialogState(() {
                                  mostradoresTemp.removeAt(entry.key);
                                });
                              },
                            );
                          }).toList(),
                        ),
                    ],
                  ),
                ),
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
                  final id =
                      idController.text.trim().toLowerCase().replaceAll(' ', '_');
                  final nombre = nameController.text.trim();

                  if (isEditing) {
                    widget.queueManager.updateArea({
                      'id': area['id'],
                      'nombre': nombre,
                      'mostradores': mostradoresTemp,
                    });
                  } else {
                    widget.queueManager.addArea({
                      'id': id,
                      'nombre': nombre,
                      'mostradores': mostradoresTemp,
                    });
                  }
                  Navigator.pop(ctx);
                  AppSnackBar.show(
                    context,
                    message: isEditing
                        ? 'Área "$nombre" actualizada.'
                        : 'Área "$nombre" creada.',
                    type: AppFeedbackType.success,
                  );
                },
                child: Text(isEditing ? 'Guardar' : 'Crear'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _deleteArea(String areaId, String areaNombre) async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Eliminar Área',
      message:
          '¿Estás seguro de eliminar "$areaNombre" y sus mostradores asociados? Los turnos actuales se perderán.',
      confirmLabel: 'Eliminar',
      icon: Icons.delete_outline_rounded,
    );
    if (confirmed && mounted) {
      widget.queueManager.deleteArea(areaId);
      AppSnackBar.show(
        context,
        message: 'Área "$areaNombre" eliminada.',
        type: AppFeedbackType.info,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color primary = Theme.of(context).colorScheme.primary;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return ValueListenableBuilder<List<dynamic>>(
      valueListenable: widget.queueManager.areasNotifier,
      builder: (context, areas, _) {
        return ValueListenableBuilder<List<dynamic>>(
          valueListenable: widget.queueManager.mostradoresNotifier,
          builder: (context, _, _) {
            return Scaffold(
              floatingActionButton: FloatingActionButton.extended(
                onPressed: () => _showAreaDialog(),
                icon: const Icon(Icons.add_rounded, color: Colors.white),
                label: const Text(
                  'Nueva Área',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                ),
                backgroundColor: primary,
              ),
              body: areas.isEmpty
                  ? EmptyStateWidget(
                      icon: Icons.category_outlined,
                      title: 'No hay áreas creadas',
                      subtitle: 'Crea tu primera área de atención para comenzar.',
                      actionLabel: 'Crear Área',
                      onAction: () => _showAreaDialog(),
                    )
                  : Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 960),
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.md,
                            AppSpacing.md,
                            AppSpacing.md,
                            88,
                          ),
                          itemCount: areas.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.sm),
                          itemBuilder: (context, index) {
                            final area = Map<String, dynamic>.from(areas[index]);
                            final areaId = area['id']?.toString() ?? '';
                            final areaNombre = area['nombre']?.toString() ?? areaId;
                            final mostradores =
                                widget.queueManager.getMostradoresForArea(areaId);

                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(AppSpacing.md),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: primary.withValues(alpha: 0.1),
                                        borderRadius:
                                            BorderRadius.circular(AppRadius.md),
                                      ),
                                      child: Icon(
                                        Icons.category_rounded,
                                        color: primary,
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.md),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            areaNombre,
                                            style: textTheme.titleMedium,
                                          ),
                                          const SizedBox(height: AppSpacing.xxs),
                                          Text(
                                            'ID: $areaId  •  Turno actual: ${area['currentTicket'] ?? 0}',
                                            style: textTheme.bodySmall,
                                          ),
                                          const SizedBox(height: AppSpacing.xs),
                                          Wrap(
                                            spacing: AppSpacing.xs,
                                            runSpacing: AppSpacing.xs,
                                            children: mostradores
                                                .map((m) => StatusBadge(
                                                      label: m['nombre']
                                                              ?.toString() ??
                                                          '',
                                                      color: primary,
                                                      icon: Icons
                                                          .point_of_sale_rounded,
                                                    ))
                                                .toList(),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          icon: Icon(
                                            Icons.edit_rounded,
                                            color: primary,
                                          ),
                                          tooltip: 'Editar área y mostradores',
                                          onPressed: () => _showAreaDialog(area),
                                        ),
                                        if (areas.length > 1)
                                          IconButton(
                                            icon: Icon(
                                              Icons.delete_outline_rounded,
                                              color: AppColors.error,
                                            ),
                                            tooltip: 'Eliminar área',
                                            onPressed: () =>
                                                _deleteArea(areaId, areaNombre),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
            );
          },
        );
      },
    );
  }
}
