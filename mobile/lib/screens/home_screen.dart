import 'package:flutter/material.dart';

import '../api_client.dart';
import '../forms.dart';
import '../models.dart';
import '../pet_style.dart';
import '../utils.dart';
import 'cat_detail_screen.dart';
import 'cat_form_screen.dart';
import '../widgets/weekly_consumption_bars.dart';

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
                  onQuickWetFood: () async {
                    try {
                      final dishes = await widget.api.listWetFoodDishes();
                      if (!context.mounted) return;
                      var availableDishes = dishes;
                      if (availableDishes.isEmpty) {
                        await showWetFoodDishManager(context, widget.api);
                        availableDishes = await widget.api.listWetFoodDishes();
                        if (!context.mounted) return;
                        if (availableDishes.isEmpty) {
                          if (mounted) _reload();
                          return;
                        }
                      }
                      final saved = await showWetFoodEntrySheet(
                        context,
                        widget.api,
                        cat,
                        availableDishes,
                      );
                      if (saved) _reload();
                    } catch (error) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'No se pudo abrir comida húmeda: $error',
                            ),
                          ),
                        );
                      }
                    }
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

class _HomeCatData {
  final CatSummary summary;
  final List<CatWeight> weights;

  _HomeCatData({required this.summary, required this.weights});
}

Future<_HomeCatData> _loadHomeCatData(ApiClient api, int catId) async {
  final results = await Future.wait([
    api.catSummary(catId, days: 42),
    api.listCatWeights(catId),
  ]);
  return _HomeCatData(
    summary: results[0] as CatSummary,
    weights: results[1] as List<CatWeight>,
  );
}

class CatCard extends StatefulWidget {
  final Cat cat;
  final ApiClient api;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onQuickMeasure;
  final VoidCallback onQuickWetFood;

  const CatCard({
    super.key,
    required this.cat,
    required this.api,
    required this.onTap,
    required this.onEdit,
    required this.onQuickMeasure,
    required this.onQuickWetFood,
  });

  @override
  State<CatCard> createState() => _CatCardState();
}

class _CatCardState extends State<CatCard> {
  String _dateKey(DateTime value) {
    final local = value.toLocal();
    return '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
  }

  String _yesterdayConsumption(CatSummary summary) {
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    final key = _dateKey(yesterday);
    for (final day in summary.daily) {
      if (day.date != key) continue;
      if (day.consumedG >= 0 && day.measurements > 0) {
        return formatGrams(day.totalConsumedG);
      }
      if (day.wetConsumedG > 0) {
        return 'H ${formatGrams(day.wetConsumedG)}';
      }
    }
    return 'Sin datos';
  }

  String _weightLabel(CatWeight? weight) {
    if (weight == null) return 'Peso: sin registro';
    return 'Peso: ${(weight.weightG / 1000).toStringAsFixed(1)} kg';
  }

  @override
  Widget build(BuildContext context) {
    final cat = widget.cat;
    final dataFuture = _loadHomeCatData(widget.api, cat.id);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onTap,
        child: Stack(
          children: [
            const Positioned(
              right: 10,
              top: 8,
              child: ScratchMarks(color: Color(0x12C74F45)),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [PetColors.mint, Color(0xFF7CC7AD)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                        child: const Icon(
                          Icons.pets,
                          color: Colors.white,
                          size: 34,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FutureBuilder<_HomeCatData>(
                          future: dataFuture,
                          builder: (context, snapshot) {
                            final data = snapshot.data;
                            final latestWeight =
                                data == null || data.weights.isEmpty
                                ? null
                                : data.weights.first;
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 4,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        cat.name,
                                        style: Theme.of(context)
                                            .textTheme
                                            .headlineSmall,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(_weightLabel(latestWeight)),
                                      if (latestWeight != null)
                                        Text(
                                          formatDate(latestWeight.measuredAt),
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        'Ayer comió',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelMedium,
                                      ),
                                      Text(
                                        data == null
                                            ? '...'
                                            : _yesterdayConsumption(
                                                data.summary,
                                              ),
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      IconButton(
                        onPressed: widget.onEdit,
                        icon: const Icon(Icons.edit_outlined),
                        tooltip: 'Editar',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FutureBuilder<_HomeCatData>(
                    future: dataFuture,
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const SizedBox(
                          height: 138,
                          child: Center(
                            child: LinearProgressIndicator(minHeight: 2),
                          ),
                        );
                      }
                      return WeeklyConsumptionBars(
                        daily: snapshot.data!.summary.daily,
                      );
                    },
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFC9E4DC),
                            foregroundColor: PetColors.cocoa,
                          ),
                          onPressed: widget.onQuickMeasure,
                          icon: const Icon(Icons.scale_outlined),
                          label: const Text('Ingreso peso'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: widget.onTap,
                          icon: const Icon(Icons.insights_outlined),
                          label: const Text('Ver detalles'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: widget.onQuickWetFood,
                      icon: const Icon(Icons.dinner_dining_outlined),
                      label: const Text('Registrar comida húmeda'),
                    ),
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
