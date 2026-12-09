import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

typedef EmergencyContact = ({String name, String phone});

class EmergencyInfoCard {
  const EmergencyInfoCard({
    this.allergies = '',
    this.bloodType = '',
    this.medicalNotes = '',
    this.contacts = const [],
  });

  factory EmergencyInfoCard.fromMap(Map<Object?, Object?> data) {
    final contacts = (data['contacts'] as List<Object?>? ?? const [])
        .cast<Map<Object?, Object?>>()
        .map(
          (contact) => (
            name: contact['name'] as String,
            phone: contact['phone'] as String,
          ),
        )
        .toList(growable: false);
    return EmergencyInfoCard(
      allergies: data['allergies'] as String? ?? '',
      bloodType: data['bloodType'] as String? ?? '',
      medicalNotes: data['medicalNotes'] as String? ?? '',
      contacts: contacts,
    );
  }

  static const bloodTypes = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

  final String allergies;
  final String bloodType;
  final String medicalNotes;
  final List<EmergencyContact> contacts;

  bool get isEmpty =>
      allergies.isEmpty &&
      bloodType.isEmpty &&
      medicalNotes.isEmpty &&
      contacts.isEmpty;

  bool hasSameDetails(EmergencyInfoCard other) =>
      allergies == other.allergies &&
      bloodType == other.bloodType &&
      medicalNotes == other.medicalNotes &&
      listEquals(contacts, other.contacts);

  Map<String, Object> toMap() => {
    'allergies': allergies,
    'bloodType': bloodType,
    'medicalNotes': medicalNotes,
    'contacts': [
      for (final contact in contacts)
        {'name': contact.name, 'phone': contact.phone},
    ],
  };
}

class EmergencyInfoCardStatus {
  const EmergencyInfoCardStatus({
    required this.card,
    required this.enabled,
    required this.lockScreenSupported,
    required this.notificationsAllowed,
    required this.notificationActive,
    required this.lockScreenNotificationsAllowed,
  });

  factory EmergencyInfoCardStatus.fromMap(Map<Object?, Object?> data) =>
      EmergencyInfoCardStatus(
        card: EmergencyInfoCard.fromMap(data['card'] as Map<Object?, Object?>),
        enabled: data['enabled'] as bool,
        lockScreenSupported: data['lockScreenSupported'] as bool,
        notificationsAllowed: data['notificationsAllowed'] as bool,
        notificationActive: data['notificationActive'] as bool,
        lockScreenNotificationsAllowed:
            data['lockScreenNotificationsAllowed'] as bool?,
      );

  final EmergencyInfoCard card;
  final bool enabled;
  final bool lockScreenSupported;
  final bool notificationsAllowed;
  final bool notificationActive;
  final bool? lockScreenNotificationsAllowed;
}

/// Reads and writes the local Android store used by the lock screen activity.
class EmergencyInfoCardRepository {
  const EmergencyInfoCardRepository();

  static const _channel = MethodChannel('luma/emergency_info');

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<EmergencyInfoCardStatus> load() => _readStatus('load');

  Future<EmergencyInfoCardStatus> save(
    EmergencyInfoCard card, {
    required bool enabled,
  }) => _readStatus('save', {'card': card.toMap(), 'enabled': enabled});

  Future<bool> requestNotifications() async =>
      await _channel.invokeMethod<bool>('requestNotifications') ?? false;

  Future<void> openNotificationSettings() =>
      _channel.invokeMethod<void>('openNotificationSettings');

  Future<void> openLockScreenSettings() =>
      _channel.invokeMethod<void>('openLockScreenSettings');

  Future<void> disableLockScreen() async {
    if (supported) await _channel.invokeMethod<void>('disable');
  }

  Future<EmergencyInfoCardStatus> _readStatus(
    String method, [
    Map<String, Object>? arguments,
  ]) async {
    final data = await _channel.invokeMapMethod<Object?, Object?>(
      method,
      arguments,
    );
    if (data == null) {
      throw StateError('Android did not return the emergency info card.');
    }
    return EmergencyInfoCardStatus.fromMap(data);
  }
}
