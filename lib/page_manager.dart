import 'dart:async';

import 'package:flutter/material.dart';
import 'package:quran_fi/consts/recitations.dart';
import 'package:quran_fi/consts/surahs.dart';
import 'package:quran_fi/models/recitator.dart';
import 'package:quran_fi/models/surah.dart';
import 'package:quran_fi/notifiers/repeat_mode_notifer.dart';
import 'package:quran_fi/services/api.dart';
import 'package:quran_fi/services/shared_prefs.dart';
import 'notifiers/play_button_notifier.dart';
import 'notifiers/progress_notifier.dart';
import 'package:audio_service/audio_service.dart';
import 'services/service_locator.dart';

class PageManager {
  final _audioHandler = getIt<AudioHandler>();

  // Listeners: Updates going to the UI
  final currentSongTitleNotifier = ValueNotifier<String>('');
  final playlistNotifier = ValueNotifier<List<String>>([]);
  final progressNotifier = ProgressNotifier();
  final isFirstSongNotifier = ValueNotifier<bool>(true);
  final playButtonNotifier = PlayButtonNotifier();
  final isLastSongNotifier = ValueNotifier<bool>(true);
  final isShuffleModeEnabledNotifier = ValueNotifier<bool>(false);
  final repeatModeNotifier = RepeatModeNotifer();
  final currentRecitator = ValueNotifier<Recitator>(
    Recitator.fromJson(
      recitations.firstWhere((reciter) => reciter['id'] == 7),
    ),
  );
  final currentSoundIndex = ValueNotifier<int>(0);
  final quranVolume = ValueNotifier<double>(1);
  final soundVolume = ValueNotifier<double>(1);
  final favoritesNotifier = ValueNotifier<List<Surah>>([]);
  final recentlyPlayedNotifier = ValueNotifier<List<Surah>>([]);
  final isChooseMode = ValueNotifier<bool>(false);
  final choosedSurahs = ValueNotifier<List<Surah>>([]);
  final sleepTimer = ValueNotifier<int>(0);

  Timer? _timer;

  List<MediaItem> get playlist => _audioHandler.queue.value;

  final List<Surah> _surahs = List.generate(
    allSurahs.length,
    (index) => Surah.fromJson(allSurahs[index]),
  );

  final List<Recitator> _recitators = List.generate(
    recitations.length,
    (index) => Recitator.fromJson(recitations[index]),
  );

  // Stops playback after the requested number of minutes.
  void setSleepTimer(int minutes) {
    _timer?.cancel();
    _timer = null;

    final safeMinutes = minutes > 0 ? minutes : 0;
    _audioHandler.customAction(
      'setSleepTimer',
      {'minutes': safeMinutes},
    );
    sleepTimer.value = safeMinutes;

    if (safeMinutes == 0) return;

    _timer = Timer.periodic(const Duration(minutes: 1), (timer) {
      final remaining = sleepTimer.value - 1;
      sleepTimer.value = remaining > 0 ? remaining : 0;
      if (sleepTimer.value == 0) {
        timer.cancel();
        _timer = null;
      }
    });
  }

  void chooseSurah(Surah surah) {
    if (!isChooseMode.value) return;

    final selected = List<Surah>.of(choosedSurahs.value);
    if (selected.contains(surah)) {
      selected.remove(surah);
    } else {
      selected.add(surah);
    }
    choosedSurahs.value = selected;
  }

  void switchChooseMode() {
    isChooseMode.value = !isChooseMode.value;
    if (!isChooseMode.value) {
      choosedSurahs.value = [];
    }
  }

  Future<void> _initFavorites() async {
    favoritesNotifier.value = await SharedPrefs.getFavorites();
  }

  Future<void> _initRecentlyPlayed() async {
    recentlyPlayedNotifier.value = await SharedPrefs.getRecentlyPlayed();
  }

  Future<void> changeFavorites(List<Surah> newFavorites) async {
    favoritesNotifier.value = List<Surah>.of(newFavorites);
    await SharedPrefs.setFavorites(newFavorites);
  }

