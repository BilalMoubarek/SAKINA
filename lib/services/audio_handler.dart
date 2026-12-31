import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:quran_fi/consts/sounds.dart';

Future<AudioHandler> initAudioService() async {
  return AudioService.init(
    builder: () => MyAudioHandler(),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.mycompany.myapp.audio',
      androidNotificationChannelName: 'Quran',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
      androidNotificationIcon: 'mipmap/icon_removebg',
    ),
  );
}

class MyAudioHandler extends BaseAudioHandler {
  final AudioPlayer _player = AudioPlayer();
  final AudioPlayer _soundPlayer = AudioPlayer();
  Timer? _sleepTimer;

  bool isSoundOn = false;

  MyAudioHandler() {
    _loadEmptyPlaylist();
    _listenForSequenceStateChanges();
    _notifyAudioHandlerAboutPlaybackEvents();
    _listenForDurationChanges();
    _listenForCurrentSurahIndexChanges();
  }

  int getCurrentIndex() => _player.currentIndex ?? 0;

  Future<void> _loadEmptyPlaylist() async {
    try {
      await _player.setAudioSources([]);
    } catch (error, stackTrace) {
      if (kDebugMode) {
        debugPrint('Unable to initialize the empty audio playlist: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    }
  }

  void _notifyAudioHandlerAboutPlaybackEvents() {
    _player.playbackEventStream.listen(
      (PlaybackEvent event) {
        final playing = _player.playing;
        playbackState.add(
          playbackState.value.copyWith(
            controls: [
              MediaControl.skipToPrevious,
              if (playing) MediaControl.pause else MediaControl.play,
              MediaControl.skipToNext,
            ],
            shuffleMode: _player.shuffleModeEnabled
                ? AudioServiceShuffleMode.all
                : AudioServiceShuffleMode.none,
            systemActions: const {MediaAction.seek},
            androidCompactActionIndices: const [0, 1, 2],
            processingState: const {
              ProcessingState.idle: AudioProcessingState.idle,
              ProcessingState.loading: AudioProcessingState.loading,
              ProcessingState.buffering: AudioProcessingState.buffering,
              ProcessingState.ready: AudioProcessingState.ready,
              ProcessingState.completed: AudioProcessingState.completed,
            }[_player.processingState]!,
            playing: playing,
            updatePosition: _player.position,
            bufferedPosition: _player.bufferedPosition,
            queueIndex: event.currentIndex,
          ),
        );
      },
      onError: (Object error, StackTrace stackTrace) {
        if (kDebugMode) {
          debugPrint('Audio playback stream error: $error');
          debugPrintStack(stackTrace: stackTrace);
        }
      },
    );
  }

  void _listenForSequenceStateChanges() {
    _player.sequenceStateStream.listen((SequenceState? sequenceState) {
      final sequence = sequenceState?.effectiveSequence;
      if (sequence == null || sequence.isEmpty) {
        queue.add(<MediaItem>[]);
        return;
      }

      final items = sequence.map((source) => source.tag as MediaItem);
      queue.add(items.toList());
    });
  }

  void _listenForDurationChanges() {
    _player.durationStream.listen((duration) {
      var index = _player.currentIndex;
      final currentQueue = queue.value;
      if (index == null || currentQueue.isEmpty) return;

      if (_player.shuffleModeEnabled) {
        index = _player.shuffleIndices.indexOf(index);
      }
      if (index < 0 || index >= currentQueue.length) return;

      final updatedItem = currentQueue[index].copyWith(duration: duration);
      final updatedQueue = List<MediaItem>.of(currentQueue);
      updatedQueue[index] = updatedItem;
      queue.add(updatedQueue);
      mediaItem.add(updatedItem);
    });
  }

  UriAudioSource _createAudioSource(MediaItem item) {
    final rawUrl = item.extras?['url'];
    if (rawUrl is! String || rawUrl.isEmpty) {
      throw ArgumentError.value(rawUrl, 'item.extras[url]', 'A valid URL is required.');
    }

    final uri = Uri.tryParse(rawUrl);
    if (uri == null ||
        !uri.hasAuthority ||
        (uri.scheme != 'https' && uri.scheme != 'http')) {
      throw ArgumentError.value(rawUrl, 'item.extras[url]', 'Expected an HTTP(S) URL.');
    }

    return AudioSource.uri(uri, tag: item);
  }

  void _listenForCurrentSurahIndexChanges() {
    _player.currentIndexStream.listen((index) {
      final currentQueue = queue.value;
      if (index == null || currentQueue.isEmpty) return;

      var queueIndex = index;
      if (_player.shuffleModeEnabled) {
        queueIndex = _player.shuffleIndices.indexOf(index);
      }
      if (queueIndex < 0 || queueIndex >= currentQueue.length) return;

      mediaItem.add(currentQueue[queueIndex]);
    });
  }

  @override
  Future<void> addQueueItems(List<MediaItem> mediaItems) async {
    if (mediaItems.isEmpty) return;
    final sources = mediaItems.map(_createAudioSource).toList();
    await _player.addAudioSources(sources);
  }

  @override
  Future<void> addQueueItem(MediaItem item) async {
    await _player.addAudioSource(_createAudioSource(item));
  }

  @override
  Future<void> insertQueueItem(int index, MediaItem item) async {
    await _player.insertAudioSource(index, _createAudioSource(item));
  }

  @override
  Future<void> removeQueueItemAt(int index) async {
    if (index < 0 || index >= queue.value.length) return;
    await _player.removeAudioSourceAt(index);
  }

  @override
  Future<void> updateQueue(List<MediaItem> items) async {
    await _player.clearAudioSources();
    await addQueueItems(items);
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    final enabled = shuffleMode != AudioServiceShuffleMode.none;
    if (enabled) {
      await _player.shuffle();
    }
    await _player.setShuffleModeEnabled(enabled);
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    final mode = switch (repeatMode) {
      AudioServiceRepeatMode.all => LoopMode.all,
      AudioServiceRepeatMode.one => LoopMode.one,
      _ => LoopMode.off,
    };
    await _player.setLoopMode(mode);
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index < 0 || index >= queue.value.length) return;
    var playerIndex = index;
    if (_player.shuffleModeEnabled) {
      playerIndex = _player.shuffleIndices.indexOf(index);
    }
    if (playerIndex < 0) return;
    await _player.seek(Duration.zero, index: playerIndex);
  }

  @override
  Future<void> play() async {
    // Start both players together and await their startup so playback errors
    // are propagated to the caller instead of becoming unhandled futures.
    await Future.wait([
      _player.play(),
      if (isSoundOn) _soundPlayer.play(),
    ]);
  }

  @override
  Future<void> skipToNext() async {
    if (_player.hasNext) await _player.seekToNext();
  }

  @override
  Future<void> skipToPrevious() async {
    if (_player.hasPrevious) await _player.seekToPrevious();
  }

  @override
  Future<void> pause() async {
    await Future.wait([
      _player.pause(),
      _soundPlayer.pause(),
    ]);
  }

  @override
  Future<void> stop() async {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    // Keep the selected ambience enabled so it resumes with the next Surah.
    await _soundPlayer.pause();
    await _player.stop();
    await super.stop();
  }

  @override
  Future<void> customAction(
    String name, [
    Map<String, dynamic>? extras,
  ]) async {
    switch (name) {
      case 'dispose':
        _sleepTimer?.cancel();
        _sleepTimer = null;
        await _player.dispose();
        await _soundPlayer.dispose();
        await super.stop();
        break;

      case 'removeAll':
      case 'clear':
        await _player.clearAudioSources();
        queue.add(<MediaItem>[]);
        mediaItem.add(null);
        break;

      case 'setVolume':
        final volume = extras?['volume'];
        if (volume is num) {
          await _player.setVolume(volume.toDouble().clamp(0.0, 1.0).toDouble());
        }
        break;

      case 'setSoundIndex':
        final index = extras?['index'];
        if (index is! int || index < 0 || index >= sounds.length) {
          throw ArgumentError.value(index, 'index', 'Invalid sound index.');
        }

        await _soundPlayer.pause();
        if (index == 0) {
          isSoundOn = false;
          return;
        }

        final soundName = sounds.keys.elementAt(index);
        await _soundPlayer.setAudioSource(
          AudioSource.asset('assets/audio/$soundName.mp3'),
        );
        await _soundPlayer.setLoopMode(LoopMode.one);
        isSoundOn = true;
        if (_player.playing) {
          unawaited(_soundPlayer.play());
        }
        break;

      case 'setSoundVolume':
        final volume = extras?['volume'];
        if (volume is num) {
          await _soundPlayer.setVolume(
            volume.toDouble().clamp(0.0, 1.0).toDouble(),
          );
        }
        break;

      case 'move':
        final oldIndex = extras?['oldIndex'];
        final newIndex = extras?['newIndex'];
        if (oldIndex is int &&
            newIndex is int &&
            oldIndex >= 0 &&
            oldIndex < queue.value.length &&
            newIndex >= 0 &&
            newIndex < queue.value.length) {
          await _player.moveAudioSource(oldIndex, newIndex);
        }
        break;

      case 'setSleepTimer':
        _sleepTimer?.cancel();
        _sleepTimer = null;
        final minutes = extras?['minutes'];
        if (minutes is int && minutes > 0) {
          _sleepTimer = Timer(Duration(minutes: minutes), () {
            unawaited(pause());
          });
        }
        break;
    }
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  int get queueLength => queue.value.length;

  int get currentPlaylistIndex =>
      _player.currentIndex ?? queue.value.length - 1;
}
