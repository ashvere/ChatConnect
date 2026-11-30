import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

bool get supported => globalContext.has('Notification');

String get permission => supported ? web.Notification.permission : 'denied';

web.AudioContext? _audio;

Future<void> requestPermission() async {
  if (!supported) return;
  try {
    // Called from a button press, which also lets the browser play sound.
    _audio ??= web.AudioContext();
    _audio!.resume();
    await web.Notification.requestPermission().toDart;
  } catch (e) {
    debugPrint('Notification permission failed: $e');
  }
}

/// Two short rising tones.
void chime() {
  try {
    final audio = _audio ??= web.AudioContext();
    audio.resume();
    final now = audio.currentTime;
    for (final (i, hz) in const [660, 880].indexed) {
      final start = now + i * 0.22;
      final osc = audio.createOscillator();
      final gain = audio.createGain();
      osc.frequency.value = hz.toDouble();
      gain.gain.setValueAtTime(0.0001, start);
      gain.gain.exponentialRampToValueAtTime(0.25, start + 0.03);
      gain.gain.exponentialRampToValueAtTime(0.0001, start + 0.2);
      osc.connect(gain);
      gain.connect(audio.destination);
      osc.start(start);
      osc.stop(start + 0.22);
    }
  } catch (e) {
    debugPrint('Alert sound failed: $e');
  }
}

void notify(String title, String body) {
  if (permission != 'granted') return;
  try {
    final n = web.Notification(
      title,
      web.NotificationOptions(body: body, tag: 'chatconnect-alert'),
    );
    n.onclick = ((web.Event _) {
      web.window.focus();
      n.close();
    }).toJS;
  } catch (e) {
    debugPrint('Notification failed: $e');
  }
}