  Future<void> addChosenSurahsToFavorites() async {
    final favorites = List<Surah>.of(favoritesNotifier.value);
    final chosen = List<Surah>.of(choosedSurahs.value);
    if (chosen.isEmpty) return;

    final allAlreadyFavorite =
        chosen.every((surah) => favorites.contains(surah));

    if (allAlreadyFavorite) {
      favorites.removeWhere(chosen.contains);
    } else {
      for (final surah in chosen) {
        if (!favorites.contains(surah)) favorites.add(surah);
      }
    }

    await changeFavorites(favorites);
  }

  Future<void> changeRecitator(int id) async {
    final recitator = _recitators.firstWhere(
      (element) => element.id == id,
    );
    currentRecitator.value = recitator;

    await stop();
    await _loadNewPlaylist();
    await play();
  }

  Future<void> _initDefaultRecitator() async {
    final defaultRecitatorId = await SharedPrefs.getDefaultRecitator();
    if (defaultRecitatorId == null) {
      currentRecitator.value = Recitator.fromJson(
        recitations.firstWhere((reciter) => reciter['id'] == 7),
      );
    } else {
      await setDefaultRecitator(defaultRecitatorId, init: true);
    }
  }

  Future<void> setDefaultRecitator(
    int recitatorId, {
    bool init = false,
  }) async {
    final recitator = _recitators.firstWhere(
      (element) => element.id == recitatorId,
    );
    currentRecitator.value = recitator;

    if (!init) {
      await stop();
      await _loadNewPlaylist();
      await play();
    }
  }

  Future<void> _loadNewPlaylist() async {
    final recitator = currentRecitator.value;
    final currentItems = List<MediaItem>.of(playlist);

    final newItems = await Future.wait(
      currentItems.map((item) async {
        final url = await getRecitionUrl(
          recitator.id,
          int.parse(item.id),
        );

        return MediaItem(
          id: item.id,
          title: item.title,
          album: item.album,
          artist: recitator.name,
          artUri: item.artUri,
          duration: item.duration,
          extras: {
            'url': url,
            'arabicTitle': item.extras?['arabicTitle'] ?? '',
          },
        );
      }),
    );

    await _audioHandler.updateQueue(newItems);
  }

  Future<void> setSoundIndex(int index) async {
    currentSoundIndex.value = index;
    await _audioHandler.customAction(
      'setSoundIndex',
      {'index': index},
    );
  }

  Future<void> setSoundVolume(double volume) async {
    final safeVolume = volume.clamp(0.0, 1.0).toDouble();
    soundVolume.value = safeVolume;
    await _audioHandler.customAction(
      'setSoundVolume',
      {'volume': safeVolume},
    );
  }

  void _listenToChangesInPlaylist() {
    _audioHandler.queue.listen((items) {
      playlistNotifier.value = items.map((item) => item.title).toList();
      if (items.isEmpty) currentSongTitleNotifier.value = '';
      _updateSkipButtons();
    });
  }

  void _listenToPlaybackState() {
    _audioHandler.playbackState.listen((state) {
      final isPlaying = state.playing;
      final processingState = state.processingState;

      if (processingState == AudioProcessingState.loading ||
          processingState == AudioProcessingState.buffering) {
        playButtonNotifier.value = ButtonState.loading;
      } else if (!isPlaying) {
        playButtonNotifier.value = ButtonState.paused;
      } else if (processingState != AudioProcessingState.completed) {
        playButtonNotifier.value = ButtonState.playing;
      } else {
        _audioHandler.seek(Duration.zero);
        _audioHandler.pause();
      }
    });
  }

  void _listenToCurrentPosition() {
    AudioService.position.listen((position) {
      final oldState = progressNotifier.value;
      progressNotifier.value = ProgressBarState(
        current: position,
        buffered: oldState.buffered,
        total: oldState.total,
      );
    });
  }

