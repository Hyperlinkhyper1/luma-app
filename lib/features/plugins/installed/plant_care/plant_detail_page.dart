import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import 'data/plant_care_database.dart';
import 'data/plant_care_models.dart';
import 'data/plant_care_repository.dart';
import 'plant_care_labels.dart';
import 'plant_care_scanner.dart';
import 'plant_species_browser.dart';

class PlantDetailPage extends StatefulWidget {
  const PlantDetailPage({
    super.key,
    required this.repository,
    required this.plantId,
  });

  final PlantCareRepository repository;
  final int plantId;

  @override
  State<PlantDetailPage> createState() => _PlantDetailPageState();
}

class _PlantDetailPageState extends State<PlantDetailPage> {
  late final _plants = widget.repository.watchPlants();
  late final _events = widget.repository.watchEvents(widget.plantId);
  bool _saving = false;

  void _browse() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PlantSpeciesBrowser(repository: widget.repository),
      ),
    );
  }

  Future<void> _log({
    PlantEventType type = PlantEventType.note,
    PlantSoilFeedback? soil,
    DateTime? date,
    String? note,
  }) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.repository.logEvent(
        plantId: widget.plantId,
        type: type,
        date: date,
        note: note,
        soilFeedback: soil,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _quickLog(PlantEventType type, [PlantSoilFeedback? soil]) async {
    try {
      await _log(type: type, soil: soil);
    } catch (_) {
      if (mounted) showPlantMessage(context, L.of(context).plantCareSaveFailed);
    }
  }

  Future<void> _editEvent(PlantOverview plant) => showDialog<void>(
    context: context,
    builder: (_) => _LogCareDialog(
      startDate: plant.plant.acquiredOn,
      today: widget.repository.today,
      save: (type, soil, date, note) =>
          _log(type: type, soil: soil, date: date, note: note),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return StreamBuilder<List<PlantOverview>>(
      stream: _plants,
      builder: (context, snapshot) {
        final plant = snapshot.data
            ?.where((item) => item.plant.id == widget.plantId)
            .firstOrNull;
        return Scaffold(
          appBar: AppBar(
            title: Text(plant?.plant.nickname ?? t.pluginNamePlantCare),
          ),
          body: switch (plant) {
            final item? => _detail(context, item),
            _ when snapshot.hasError || snapshot.hasData => LumaEmptyState(
              icon: Icons.error_outline_rounded,
              title: t.plantCareLoadFailed,
            ),
            _ => const Center(child: CircularProgressIndicator()),
          },
        );
      },
    );
  }

  Widget _detail(BuildContext context, PlantOverview plant) {
    final t = L.of(context);
    final schedule = widget.repository.scheduleFor(plant);
    final photo = plant.plant.photoPath;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (photo != null) ...[
              _PlantPhoto(key: ValueKey(photo), path: photo),
              const SizedBox(height: 12),
            ],
            LumaCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.plantCareSchedule,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(plantDueLabel(context, plant, schedule.dueOn)),
                  _scheduleBreakdown(context, plant, schedule),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      LumaPrimaryButton(
                        label: t.plantCareWater,
                        icon: Icons.water_drop_outlined,
                        onTap: _saving
                            ? null
                            : () => _quickLog(PlantEventType.water),
                      ),
                      OutlinedButton(
                        onPressed: _saving
                            ? null
                            : () => _quickLog(
                                PlantEventType.note,
                                PlantSoilFeedback.moist,
                              ),
                        child: Text(t.plantCareSoilMoist),
                      ),
                      OutlinedButton(
                        onPressed: _saving
                            ? null
                            : () => _quickLog(
                                PlantEventType.note,
                                PlantSoilFeedback.dry,
                              ),
                        child: Text(t.plantCareSoilDry),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            LumaCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    plant.species.nameFor(t.localeName),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  PlantSpeciesInfo(species: plant.species),
                  const SizedBox(height: 8),
                  Text(
                    t.plantCareAcquiredOn(
                      plantDate(context, plant.plant.acquiredOn),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _browse,
                    icon: const Icon(Icons.menu_book_rounded),
                    label: Text(t.plantCareBrowseSpecies),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            LumaCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        t.plantCareTimeline,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      OutlinedButton.icon(
                        onPressed: _saving ? null : () => _editEvent(plant),
                        icon: const Icon(Icons.add_rounded),
                        label: Text(t.plantCareLogEvent),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  StreamBuilder<List<PlantCareEvent>>(
                    stream: _events,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) return Text(t.plantCareLoadFailed);
                      final events = snapshot.data;
                      if (events == null) {
                        return const LinearProgressIndicator();
                      }
                      if (events.isEmpty) return Text(t.plantCareNoEvents);
                      return Column(
                        children: [
                          for (final event in events) _eventRow(context, event),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _scheduleBreakdown(
    BuildContext context,
    PlantOverview plant,
    PlantSchedule schedule,
  ) {
    final t = L.of(context);
    final ground = plant.plant.location == PlantLocation.inGround;
    final season = schedule.season == PlantSeason.summer
        ? t.plantCareSummer
        : t.plantCareWinter;
    final factor = NumberFormat('0.##', t.localeName);
    final adjustment = NumberFormat(
      '+0;-0',
      t.localeName,
    ).format(schedule.adjustment);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t.plantCareScheduleSummary(
            schedule.intervalDays,
            season,
            plantLocationLabel(t, plant.plant.location),
            ground ? t.plantCareNoPot : plantPotLabel(t, plant.plant.potSize),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          ground
              ? t.plantCareGroundCalculation(
                  schedule.baseDays,
                  factor.format(schedule.locationFactor),
                  adjustment,
                )
              : t.plantCareScheduleCalculation(
                  schedule.baseDays,
                  factor.format(schedule.locationFactor),
                  factor.format(schedule.potSizeFactor),
                  adjustment,
                ),
        ),
        if (!plant.species.reviewed) Text(t.plantCareEstimate),
      ],
    );
  }

  Widget _eventRow(BuildContext context, PlantCareEvent event) {
    final t = L.of(context);
    final soil = event.soilFeedback;
    final note = event.note;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        event.type == PlantEventType.note && soil != null
            ? t.plantCareSoilCheck
            : plantEventLabel(t, event.type),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(plantDate(context, event.date)),
          if (soil != null) Text(plantSoilLabel(t, soil)),
          if (note != null && note.isNotEmpty) Text(note),
        ],
      ),
    );
  }
}

class _PlantPhoto extends StatefulWidget {
  const _PlantPhoto({super.key, required this.path});

  final String path;

  @override
  State<_PlantPhoto> createState() => _PlantPhotoState();
}

class _PlantPhotoState extends State<_PlantPhoto> {
  late final _image = PlantCareScanner.readPhotoThumbnail(widget.path);

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    future: _image,
    builder: (context, snapshot) {
      final bytes = snapshot.data;
      if (bytes == null) return const SizedBox.shrink();
      return LumaCard(
        child: Image.memory(
          bytes,
          height: 190,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      );
    },
  );
}

class _LogCareDialog extends StatefulWidget {
  const _LogCareDialog({
    required this.startDate,
    required this.today,
    required this.save,
  });

  final DateTime startDate;
  final DateTime today;
  final Future<void> Function(
    PlantEventType,
    PlantSoilFeedback?,
    DateTime,
    String,
  )
  save;

  @override
  State<_LogCareDialog> createState() => _LogCareDialogState();
}

class _LogCareDialogState extends State<_LogCareDialog> {
  final _note = TextEditingController();
  PlantEventType _type = PlantEventType.water;
  PlantSoilFeedback? _soil;
  late DateTime _date = widget.today;
  bool _saving = false;
  bool _failed = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: widget.startDate,
      lastDate: widget.today,
    );
    if (mounted && date != null) setState(() => _date = date);
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await widget.save(_type, _soil, _date, _note.text);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return AlertDialog(
      title: Text(t.plantCareLogEvent),
      scrollable: true,
      content: SizedBox(
        width: 380,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<PlantEventType>(
              initialValue: _type,
              isExpanded: true,
              decoration: InputDecoration(labelText: t.plantCareEventType),
              items: [
                for (final type in PlantEventType.values)
                  DropdownMenuItem(
                    value: type,
                    child: Text(plantEventLabel(t, type)),
                  ),
              ],
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _type = value!),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<PlantSoilFeedback?>(
              initialValue: _soil,
              isExpanded: true,
              decoration: InputDecoration(labelText: t.plantCareSoil),
              items: [
                for (final soil in [null, ...PlantSoilFeedback.values])
                  DropdownMenuItem(
                    value: soil,
                    child: Text(plantSoilLabel(t, soil)),
                  ),
              ],
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _soil = value),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _saving ? null : _pickDate,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(plantDate(context, _date)),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _note,
              enabled: !_saving,
              maxLines: 3,
              decoration: InputDecoration(labelText: t.plantCareNote),
            ),
            if (_failed) Text(t.plantCareSaveFailed),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(t.commonCancel),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(t.commonSave),
        ),
      ],
    );
  }
}
