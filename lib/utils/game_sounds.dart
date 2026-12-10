/// Short synthesized sound effects, so no audio files need to ship.
library;

import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum GameSound {
  start([320, 480], 0.06),
  stop([210], 0.07),
  lose([180, 130], 0.14),
  win([523, 659, 784], 0.10),
  bigWin([523, 659, 784, 1047, 1319, 1568], 0.09);

  /// Notes in Hz, played one after another, each [noteSeconds] long.
  final List<double> notes;
  final double noteSeconds;

  const GameSound(this.notes, this.noteSeconds);
}

/// A mono 16-bit WAV file of the notes, each fading out.
Uint8List buildWav(List<double> notes, double noteSeconds) {
  const rate = 22050;
  final perNote = (rate * noteSeconds).round();
  final samples = perNote * notes.length;
  final data = ByteData(44 + samples * 2);

  void text(int offset, String value) {
    for (var i = 0; i < value.length; i++) {
      data.setUint8(offset + i, value.codeUnitAt(i));
    }
  }

  text(0, 'RIFF');
  data.setUint32(4, 36 + samples * 2, Endian.little);
  text(8, 'WAVE');
  text(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little); // PCM
  data.setUint16(22, 1, Endian.little); // mono
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  text(36, 'data');
  data.setUint32(40, samples * 2, Endian.little);

  var offset = 44;
  for (final note in notes) {
    for (var i = 0; i < perNote; i++) {
      final t = i / rate;
      // A quick fade in avoids clicks.
      final envelope = math.min(1.0, i / 100) * (1 - i / perNote);
      final value = math.sin(2 * math.pi * note * t) * envelope * 0.35;
      data.setInt16(offset, (value * 32767).round(), Endian.little);
      offset += 2;
    }
  }
  return data.buffer.asUint8List();
}

class GameSounds {
  static const _key = 'game_sounds_muted';
  static final ValueNotifier<bool> muted = ValueNotifier(false);

  /// Turned off in tests, where there's no audio device.
  static bool available = true;

  static final Map<GameSound, AudioPlayer> _players = {};

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    muted.value = prefs.getBool(_key) ?? false;
  }

  static Future<void> toggle() async {
    muted.value = !muted.value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, muted.value);
  }

  static Future<void> play(GameSound sound) async {
    if (!available || muted.value) return;
    try {
      final player = _players.putIfAbsent(
        sound,
        () => AudioPlayer()
          // Don't pause the player's own music for a blip.
          ..setAudioContext(AudioContextConfig(
            focus: AudioContextConfigFocus.mixWithOthers,
          ).build()),
      );
      await player.stop();
      await player.play(BytesSource(buildWav(sound.notes, sound.noteSeconds),
          mimeType: 'audio/wav'));
    } catch (e) {
      debugPrint('Sound failed: $e');
    }
  }
}