  void _listenToBufferedPosition() {
    _audioHandler.playbackState.listen((state) {
      final oldState = progressNotifier.value;
      progressNotifier.value = ProgressBarState(
        current: oldState.current,
        buffered: state.bufferedPosition,
        total: oldState.total,
      );
    });
  }

  void _listenToTotalDuration() {
    _audioHandler.mediaItem.listen((item) {
      progressNotifier.value = ProgressBarState(
        current: Duration.zero,
        buffered: Duration.zero,
        total: item?.duration ?? Duration.zero,
      );
    });
  }

  void _listenToChangesInSurah() {
    _audioHandler.mediaItem.listen((item) async {
      if (item != null && currentSongTitleNotifier.value != item.title) {
        final recentlyPlayed = List<Surah>.of(recentlyPlayedNotifier.value);
        recentlyPlayed.removeWhere(
          (surah) => surah.id == int.parse(item.id),
        );
        recentlyPlayed.insert(0, Surah.fromMediaItem(item));
        if (recentlyPlayed.length > 5) {
          recentlyPlayed.removeRange(5, recentlyPlayed.length);
        }

        await SharedPrefs.setRecentlyPlayed(recentlyPlayed);
        recentlyPlayedNotifier.value = recentlyPlayed;
      }

      currentSongTitleNotifier.value = item?.title ?? '';
      _updateSkipButtons();
    });
  }

  void _updateSkipButtons() {
    final item = _audioHandler.mediaItem.value;
    final items = _audioHandler.queue.value;

    if (items.length < 2 || item == null) {
      isFirstSongNotifier.value = true;
      isLastSongNotifier.value = true;
      return;
    }

    final index = items.indexWhere((entry) => entry.id == item.id);
    isFirstSongNotifier.value = index <= 0;
    isLastSongNotifier.value = index == items.length - 1;
  }

  Future<void> init() async {
    await Future.wait([
      _initDefaultRecitator(),
      _initFavorites(),
      _initRecentlyPlayed(),
    ]);
    _listenToChangesInPlaylist();
    _listenToPlaybackState();
    _listenToCurrentPosition();
    _listenToBufferedPosition();
    _listenToTotalDuration();
    _listenToChangesInSurah();
  }

  Future<void> playSurah(Surah surah) async {
    await stop();
    final index = playlist.indexWhere(
      (item) => int.tryParse(item.id) == surah.id,
    );

    if (index >= 0) {
      await _audioHandler.skipToQueueItem(index);
    } else {
      await add(surah, placeAtCurrentPosition: true);
      final newIndex = playlist.indexWhere(
        (item) => int.tryParse(item.id) == surah.id,
      );
      if (newIndex >= 0) {
        await _audioHandler.skipToQueueItem(newIndex);
      }
    }
    await play();
  }

  Future<void> setQuranVolume(double volume) async {
    final safeVolume = volume.clamp(0.0, 1.0).toDouble();
    await _audioHandler.customAction(
      'setVolume',
      {'volume': safeVolume},
    );
    quranVolume.value = safeVolume;
  }

  Future<void> play() => _audioHandler.play();

  Future<void> pause() => _audioHandler.pause();

  Future<void> seek(Duration position) => _audioHandler.seek(position);

  Future<void> previous() => _audioHandler.skipToPrevious();

  Future<void> next() => _audioHandler.skipToNext();

  Future<void> repeat() async {
    final mode = switch (repeatModeNotifier.value) {
      RepeatModeState.none => RepeatModeState.all,
      RepeatModeState.all => RepeatModeState.one,
      RepeatModeState.one => RepeatModeState.none,
    };

    repeatModeNotifier.value = mode;
    final audioMode = switch (mode) {
      RepeatModeState.all => AudioServiceRepeatMode.all,
      RepeatModeState.one => AudioServiceRepeatMode.one,
      RepeatModeState.none => AudioServiceRepeatMode.none,
    };
    await _audioHandler.setRepeatMode(audioMode);
  }

