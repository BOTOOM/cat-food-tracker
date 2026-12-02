import 'package:flutter/material.dart';

import '../api_client.dart';
import '../forms.dart';
import '../models.dart';
import '../pet_style.dart';
import '../utils.dart';
import 'cat_detail_screen.dart';
import 'cat_form_screen.dart';

class HomeScreen extends StatefulWidget {
  final ApiClient api;
  final VoidCallback onOpenSettings;

  const HomeScreen({
    super.key,
    required this.api,
    required this.onOpenSettings,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<Cat>> _catsFuture;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _catsFuture = widget.api.listCats();
    });
  }

  Future<void> _openCatForm([Cat? cat]) async {
    final saved = await Navigator.of(context).push<Cat>(
      MaterialPageRoute(
        builder: (_) => CatFormScreen(api: widget.api, cat: cat),
      ),
    );
    if (saved != null) _reload();
  }

  Future<void> _openDetail(Cat cat) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CatDetailScreen(api: widget.api, cat: cat),
      ),
    );
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Control de comida'),
        actions: [
          IconButton(
            tooltip: 'Configuración',
            onPressed: widget.onOpenSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openCatForm(),
        icon: const Icon(Icons.pets),
        label: const Text('Agregar gato'),
      ),
      body: RefreshIndicator(
        onRefresh: () async => _reload(),
        child: FutureBuilder<List<Cat>>(
          future: _catsFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  const Icon(Icons.cloud_off_outlined, size: 56),
                  const SizedBox(height: 16),
                  Text(
                    'No se pudo conectar al backend',
                    style: Theme.of(context).textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(snapshot.error.toString(), textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: widget.onOpenSettings,
                    icon: const Icon(Icons.settings_outlined),
                    label: const Text('Revisar configuración'),
                  ),
                  TextButton(
                    onPressed: _reload,
                    child: const Text('Reintentar'),
                  ),
                ],
              );
            }
            final cats = snapshot.data ?? [];
            if (cats.isEmpty) {
              return ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  const SizedBox(height: 80),
                  const Icon(Icons.pets, size: 72),
                  const SizedBox(height: 16),
                  Text(
                    'Registra a tus gatos',
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Agrega a Jack y Rosie con el peso de sus platos vacíos para empezar a calcular comida real.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () => _openCatForm(),
                    icon: const Icon(Icons.add),
                    label: const Text('Agregar primer gato'),
                  ),
                ],
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              itemCount: cats.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: 14),
              itemBuilder: (context, index) {
                if (index == 0) return const HomeHero();
                final cat = cats[index - 1];
                return CatCard(
                  cat: cat,
                  api: widget.api,
                  onTap: () => _openDetail(cat),
                  onEdit: () => _openCatForm(cat),
                  onQuickMeasure: () async {
                    final saved = await showBowlMeasurementSheet(
                      context,
                      widget.api,
                      cat,
                    );
                    if (saved) _reload();
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class HomeHero extends StatelessWidget {
  const HomeHero({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 148,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        gradient: const LinearGradient(
          colors: [PetColors.coral, Color(0xFFF09A67), PetColors.honey],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2A9C4F3E),
            blurRadius: 20,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          const Positioned(
            right: -6,
            bottom: -12,
            child: PawPrintCluster(size: 126),
          ),
          const Positioned(
            right: 88,
            top: 8,
            child: ScratchMarks(color: Color(0x35FFFFFF)),
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Huellitas bien alimentadas',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Pepas contadas, pancitas felices.',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(color: Colors.white.withValues(alpha: .9)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class CatCard extends StatelessWidget {
  final Cat cat;
  final ApiClient api;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onQuickMeasure;

  const CatCard({
    super.key,
    required this.cat,
    required this.api,
    required this.onTap,
    required this.onEdit,
    required this.onQuickMeasure,
  });

  @override
  Widget build(BuildContext context) {
    final subtitleParts = [
      sexLabel(cat.sex),
      if (cat.color.isNotEmpty) cat.color,
      if (cat.breed.isNotEmpty) cat.breed,
    ];
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            const Positioned(
              right: 10,
              top: 8,
              child: ScratchMarks(color: Color(0x12C74F45)),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [PetColors.mint, Color(0xFF7CC7AD)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            cat.name.isEmpty
                                ? '?'
                                : cat.name.substring(0, 1).toUpperCase(),
                            style: const TextStyle(
                              fontSize: 25,
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              cat.name,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            Text(subtitleParts.join(' · ')),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: onEdit,
                        icon: const Icon(Icons.edit_outlined),
                        tooltip: 'Editar',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FutureBuilder<CatSummary>(
                    future: api.catSummary(cat.id),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const LinearProgressIndicator(minHeight: 2);
                      }
                      final summary = snapshot.data!;
                      final latest = summary.latestMeasurement;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          MetricChip(
                            label: 'Plato vacío',
                            value: formatGrams(cat.bowlWeightG),
                            icon: Icons.scale_outlined,
                          ),
                          MetricChip(
                            label: 'Comida actual',
                            value: latest == null
                                ? 'Sin pesaje'
                                : formatGrams(latest.foodWeightG),
                            icon: Icons.restaurant_outlined,
                          ),
                          MetricChip(
                            label: 'Porciones/día',
                            value: summary.scheduledPortionsPerDay.toString(),
                            icon: Icons.schedule_outlined,
                          ),
                          MetricChip(
                            label: 'Promedio comido',
                            value: averageConsumptionLabel(summary),
                            icon: Icons.insights_outlined,
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: onQuickMeasure,
                          icon: const Icon(Icons.scale_outlined),
                          label: const Text('Pesar plato'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: onTap,
                          icon: const Icon(Icons.insights_outlined),
                          label: const Text('Ver detalle'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MetricChip extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const MetricChip({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.labelSmall),
              Text(value, style: Theme.of(context).textTheme.labelLarge),
            ],
          ),
        ],
      ),
    );
  }
}
