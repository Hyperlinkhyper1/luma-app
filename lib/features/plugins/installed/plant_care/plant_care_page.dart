import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import 'add_plant_page.dart';
import 'data/plant_care_models.dart';
import 'data/plant_care_repository.dart';
import 'plant_care_labels.dart';
import 'plant_care_scope.dart';
import 'plant_detail_page.dart';

class PlantCarePage extends StatelessWidget {
  const PlantCarePage({super.key});

  @override
  Widget build(BuildContext context) =>
      _PlantDashboard(repository: PlantCareScope.of(context));
}

class _PlantDashboard extends StatefulWidget {
  const _PlantDashboard({required this.repository});

  final PlantCareRepository repository;

  @override
  State<_PlantDashboard> createState() => _PlantDashboardState();
}

class _PlantDashboardState extends State<_PlantDashboard>
    with WidgetsBindingObserver {
  late Stream<List<PlantOverview>> _plants = widget.repository.watchPlants();
  final _watering = <int>{};
  Timer? _midnight;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _watchDate();
  }

  @override
  void didUpdateWidget(_PlantDashboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.repository != oldWidget.repository) {
      _plants = widget.repository.watchPlants();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() {});
      _watchDate();
    }
  }

  void _watchDate() {
    _midnight?.cancel();
    final now = DateTime.now();
    final midnight = DateTime(now.year, now.month, now.day + 1);
    _midnight = Timer(midnight.difference(now), () {
      setState(() {});
      _watchDate();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnight?.cancel();
    super.dispose();
  }

  Future<void> _water(int id) async {
    if (!_watering.add(id)) return;
    setState(() {});
    try {
      await widget.repository.logEvent(plantId: id, type: PlantEventType.water);
    } catch (_) {
      if (mounted) showPlantMessage(context, L.of(context).plantCareSaveFailed);
    } finally {
      _watering.remove(id);
      if (mounted) setState(() {});
    }
  }

  void _addPlant() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AddPlantPage(repository: widget.repository),
      ),
    );
  }

  void _openPlant(int id) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            PlantDetailPage(repository: widget.repository, plantId: id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return StreamBuilder<List<PlantOverview>>(
      stream: _plants,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return LumaEmptyState(
            icon: Icons.error_outline_rounded,
            title: t.plantCareLoadFailed,
          );
        }
        final plants = snapshot.data;
        if (plants == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final today = widget.repository.today;
        final schedules = [
          for (final plant in plants)
            (
              plant: plant,
              schedule: widget.repository.scheduleFor(plant, today: today),
            ),
        ];
        final overdue =
            schedules
                .where((entry) => entry.schedule.dueOn.isBefore(today))
                .toList()
              ..sort((a, b) => a.schedule.dueOn.compareTo(b.schedule.dueOn));
        final due = schedules.where((entry) => entry.schedule.dueOn == today);
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      runSpacing: 12,
                      children: [
                        Text(
                          t.pluginNamePlantCare,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        LumaPrimaryButton(
                          label: t.plantCareAddPlant,
                          icon: Icons.add_rounded,
                          onTap: _addPlant,
                        ),
                      ],
                    ),
                    if (plants.isEmpty)
                      LumaEmptyState(
                        icon: Icons.yard_rounded,
                        title: t.plantCareEmpty,
                      )
                    else ...[
                      const SizedBox(height: 16),
                      if (overdue.isEmpty && due.isEmpty)
                        LumaCard(child: Text(t.plantCareAllCaughtUp)),
                      if (overdue.isNotEmpty)
                        _dueGroup(t.plantCareOverdue, overdue),
                      if (due.isNotEmpty) _dueGroup(t.plantCareDueToday, due),
                      const SizedBox(height: 16),
                      Text(
                        t.plantCarePlants,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (plants.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 295,
                    mainAxisExtent:
                        66 + MediaQuery.textScalerOf(context).scale(112),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                  ),
                  itemCount: schedules.length,
                  itemBuilder: (context, index) {
                    final (:plant, :schedule) = schedules[index];
                    return LumaCard(
                      padding: EdgeInsets.zero,
                      child: InkWell(
                        onTap: () => _openPlant(plant.plant.id),
                        borderRadius: BorderRadius.circular(14),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.yard_rounded),
                              const SizedBox(height: 8),
                              Text(
                                plant.plant.nickname,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                plant.species.nameFor(t.localeName),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const Spacer(),
                              Text(
                                plantDueLabel(context, plant, schedule.dueOn),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _dueGroup(
    String title,
    Iterable<({PlantOverview plant, PlantSchedule schedule})> entries,
  ) {
    final t = L.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: LumaCard(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              for (final (:plant, :schedule) in entries)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => _openPlant(plant.plant.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: LumaResponsiveRow(
                      breakpoint: 360,
                      primary: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            plant.plant.nickname,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            plantDueLabel(context, plant, schedule.dueOn),
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  color: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.color,
                                ),
                          ),
                        ],
                      ),
                      trailing: LumaPrimaryButton(
                        label: t.plantCareWater,
                        icon: Icons.water_drop_outlined,
                        onTap: _watering.contains(plant.plant.id)
                            ? null
                            : () => _water(plant.plant.id),
                      ),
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
