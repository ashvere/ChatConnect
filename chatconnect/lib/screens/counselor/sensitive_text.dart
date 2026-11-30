import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether students' words are hidden until clicked. Kept on this browser;
/// hidden by default.
class PrivacyPrefs extends ChangeNotifier {
  PrivacyPrefs._() {
    _load();
  }

  static final instance = PrivacyPrefs._();
  static const _key = 'counselor_blur_sensitive';

  bool _blur = true;
  bool get blur => _blur;

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _blur = prefs.getBool(_key) ?? true;
      notifyListeners();
    } catch (e) {
      debugPrint('Privacy setting not loaded: $e');
    }
  }

  Future<void> setBlur(bool value) async {
    _blur = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, value);
    } catch (e) {
      debugPrint('Privacy setting not saved: $e');
    }
  }
}

/// A student's words, blurred until clicked and blurred again after 30
/// seconds, so someone passing by can't read them.
class SensitiveText extends StatefulWidget {
  const SensitiveText(this.text, {super.key, this.style, this.maxLines});

  final String text;
  final TextStyle? style;
  final int? maxLines;

  @override
  State<SensitiveText> createState() => _SensitiveTextState();
}

class _SensitiveTextState extends State<SensitiveText> {
  bool _shown = false;
  Timer? _hide;

  void _toggle() {
    _hide?.cancel();
    setState(() => _shown = !_shown);
    if (_shown) {
      _hide = Timer(const Duration(seconds: 30), () {
        if (mounted) setState(() => _shown = false);
      });
    }
  }

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: PrivacyPrefs.instance,
    builder: (context, _) {
      final text = Text(
        widget.text,
        style: widget.style,
        maxLines: widget.maxLines,
        overflow: widget.maxLines == null ? null : TextOverflow.ellipsis,
      );
      if (!PrivacyPrefs.instance.blur) return text;
      return Semantics(
        button: true,
        label: _shown ? null : 'Hidden message. Activate to show.',
        child: Tooltip(
          message: _shown ? 'Click to hide' : 'Click to show',
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggle,
              child: _shown
                  ? text
                  : ExcludeSemantics(
                      child: ClipRect(
                        child: ImageFiltered(
                          imageFilter: ImageFilter.blur(
                            sigmaX: 7,
                            sigmaY: 7,
                            tileMode: TileMode.decal,
                          ),
                          child: text,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      );
    },
  );
}
