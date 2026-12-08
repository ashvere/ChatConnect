import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../models/crisis_alert.dart';
import '../../models/office.dart';
import '../../services/alert_notifier.dart';
import '../../services/counselor_service.dart';
import '../../services/office_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/clay.dart';

/// On every counselor page: a sound, a browser notification and a pop-up
/// when a crisis alert arrives. The sound repeats every minute while a
/// urgent alert has nobody handling it. "Talk to a human" requests sound too.
///
/// "Do not disturb" and "Offline" silence alerts Kai flagged, but never
/// crisis-keyword or Peer Facilitator alerts.
class AlertWatcher extends StatefulWidget {
  const AlertWatcher({super.key, required this.child, required this.onOpen});

  final Widget child;

  /// Opens the inbox.
  final VoidCallback onOpen;

  @override
  State<AlertWatcher> createState() => _AlertWatcherState();
}

class _AlertWatcherState extends State<AlertWatcher> {
  late final CounselorService _service = context.read<CounselorService>();
  late final OfficeService _office = context.read<OfficeService>();
  final _seen = <String>{};

  /// Alerts with a pop-up showing.
  final _toasts = <String>[];
  late final Timer _repeat;
  Timer? _settle;

  /// Alerts that were already waiting when the app opened get a sound but
  /// no pop-up.
  bool _starting = true;

  @override
  void initState() {
    super.initState();
    _service.addListener(_check);
    _office.addListener(_check);
    _repeat = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_service.alerts.any((a) => _waiting(a) && _urgent(a))) {
        AlertNotifier.chime();
      }
    });
    _settle = Timer(const Duration(seconds: 4), () => _starting = false);
    _check();
  }

  static bool _waiting(CrisisAlert a) =>
      a.status == CrisisAlertStatus.newAlert && a.handledBy == null;
  static bool _urgent(CrisisAlert a) => a.source.isUrgent;

  void _check() {
    final fresh = [
      for (final a in _service.alerts)
        if (_waiting(a) && _seen.add(a.id)) a,
    ];
    var newRequest = false;
    for (final h in _office.handoffs) {
      if (h.isOpen && _seen.add(h.id)) newRequest = true;
    }
    final quiet = _office.myStatus.presence != Presence.online;
    if (fresh.any((a) => _urgent(a) || !quiet)) {
      AlertNotifier.chime();
      AlertNotifier.notify(
        'New crisis alert',
        'A student may need help now. Open the Guidance Office inbox.',
      );
    } else if (newRequest && !quiet) {
      AlertNotifier.chime();
      AlertNotifier.notify(
        'A student asked for a human',
        'Open the Guidance Office inbox to respond.',
      );
    }
    final before = _toasts.length;
    // Gone once someone has taken it.
    _toasts.removeWhere(
      (id) => !_service.alerts.any((a) => a.id == id && _waiting(a)),
    );
    if (!_starting) _toasts.addAll(fresh.map((a) => a.id));
    if ((fresh.isNotEmpty && !_starting) || before != _toasts.length) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _repeat.cancel();
    _settle?.cancel();
    _service.removeListener(_check);
    _office.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Names load a moment after the alert.
    final service = context.watch<CounselorService>();
    return Stack(
      children: [
        widget.child,
        if (_toasts.isNotEmpty)
          Positioned(
            top: 16,
            right: 16,
            left: MediaQuery.sizeOf(context).width < 420 ? 16 : null,
            child: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final id in _toasts.reversed.take(3))
                    for (final a in service.alerts.where((a) => a.id == id))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _Toast(
                          urgent: _urgent(a),
                          name: service.studentName(a.studentId),
                          onView: () {
                            setState(() => _toasts.remove(id));
                            widget.onOpen();
                          },
                          onClose: () => setState(() => _toasts.remove(id)),
                        ),
                      ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Toast extends StatelessWidget {
  const _Toast({
    required this.urgent,
    required this.name,
    required this.onView,
    required this.onClose,
  });

  final bool urgent;
  final String name;
  final VoidCallback onView;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Material(
      type: MaterialType.transparency,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Clay(
          borderRadius: 20,
          color: urgent ? AppColors.errorContainer : AppColors.clayButter,
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
          child: Row(
            children: [
              Icon(
                urgent
                    ? PhosphorIconsFill.siren
                    : PhosphorIconsFill.warningCircle,
                color: urgent ? AppColors.error : AppColors.tertiary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'New crisis alert from $name',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
              TextButton(onPressed: onView, child: const Text('View')),
              IconButton(
                tooltip: 'Dismiss',
                onPressed: onClose,
                icon: const Icon(PhosphorIconsBold.x, size: 16),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
