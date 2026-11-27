/// Central place for every phone number shown on crisis/SOS UI.
///
/// Numbers here were provided by the project team (2026-11-26). Only add
/// verified numbers — a wrong number on a crisis screen is worse than none.
class CrisisContact {
  const CrisisContact({required this.label, required this.phone});

  final String label;

  /// Digits/+/- only, or null if not configured yet. [SosOverlay] disables
  /// the call button instead of launching a broken `tel:` link when null.
  final String? phone;
}

class CrisisContacts {
  CrisisContacts._();

  static const guidanceOffice = CrisisContact(
    label: 'Ms. Aurine · WVSU Guidance Office',
    phone: '0951-218-0827',
  );

  static const psychiatricEmergency = CrisisContact(
    label: 'WVSU Medical Center · Psychiatric Ward',
    phone: '0906-457-1619',
  );

  static const all = [guidanceOffice, psychiatricEmergency];
}
