import 'package:flutter/material.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import 'data/plant_care_models.dart';
import 'data/plant_care_repository.dart';
import 'plant_care_labels.dart';

class PlantSpeciesBrowser extends StatefulWidget {
  const PlantSpeciesBrowser({
    super.key,
    required this.repository,
    this.selecting = false,
  });

  final PlantCareRepository repository;
  final bool selecting;

  @override
  State<PlantSpeciesBrowser> createState() => _PlantSpeciesBrowserState();
}

class _PlantSpeciesBrowserState extends State<PlantSpeciesBrowser> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.selecting
              ? t.plantCareChooseSpecies
              : t.plantCareBrowseSpecies,
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              onChanged: (query) => setState(() => _query = query),
              decoration: InputDecoration(
                labelText: t.plantCareSearchSpecies,
                prefixIcon: const Icon(Icons.search_rounded),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<PlantCatalog>(
              future: widget.repository.catalog,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return LumaEmptyState(
                    icon: Icons.error_outline_rounded,
                    title: t.plantCareLoadFailed,
                  );
                }
                final catalog = snapshot.data;
                if (catalog == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                final species = catalog.search(_query).toList();
                if (_query.trim().isEmpty) {
                  species.sort(
                    (a, b) => a
                        .nameFor(t.localeName)
                        .toLowerCase()
                        .compareTo(b.nameFor(t.localeName).toLowerCase()),
                  );
                }
                if (species.isEmpty) {
                  return LumaEmptyState(
                    icon: Icons.search_off_rounded,
                    title: t.plantCareNoSpecies,
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 16),
                  itemCount: species.length,
                  itemBuilder: (context, index) {
                    final item = species[index];
                    return ListTile(
                      leading: const Icon(Icons.yard_rounded),
                      title: Text(item.nameFor(t.localeName)),
                      subtitle: Text(item.latinName),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _openSpecies(context, item),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openSpecies(BuildContext context, PlantSpecies species) async {
    final t = L.of(context);
    if (widget.selecting) {
      Navigator.pop(context, species);
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(species.nameFor(t.localeName)),
        scrollable: true,
        content: PlantSpeciesInfo(species: species),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t.commonDone),
          ),
        ],
      ),
    );
  }
}

class PlantSpeciesInfo extends StatelessWidget {
  const PlantSpeciesInfo({super.key, required this.species});

  final PlantSpecies species;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          species.latinName,
          style: const TextStyle(fontStyle: FontStyle.italic),
        ),
        const SizedBox(height: 8),
        _field(t.plantCareCategory, plantCategoryLabel(t, species.category)),
        _field(t.plantCareLight, plantLightLabel(t, species.light)),
        if (!species.reviewed) ...[
          const SizedBox(height: 8),
          Text(t.plantCareEstimate),
        ],
        _field(
          t.plantCareSummer,
          t.plantCareRange(species.summer.min, species.summer.max),
        ),
        _field(
          t.plantCareWinter,
          t.plantCareRange(species.winter.min, species.winter.max),
        ),
        const SizedBox(height: 8),
        Text(plantWateringHint(t, species.wateringHint)),
      ],
    );
  }

  Widget _field(String label, String value) => Wrap(
    spacing: 8,
    children: [
      Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      Text(value),
    ],
  );
}
