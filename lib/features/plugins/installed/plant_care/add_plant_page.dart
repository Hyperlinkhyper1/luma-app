import 'package:flutter/material.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import '../card_wallet/card_wallet_scanner.dart';
import 'data/plant_care_models.dart';
import 'data/plant_care_repository.dart';
import 'plant_care_labels.dart';
import 'plant_care_scanner.dart';
import 'plant_species_browser.dart';

class AddPlantPage extends StatefulWidget {
  const AddPlantPage({super.key, required this.repository});

  final PlantCareRepository repository;

  @override
  State<AddPlantPage> createState() => _AddPlantPageState();
}

class _AddPlantPageState extends State<AddPlantPage> {
  final _barcode = TextEditingController();
  final _nickname = TextEditingController();
  late DateTime _acquiredOn = widget.repository.today;
  PlantLocation _location = PlantLocation.indoor;
  PlantPotSize _pot = PlantPotSize.medium;
  PlantSpecies? _species;
  BarcodeScanResult? _scan;
  String? _photoPath;
  bool _busy = false;

  BarcodeScanResult? get _currentBarcode {
    final value = _barcode.text.trim();
    if (value.isEmpty) return null;
    return _scan ?? BarcodeScanResult(value: value);
  }

  @override
  void dispose() {
    _barcode.dispose();
    _nickname.dispose();
    super.dispose();
  }

  void _applyBarcode(BarcodeScanResult scan) {
    _barcode.text = scan.value;
    setState(() {
      _scan = scan;
      _species = null;
    });
  }