  Future<void> shuffle() async {
    final enabled = !isShuffleModeEnabledNotifier.value;
    await _audioHandler.setShuffleMode(
      enabled ? AudioServiceShuffleMode.all : AudioServiceShuffleMode.none,
    );
    isShuffleModeEnabledNotifier.value = enabled;
  }

  Future<bool> add(
    Surah surah, {
    bool placeAtCurrentPosition = false,
    int? index,
  }) async {
    final url = await getRecitionUrl(
      currentRecitator.value.id,
      surah.id,
    );
    final currentItems = _audioHandler.queue.value;
    final exists = currentItems.any(
      (item) => int.tryParse(item.id) == surah.id,
    );
    if (exists) return true;

    final item = MediaItem(
      id: surah.id.toString().padLeft(3, '0'),
      album: currentRecitator.value.name,
      title: surah.title,
      artUri: Uri.parse(
        'https://images.unsplash.com/photo-1576764402988-7143f9cca90a?q=80&w=1780&auto=format&fit=crop&ixlib=rb-4.0.3&ixid=M3wxMjA3fDB8MHxwaG90by1wYWdlfHx8fGVufDB8fHx8fA%3D%3D',
      ),
      extras: {
        'url': url,
        'arabicTitle': surah.arabicTitle,
      },
    );

    if (placeAtCurrentPosition) {
      final current = _audioHandler.mediaItem.value;
      if (current == null) {
        await _audioHandler.addQueueItem(item);
      } else {
        final currentIndex = currentItems.indexWhere(
          (entry) => entry.id == current.id,
        );
        await _audioHandler.insertQueueItem(
          currentIndex < 0 ? currentItems.length : currentIndex + 1,
          item,
        );
      }
    } else if (index == null || index < 0 || index >= currentItems.length) {
      await _audioHandler.addQueueItem(item);
    } else {
      await _audioHandler.insertQueueItem(index, item);
    }

    return false;
  }

  Future<void> addChosenSurahs() async {
    for (final surah in List<Surah>.of(choosedSurahs.value)) {
      await add(surah);
    }
  }

  Future<void> remove(Surah surah) async {
    final index = _audioHandler.queue.value.indexWhere(
      (item) => int.tryParse(item.id) == surah.id,
    );
    if (index >= 0) {
      await _audioHandler.removeQueueItemAt(index);
    }
  }

  Future<void> removeAll() async {
    await _audioHandler.customAction('clear');
    currentSongTitleNotifier.value = '';
    playlistNotifier.value = [];
    progressNotifier.value = ProgressBarState(
      current: Duration.zero,
      buffered: Duration.zero,
      total: Duration.zero,
    );
  }

  Future<void> move(int oldIndex, int newIndex) async {
    final length = playlist.length;
    if (oldIndex < 0 || oldIndex >= length ||
        newIndex < 0 || newIndex >= length || oldIndex == newIndex) {
      return;
    }

    final adjustedIndex = oldIndex < newIndex ? newIndex - 1 : newIndex;
    await _audioHandler.customAction(
      'move',
      {'oldIndex': oldIndex, 'newIndex': adjustedIndex},
    );
  }

  Future<void> dispose() async {
    _timer?.cancel();
    _timer = null;
    await _audioHandler.customAction('dispose');
    for (final notifier in [
      currentSongTitleNotifier,
      playlistNotifier,
      isFirstSongNotifier,
      isLastSongNotifier,
      isShuffleModeEnabledNotifier,
      currentRecitator,
      currentSoundIndex,
      quranVolume,
      soundVolume,
      favoritesNotifier,
      recentlyPlayedNotifier,
      isChooseMode,
      choosedSurahs,
      sleepTimer,
    ]) {
      notifier.dispose();
    }
    progressNotifier.dispose();
    playButtonNotifier.dispose();
    repeatModeNotifier.dispose();
  }

  Future<void> stop() async {
    await _audioHandler.stop();
  }

  List<Surah> get surahs => _surahs;

  List<Recitator> get recitators => _recitators;
}
