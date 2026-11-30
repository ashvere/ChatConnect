import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/crisis_alert.dart';
import '../../services/alert_notifier.dart';
import '../../services/counselor_service.dart';
import '../../services/office_service.dart';

/// Plays a sound and shows a browser notification when a crisis alert or a
/// "talk to a human" request arrives. The sound repeats every minute while
/// an urgent alert has nobody handling it.
class AlertWatcher extends StatefulWidget {
  const AlertWatcher({super.key, required this.child});

  final Widget child;

  @override
  State<AlertWatcher> createState() => _AlertWatcherState();
}

class _AlertWatcherState extends State<AlertWatcher> {
  late final CounselorService _service = context.read<CounselorService>();
  late final OfficeService _office = context.read<OfficeService>();
  final _seen = <String>{};
  late final Timer _repeat;

  @override
  void initState() {
    super.initState();
    _service.addListener(_check);
    _office.addListener(_check);
    _repeat = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_service.alerts.any(_waiting)) AlertNotifier.chime();
    });
    _check();
  }

  bool _waiting(CrisisAlert a) =>
      a.status == CrisisAlertStatus.newAlert &&
      a.handledBy == null &&
      a.source.isUrgent;

  void _check() {
    var newAlert = false, newRequest = false;
    for (final a in _service.alerts) {
      if (a.status == CrisisAlertStatus.newAlert && _seen.add(a.id)) {
        newAlert = true;
      }
    }
    for (final h in _office.handoffs) {
      if (h.isOpen && _seen.add(h.id)) newRequest = true;
    }
    if (newAlert) {
      AlertNotifier.chime();
      AlertNotifier.notify(
        'New crisis alert',
        'A student may need help now. Open the Guidance Office inbox.',
      );
    } else if (newRequest) {
      AlertNotifier.chime();
      AlertNotifier.notify(
        'A student asked for a human',
        'Open the Guidance Office inbox to respond.',
      );
    }
  }

  @override
  void dispose() {
    _repeat.cancel();
    _service.removeListener(_check);
    _office.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