  Future<void> _withBusy(
    Future<void> Function() action, {
    required String errorText,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) showPlantMessage(context, errorText);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _identify({String? labelText}) async {
    final result = await widget.repository.identify(
      barcode: _currentBarcode,
      labelText: labelText,
    );
    if (result == null || !mounted) return false;
    setState(() => _species = result.species);
    return true;
  }

  Future<void> _chooseSpecies({bool lookUpFirst = false}) async {
    if (lookUpFirst && _species == null && _currentBarcode != null) {
      if (await _identify() || !mounted) return;
    }
    final species = await Navigator.of(context).push<PlantSpecies>(
      MaterialPageRoute(
        builder: (_) =>
            PlantSpeciesBrowser(repository: widget.repository, selecting: true),
      ),
    );
    if (mounted && species != null) setState(() => _species = species);
  }

  Future<void> _findBarcode() => _withBusy(() async {
    FocusScope.of(context).unfocus();
    if (!await _identify() && mounted) await _chooseSpecies();
  }, errorText: L.of(context).plantCareLoadFailed);

  Future<void> _scanCamera() => _withBusy(() async {
    final t = L.of(context);
    final scan = await PlantCareScanner.scanCamera(
      context,
      title: t.plantCareScanCamera,
      errorText: t.plantCareCameraFailed,
    );
    if (scan == null || !mounted) return;
    _applyBarcode(scan);
    if (!await _identify() && mounted) {
      showPlantMessage(context, t.plantCareFindManually);
    }
  }, errorText: L.of(context).plantCareCameraFailed);

  Future<void> _readLabel({required bool capture}) => _withBusy(() async {
    final path = capture
        ? await PlantCareScanner.captureLabelImage()
        : await PlantCareScanner.pickLabelImage();
    if (path == null) return;
    try {
      if (!mounted) return;
      setState(() => _species = null);
      if (PlantCareScanner.barcodeImageSupported) {
        // A bad barcode decode still leaves the printed name available to OCR.
        BarcodeScanResult? scan;
        try {
          scan = await PlantCareScanner.scanImageBarcode(path);
        } catch (_) {}
        if (!mounted) return;
        if (scan != null) _applyBarcode(scan);
      }
      if (await _identify() || !mounted) return;
      if (PlantCareScanner.textImageSupported && mounted) {
        final language = Localizations.localeOf(context).languageCode;
        final label = await PlantCareScanner.readLabelText(
          path,
          languageCode: language,
        );
        if (await _identify(labelText: label) || !mounted) return;
        if (label != null && label.trim().isNotEmpty) {
          showPlantMessage(context, L.of(context).plantCareFindManually);
          return;
        }
      }
      if (mounted) {
        showPlantMessage(context, L.of(context).plantCareLabelReadFailed);
      }
    } finally {
      if (capture) await PlantCareScanner.discardCapturedLabelImage(path);
    }
  }, errorText: L.of(context).plantCareLabelReadFailed);

  Future<void> _selectPhoto() => _withBusy(() async {
    final path = await PlantCareScanner.pickLabelImage(persistAccess: true);
    if (mounted && path != null) setState(() => _photoPath = path);
  }, errorText: L.of(context).plantCarePhotoFailed);

  Future<void> _selectDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _acquiredOn,
      firstDate: DateTime(1900),
      lastDate: widget.repository.today,
    );
    if (mounted && date != null) setState(() => _acquiredOn = date);
  }

  Future<void> _save(PlantSpecies species) => _withBusy(() async {
    final t = L.of(context);
    final nickname = _nickname.text.trim();
    await widget.repository.addPlant(
      nickname: nickname.isEmpty ? species.nameFor(t.localeName) : nickname,
      speciesId: species.id,
      location: _location,
      potSize: _pot,
      acquiredOn: _acquiredOn,
      barcode: _currentBarcode,
      photoPath: _photoPath,
    );
    if (mounted) Navigator.pop(context);
  }, errorText: L.of(context).plantCareSaveFailed);

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final species = _species;
    return Scaffold(
      appBar: AppBar(title: Text(t.plantCareAddPlant)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              LumaCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _barcode,
                      enabled: !_busy,
                      autocorrect: false,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (value) {
                        if (value.trim().isNotEmpty) _findBarcode();
                      },
                      onChanged: (_) => setState(() {
                        _scan = null;
                        _species = null;
                      }),
                      decoration: InputDecoration(
                        labelText: t.plantCareBarcode,
                        suffixIcon: IconButton(
                          tooltip: t.plantCareFindBarcode,
                          onPressed: _busy || _currentBarcode == null
                              ? null
                              : _findBarcode,
                          icon: const Icon(Icons.search_rounded),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (PlantCareScanner.cameraSupported) ...[
                          OutlinedButton.icon(
                            onPressed: _busy ? null : _scanCamera,
                            icon: const Icon(Icons.qr_code_scanner_rounded),
                            label: Text(t.plantCareScanCamera),
                          ),
                          OutlinedButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _readLabel(capture: true),
                            icon: const Icon(Icons.photo_camera_outlined),
                            label: Text(t.plantCarePhotographLabel),
                          ),
                        ],
                        if (PlantCareScanner.barcodeImageSupported ||
                            PlantCareScanner.textImageSupported)
                          OutlinedButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _readLabel(capture: false),
                            icon: const Icon(Icons.image_search_rounded),
                            label: Text(t.plantCareReadLabelFile),
                          ),
                        TextButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _withBusy(
                                  () => _chooseSpecies(lookUpFirst: true),
                                  errorText: t.plantCareLoadFailed,
                                ),
                          icon: const Icon(Icons.menu_book_rounded),
                          label: Text(t.plantCareChooseSpecies),
                        ),
                      ],
                    ),
                    if (_busy) ...[
                      const SizedBox(height: 12),
                      const LinearProgressIndicator(),
                    ],
                  ],
                ),
              ),
              if (species != null) ...[
                const SizedBox(height: 16),
                _plantForm(t, species),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _plantForm(L t, PlantSpecies species) => LumaCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          species.nameFor(t.localeName),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        PlantSpeciesInfo(species: species),
        const SizedBox(height: 16),
        TextField(
          controller: _nickname,
          maxLength: 120,
          enabled: !_busy,
          decoration: InputDecoration(
            labelText: t.plantCareNickname,
            hintText: species.nameFor(t.localeName),
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<PlantLocation>(
          initialValue: _location,
          isExpanded: true,
          decoration: InputDecoration(labelText: t.plantCareLocation),
          items: [
            for (final location in PlantLocation.values)
              DropdownMenuItem(
                value: location,
                child: Text(plantLocationLabel(t, location)),
              ),
          ],
          onChanged: _busy
              ? null
              : (value) => setState(() => _location = value!),
        ),
        if (_location != PlantLocation.inGround) ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<PlantPotSize>(
            initialValue: _pot,
            isExpanded: true,
            decoration: InputDecoration(labelText: t.plantCarePotSize),
            items: [
              for (final pot in PlantPotSize.values)
                DropdownMenuItem(
                  value: pot,
                  child: Text(plantPotLabel(t, pot)),
                ),
            ],
            onChanged: _busy ? null : (value) => setState(() => _pot = value!),
          ),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _busy ? null : _selectDate,
              icon: const Icon(Icons.event_outlined),
              label: Text(
                t.plantCareAcquiredOn(plantDate(context, _acquiredOn)),
              ),
            ),
            if (PlantCareScanner.photoSupported)
              OutlinedButton.icon(
                onPressed: _busy ? null : _selectPhoto,
                icon: const Icon(Icons.photo_outlined),
                label: Text(
                  _photoPath == null
                      ? t.plantCareAddPhoto
                      : t.plantCarePhotoSelected,
                ),
              ),
            if (_photoPath != null)
              IconButton(
                onPressed: _busy
                    ? null
                    : () => setState(() => _photoPath = null),
                tooltip: t.plantCareRemovePhoto,
                icon: const Icon(Icons.close_rounded),
              ),
          ],
        ),
        const SizedBox(height: 16),
        LumaPrimaryButton(
          label: t.commonSave,
          icon: Icons.check_rounded,
          onTap: _busy ? null : () => _save(species),
        ),
      ],
    ),
  );
}
