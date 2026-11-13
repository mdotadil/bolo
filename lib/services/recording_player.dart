import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

abstract class RecordingPlayer {
  Future<void> play(String absolutePath);

  /// Plays a bundled asset by its full key ("assets/voice/en/eat.mp3").
  /// Shares the player (and thus the iOS audio session) with recordings.
  Future<void> playAsset(String assetKey);

  /// Like [play]/[playAsset] but complete only when playback has finished
  /// (capped, so a missing completion event can never hang a sentence).
  Future<void> playAndWait(String absolutePath);
  Future<void> playAssetAndWait(String assetKey);
  Future<void> stop();
}

class AudioplayersRecordingPlayer implements RecordingPlayer {
  final AudioPlayer _player = AudioPlayer();

  @override
  Future<void> play(String absolutePath) async {
    await _player.stop();
    await _player.play(DeviceFileSource(absolutePath));
  }

  @override
  Future<void> playAsset(String assetKey) async {
    await _player.stop();
    // AssetSource resolves relative to the "assets/" prefix.
    final path = assetKey.startsWith('assets/')
        ? assetKey.substring('assets/'.length)
        : assetKey;
    await _player.play(AssetSource(path));
  }

  @override
  Future<void> playAndWait(String absolutePath) =>
      _andWait(() => play(absolutePath));

  @override
  Future<void> playAssetAndWait(String assetKey) =>
      _andWait(() => playAsset(assetKey));

  Future<void> _andWait(Future<void> Function() start) async {
    // Subscribe before starting so a short clip can't finish unseen.
    final done = _player.onPlayerComplete.first
        .timeout(const Duration(seconds: 10), onTimeout: () {});
    await start();
    await done;
  }

  @override
  Future<void> stop() => _player.stop();
}

final recordingPlayerProvider = Provider<RecordingPlayer>(
    (ref) => throw UnimplementedError('override in main'));
