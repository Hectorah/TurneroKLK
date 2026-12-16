import 'package:flutter/material.dart';
import '../../../core/services/queue_manager.dart';
import '../../../theme/app_colors.dart';

/// Gestión de Áreas y sus Mostradores asociados.
/// Cada área puede tener 1 mostrador por defecto o múltiples mostradores (ej. 3 o 4).
class AreasFormWidget extends StatefulWidget {
  final QueueManager queueManager;

  const AreasFormWidget({super.key, required this.queueManager});

  @override
  State<AreasFormWidget> createState() => _AreasFormWidgetState();
}

class _AreasFormWidgetState extends State<AreasFormWidget> {
  void _showAreaDialog([Map<String, dynamic>? area]) {
    final isEditing = area != null;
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
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
            ),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: idController,
                      enabled: !isEditing,
                      style: const TextStyle(fontSize: 16),
                      decoration: const InputDecoration(
                        labelText: 'ID (sin espacios, ej: ferreteria)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: nameController,
                      style: const TextStyle(fontSize: 16),
                      decoration: const InputDecoration(
                        labelText: 'Nombre visible (ej: Ferretería)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Mostradores de esta área',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Si no agregas mostradores, utilizará 1 por defecto (Mostrador 1).',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: newMostradorController,
                            style: const TextStyle(fontSize: 15),
                            decoration: const InputDecoration(
                              hintText: 'Ej: Mostrador 1 o Caja 2',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            onSubmitted: (_) => addMostradorTemp(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 13),
                          ),
                          onPressed: addMostradorTemp,
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Agregar'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (mostradoresTemp.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Se creará automáticamente: Mostrador 1',
                          style: TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                          ),
                        ),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: mostradoresTemp.asMap().entries.map((entry) {
                          return Chip(
                            label: Text(
                              entry.value,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            deleteIcon: const Icon(Icons.close, size: 18),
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
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar', style: TextStyle(fontSize: 15)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  final id = idController.text.trim().toLowerCase().replaceAll(' ', '_');
                  final nombre = nameController.text.trim();
                  if (id.isEmpty || nombre.isEmpty) return;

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
                },
                child: Text(
                  isEditing ? 'Guardar' : 'Crear',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _deleteArea(String areaId) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar Área'),
        content: const Text(
          '¿Estás seguro de eliminar esta área y sus mostradores asociados?',
          style: TextStyle(fontSize: 15),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () {
              widget.queueManager.deleteArea(areaId);
              Navigator.pop(ctx);
            },
            child: const Text('Eliminar', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<dynamic>>(
      valueListenable: widget.queueManager.areasNotifier,
      builder: (context, areas, _) {
        return ValueListenableBuilder<List<dynamic>>(
          valueListenable: widget.queueManager.mostradoresNotifier,
          builder: (context, _, _) {
            return Scaffold(
              floatingActionButton: FloatingActionButton.extended(
                onPressed: () => _showAreaDialog(),
                icon: const Icon(Icons.add, color: Colors.white),
                label: const Text(
                  'Nueva Área',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              body: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: areas.length,
                itemBuilder: (context, index) {
                  final area = Map<String, dynamic>.from(areas[index]);
                  final areaId = area['id']?.toString() ?? '';
                  final mostradores =
                      widget.queueManager.getMostradoresForArea(areaId);
                  final mostradoresText =
                      mostradores.map((m) => m['nombre'].toString()).join(' • ');

                  return Card(
                    elevation: 1,
                    color: Colors.white,
                    margin: const EdgeInsets.only(bottom: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: AppColors.primary.withValues(alpha: 0.14),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor:
                                AppColors.primary.withValues(alpha: 0.12),
                            child: Icon(Icons.category_rounded,
                                color: AppColors.primary, size: 24),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  area['nombre']?.toString() ?? '',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 18,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'ID: $areaId  •  Turno actual: ${area['currentTicket'] ?? 0}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    color: Color(0xFF475569),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Mostradores (${mostradores.length}): $mostradoresText',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: Icon(Icons.edit_rounded,
                                    color: AppColors.primary, size: 24),
                                tooltip: 'Editar área y mostradores',
                                onPressed: () => _showAreaDialog(area),
                              ),
                              if (areas.length > 1)
                                IconButton(
                                  icon: const Icon(Icons.delete_rounded,
                                      color: Colors.red, size: 24),
                                  tooltip: 'Eliminar área',
                                  onPressed: () => _deleteArea(areaId),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }
}
