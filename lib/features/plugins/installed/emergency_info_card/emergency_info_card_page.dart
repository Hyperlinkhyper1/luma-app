import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import 'emergency_info_card_repository.dart';
import 'emergency_info_card_scope.dart';

class EmergencyInfoCardPage extends StatefulWidget {
  const EmergencyInfoCardPage({super.key});

  @override
  State<EmergencyInfoCardPage> createState() => _EmergencyInfoCardPageState();
}

class _EmergencyInfoCardPageState extends State<EmergencyInfoCardPage>
    with WidgetsBindingObserver {
  final _allergies = TextEditingController();
  final _medicalNotes = TextEditingController();
  String _bloodType = '';
  List<EmergencyContact> _contacts = [];

  EmergencyInfoCardRepository? _repository;
  EmergencyInfoCardStatus? _status;
  bool _loadFailed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!EmergencyInfoCardRepository.supported) return;
    final repository = EmergencyInfoCardScope.of(context);
    if (_repository == repository) return;
    _repository = repository;
    unawaited(_load());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _repository != null) {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _allergies.dispose();
    _medicalNotes.dispose();
    super.dispose();
  }

  EmergencyInfoCard get _draft => EmergencyInfoCard(
    allergies: _allergies.text.trim(),
    bloodType: _bloodType,
    medicalNotes: _medicalNotes.text.trim(),
    contacts: _contacts,
  );

  void _applyCard(EmergencyInfoCard card) {
    if (_allergies.text != card.allergies) _allergies.text = card.allergies;
    if (_medicalNotes.text != card.medicalNotes) {
      _medicalNotes.text = card.medicalNotes;
    }
    _bloodType = card.bloodType;
    _contacts = card.contacts.toList();
  }

  Future<void> _load() async {
    if (_busy) return;
    final initial = _status == null;
    if (initial) setState(() => _loadFailed = false);
    try {
      final status = await _repository!.load();
      if (!mounted || _busy) return;
      setState(() {
        if (_status == null) _applyCard(status.card);
        _status = status;
      });
    } catch (_) {
      if (mounted && _status == null) setState(() => _loadFailed = true);
    }
  }

  Future<void> _save(
    EmergencyInfoCard card, {
    required bool enabled,
    bool saveDraft = false,
    bool requestPermission = false,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (requestPermission && !_status!.notificationsAllowed) {
        await _repository!.requestNotifications();
        if (!mounted) return;
      }
      final status = await _repository!.save(card, enabled: enabled);
      if (!mounted) return;
      setState(() {
        _status = status;
        if (saveDraft) _applyCard(status.card);
      });
      if (saveDraft) _message(L.of(context).emergencyInfoSaved);
    } catch (_) {
      if (mounted) _message(L.of(context).emergencyInfoSaveFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setLockScreenEnabled(bool enabled) async {
    if (!enabled) {
      await _save(_status!.card, enabled: false);
      return;
    }
    final draft = _draft;
    final t = L.of(context);
    FocusManager.instance.primaryFocus?.unfocus();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.emergencyInfoLockScreen),
        content: Text(t.emergencyInfoConsent),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.emergencyInfoSaveAndShow),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _save(draft, enabled: true, saveDraft: true, requestPermission: true);
  }

  Future<void> _openSettings(Future<void> Function() open) async {
    try {
      await open();
    } catch (_) {
      if (mounted) _message(L.of(context).emergencyInfoSettingsFailed);
    }
  }

  void _message(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _editContact([int? index]) async {
    final contact = await showDialog<EmergencyContact>(
      context: context,
      builder: (_) =>
          _ContactDialog(contact: index == null ? null : _contacts[index]),
    );
    if (contact == null || !mounted) return;
    setState(() {
      if (index == null) {
        _contacts.add(contact);
      } else {
        _contacts[index] = contact;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    if (!EmergencyInfoCardRepository.supported) {
      return Center(
        child: LumaEmptyState(
          icon: Icons.medical_information_outlined,
          title: t.pluginNameEmergencyInfoCard,
          subtitle: t.emergencyInfoAndroidOnly,
        ),
      );
    }
    final status = _status;
    if (status == null) {
      return Center(
        child: _loadFailed
            ? LumaEmptyState(
                icon: Icons.error_outline_rounded,
                title: t.emergencyInfoLoadFailed,
                action: LumaPrimaryButton(label: t.commonRetry, onTap: _load),
              )
            : const CircularProgressIndicator(),
      );
    }

    final draft = _draft;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _medicalDetails(t),
                const SizedBox(height: 12),
                _emergencyContacts(t),
                const SizedBox(height: 12),
                LumaPrimaryButton(
                  icon: Icons.save_outlined,
                  label: t.commonSave,
                  onTap: _busy || draft.hasSameDetails(status.card)
                      ? null
                      : () {
                          FocusManager.instance.primaryFocus?.unfocus();
                          unawaited(
                            _save(
                              draft,
                              enabled: status.enabled && !draft.isEmpty,
                              saveDraft: true,
                            ),
                          );
                        },
                ),
                const SizedBox(height: 16),
                _lockScreen(t, status, draft),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _medicalDetails(L t) => LumaCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          t.emergencyInfoMedicalDetails,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _allergies,
          enabled: !_busy,
          onChanged: (_) => setState(() {}),
          minLines: 1,
          maxLines: 4,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: t.emergencyInfoAllergies),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _bloodType,
          decoration: InputDecoration(labelText: t.emergencyInfoBloodType),
          items: [
            DropdownMenuItem(value: '', child: Text(t.commonUnknown)),
            for (final type in EmergencyInfoCard.bloodTypes)
              DropdownMenuItem(value: type, child: Text(type)),
          ],
          onChanged: _busy
              ? null
              : (value) => setState(() => _bloodType = value!),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _medicalNotes,
          enabled: !_busy,
          onChanged: (_) => setState(() {}),
          minLines: 2,
          maxLines: 6,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: t.emergencyInfoMedicalNotes),
        ),
      ],
    ),
  );

  Widget _emergencyContacts(L t) => LumaCard(
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t.emergencyInfoContacts,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final (index, contact) in _contacts.indexed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(contact.name),
              subtitle: Text(contact.phone),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: t.commonEdit,
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: _busy ? null : () => _editContact(index),
                  ),
                  IconButton(
                    tooltip: t.commonRemove,
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: _busy
                        ? null
                        : () => setState(() => _contacts.removeAt(index)),
                  ),
                ],
              ),
            ),
          TextButton.icon(
            onPressed: _busy ? null : _editContact,
            icon: const Icon(Icons.person_add_outlined),
            label: Text(t.emergencyInfoAddContact),
          ),
        ],
      ),
    ),
  );

  Widget _lockScreen(
    L t,
    EmergencyInfoCardStatus status,
    EmergencyInfoCard draft,
  ) {
    final description = switch (status) {
      EmergencyInfoCardStatus(lockScreenSupported: false) =>
        t.emergencyInfoLockScreenRequiresAndroid10,
      EmergencyInfoCardStatus(enabled: false) when draft.isEmpty =>
        t.emergencyInfoAddDetailsFirst,
      _ => t.emergencyInfoLockScreenDescription,
    };
    final helper = switch (status) {
      EmergencyInfoCardStatus(enabled: false) => null,
      EmergencyInfoCardStatus(notificationsAllowed: false) =>
        t.emergencyInfoNotificationsBlocked,
      EmergencyInfoCardStatus(lockScreenNotificationsAllowed: false) =>
        t.emergencyInfoLockScreenBlocked,
      EmergencyInfoCardStatus(notificationActive: false) =>
        t.emergencyInfoNotificationHidden,
      _ => t.emergencyInfoLockScreenHint,
    };
    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              value: status.enabled,
              contentPadding: EdgeInsets.zero,
              title: Text(t.emergencyInfoLockScreen),
              subtitle: Text(description),
              onChanged:
                  _busy ||
                      !status.lockScreenSupported ||
                      (draft.isEmpty && !status.enabled)
                  ? null
                  : _setLockScreenEnabled,
            ),
          ),
          if (helper != null) ...[
            const SizedBox(height: 8),
            Text(helper, style: Theme.of(context).textTheme.bodySmall),
            Wrap(
              spacing: 8,
              children: [
                if (!status.notificationsAllowed ||
                    status.lockScreenNotificationsAllowed == false)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _openSettings(
                            _repository!.openNotificationSettings,
                          ),
                    child: Text(t.emergencyInfoNotificationSettings),
                  ),
                if (status.notificationsAllowed && !status.notificationActive)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _save(status.card, enabled: true),
                    child: Text(t.emergencyInfoShowNotification),
                  ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () =>
                            _openSettings(_repository!.openLockScreenSettings),
                  child: Text(t.emergencyInfoLockScreenSettings),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ContactDialog extends StatefulWidget {
  const _ContactDialog({this.contact});

  final EmergencyContact? contact;

  @override
  State<_ContactDialog> createState() => _ContactDialogState();
}

class _ContactDialogState extends State<_ContactDialog> {
  late final _name = TextEditingController(text: widget.contact?.name);
  late final _phone = TextEditingController(text: widget.contact?.phone);
  bool _fieldsMissing = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    if (name.isEmpty || phone.isEmpty) {
      setState(() => _fieldsMissing = true);
      return;
    }
    Navigator.pop(context, (name: name, phone: phone));
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return AlertDialog(
      title: Text(
        widget.contact == null
            ? t.emergencyInfoAddContact
            : t.emergencyInfoEditContact,
      ),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: t.commonName),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(labelText: t.emergencyInfoPhone),
            onSubmitted: (_) => _submit(),
          ),
          if (_fieldsMissing) ...[
            const SizedBox(height: 8),
            Text(
              t.emergencyInfoContactRequired,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.commonCancel),
        ),
        FilledButton(onPressed: _submit, child: Text(t.commonSave)),
      ],
    );
  }
}
