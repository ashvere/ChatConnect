import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../services/home_widget_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/clay.dart';
import '../../widgets/glass_card.dart';

/// Settings row that lets the student put the ChatConnect widget (quote of
/// the day, tinted to their latest mood) on their phone's home screen.
class HomeWidgetSetting extends StatefulWidget {
  const HomeWidgetSetting({super.key});

  @override
  State<HomeWidgetSetting> createState() => _HomeWidgetSettingState();
}

class _HomeWidgetSettingState extends State<HomeWidgetSetting>
    with WidgetsBindingObserver {
  bool _onHomeScreen = false;
  bool _canPin = false;
  bool _waitingForLauncher = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // The launcher's "add widget" prompt sits on top of the app, so re-check
  // when the student comes back to it.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final results = await Future.wait([
      HomeWidgetService.isOnHomeScreen(),
      HomeWidgetService.canRequestPin(),
    ]);
    if (!mounted) return;
    final added = results[0] && !_onHomeScreen;
    setState(() {
      _onHomeScreen = results[0];
      _canPin = results[1];
    });
    if (added && _waitingForLauncher) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Widget added to your home screen.')),
      );
    }
    _waitingForLauncher = false;
  }

  Future<void> _add() async {
    if (!_canPin) return _showManualSteps();
    _waitingForLauncher = true;
    try {
      await HomeWidgetService.requestPin();
      // Some launchers add it without leaving the app; check shortly after.
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) _refresh();
      });
    } catch (_) {
      _waitingForLauncher = false;
      if (mounted) await _showManualSteps();
    }
  }

  Future<void> _showManualSteps() {
    final ios = !kIsWeb && Platform.isIOS;
    final steps = _onHomeScreen
        ? const [
            'Go to your home screen.',
            'Press and hold the ChatConnect widget.',
            'Drag it to "Remove", or tap Remove.',
          ]
        : ios
        ? const [
            'Go to your home screen.',
            'Press and hold an empty spot until the apps jiggle.',
            'Tap + in the top corner and search for ChatConnect.',
            'Pick a size and tap Add Widget.',
          ]
        : const [
            'Go to your home screen.',
            'Press and hold an empty spot, then tap Widgets.',
            'Find ChatConnect in the list.',
            'Press and hold the widget, then drag it into place.',
          ];
    return showDialog(
      context: context,
      builder: (context) {
        final textTheme = Theme.of(context).textTheme;
        return AlertDialog(
          title: Text(
            _onHomeScreen ? 'Remove the widget' : 'Add the widget',
            style: textTheme.headlineSmall,
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: AppColors.clayPeach,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '${i + 1}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.clayPeachInk,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(steps[i], style: textTheme.bodyLarge),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Got it'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return GlassCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          const ClayIconBadge(
            icon: PhosphorIconsFill.squaresFour,
            color: AppColors.clayPeach,
            iconColor: AppColors.clayPeachInk,
            size: 42,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Home screen widget',
                  style: textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _onHomeScreen
                      ? 'On your home screen'
                      : 'A daily quote, tinted to match your mood',
                  style: textTheme.bodyMedium?.copyWith(
                    fontSize: 13,
                    color: _onHomeScreen ? AppColors.clayMintInk : null,
                    fontWeight: _onHomeScreen ? FontWeight.w700 : null,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (_onHomeScreen)
            TextButton(onPressed: _showManualSteps, child: const Text('Remove'))
          else
            ElevatedButton(
              onPressed: _add,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
              ),
              child: const Text('Add'),
            ),
        ],
      ),
    );
  }
}
