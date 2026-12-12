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
  tick([880], 0.07),
  flip([520, 780], 0.03),
  peg([1250], 0.025),
  milestone([784, 1175], 0.08),
  bigWin([523, 659, 784, 1047, 1319, 1568], 0.09);

  /// Notes in Hz, played one after another, each [noteSeconds] long.
  final List<double> notes;
  final double noteSeconds;

  const GameSound(this.notes, this.noteSeconds);
}

/// A mono 16-bit WAV file of samples between -1 and 1.
Uint8List _wav(List<double> samples) {
  const rate = 22050;
  final data = ByteData(44 + samples.length * 2);

  void text(int offset, String value) {
    for (var i = 0; i < value.length; i++) {
      data.setUint8(offset + i, value.codeUnitAt(i));
    }
  }

  text(0, 'RIFF');
  data.setUint32(4, 36 + samples.length * 2, Endian.little);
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
  data.setUint32(40, samples.length * 2, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    data.setInt16(44 + i * 2,
        (samples[i].clamp(-1.0, 1.0) * 32767).round(), Endian.little);
  }
  return data.buffer.asUint8List();
}

/// Soft low-pitched noise, like a jet engine, that loops without a click.
Uint8List buildRumbleWav() {
  const length = 22050, blend = 2200;
  final random = math.Random(7);
  var level = 0.0;
  final noise = List.generate(length + blend, (i) {
    level = level * 0.96 + (random.nextDouble() * 2 - 1) * 0.04;
    return level * 2.4;
  });
  return _wav(List.generate(length, (i) {
    // The start is mixed with what would follow the end.
    final mix = i < blend ? i / blend : 1.0;
    return noise[i] * mix + (i < blend ? noise[length + i] * (1 - mix) : 0);
  }));
}

/// Fast soft clicks, like reels turning, that loop cleanly.
Uint8List buildReelWav() {
  const perClick = 1575, clicks = 7;
  return _wav(List.generate(perClick * clicks, (i) {
    final t = (i % perClick) / 22050;
    return math.sin(2 * math.pi * 620 * t) * math.exp(-t * 180) * 0.4;
  }));
}

/// A burst of noise that dies away.
Uint8List buildBoomWav() {
  const length = 17640;
  final random = math.Random(11);
  var level = 0.0;
  return _wav(List.generate(length, (i) {
    level = level * 0.8 + (random.nextDouble() * 2 - 1) * 0.2;
    final fade = math.pow(1 - i / length, 2);
    final thud = math.sin(2 * math.pi * 55 * i / 22050) * 0.5;
    return (level * 2 + thud) * fade * 0.8;
  }));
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
  static AudioPlayer? _engine;
  static AudioPlayer? _boom;
  static bool _engineOn = false;

  // Don't pause the player's own music for game sounds.
  static AudioPlayer _newPlayer() => AudioPlayer()
    ..setAudioContext(AudioContextConfig(
      focus: AudioContextConfigFocus.mixWithOthers,
    ).build());

  /// Starts the looping engine noise, or does nothing if it's running.
  static Future<void> startEngine() => _startLoop(buildRumbleWav);

  /// The rattle of spinning reels. [stopEngine] ends it too.
  static Future<void> startReels() => _startLoop(buildReelWav);

  static Future<void> _startLoop(Uint8List Function() sound) async {
    if (!available || muted.value || _engineOn) return;
    _engineOn = true;
    try {
      final player = _engine ??= _newPlayer();
      await player.setReleaseMode(ReleaseMode.loop);
      await player.setPlaybackRate(1);
      await player.play(BytesSource(sound(), mimeType: 'audio/wav'),
          volume: 0.5);
      // Stopped while it was still loading.
      if (!_engineOn) await player.stop();
    } catch (e) {
      debugPrint('Engine sound failed: $e');
    }
  }

  /// Raises the engine's pitch as the flight goes on. 1 is normal.
  static Future<void> revEngine(double rate) async {
    if (!_engineOn) return;
    try {
      await _engine?.setPlaybackRate(rate);
    } catch (e) {
      debugPrint('Engine pitch failed: $e');
    }
  }

  static Future<void> stopEngine() async {
    if (!_engineOn) return;
    _engineOn = false;
    try {
      await _engine?.stop();
    } catch (e) {
      debugPrint('Engine stop failed: $e');
    }
  }

  static Future<void> explode() async {
    if (!available || muted.value) return;
    try {
      final player = _boom ??= _newPlayer();
      await player.stop();
      await player.play(BytesSource(buildBoomWav(), mimeType: 'audio/wav'));
    } catch (e) {
      debugPrint('Sound failed: $e');
    }
  }

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    muted.value = prefs.getBool(_key) ?? false;
  }

  static Future<void> toggle() async {
    muted.value = !muted.value;
    if (muted.value) await stopEngine();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, muted.value);
  }

  static Future<void> play(GameSound sound) async {
    if (!available || muted.value) return;
    try {
      final player = _players.putIfAbsent(sound, _newPlayer);
      await player.stop();
      await player.play(BytesSource(buildWav(sound.notes, sound.noteSeconds),
          mimeType: 'audio/wav'));
    } catch (e) {
      debugPrint('Sound failed: $e');
    }
  }
}
