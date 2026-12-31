import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:quran_fi/models/surah.dart';

const String baseURL = 'https://api.quran.com/api/v4';

Future<List<Surah>> getSurahs() async {
  final url = Uri.parse('$baseURL/chapters');
  final response = await http.get(url).timeout(
        const Duration(seconds: 20),
      );

  if (response.statusCode != 200) {
    throw Exception('Failed to load Surahs: HTTP ${response.statusCode}');
  }

  final data = jsonDecode(response.body) as Map<String, dynamic>;
  final chapters = data['chapters'] as List<dynamic>;

  return chapters
      .map((chapter) => Surah.fromJson(chapter as Map<String, dynamic>))
      .toList();
}

Future<String> getRecitionUrl(int recitatorId, int surahNumber) async {
  if (surahNumber < 1 || surahNumber > 114) {
    throw RangeError.range(surahNumber, 1, 114, 'surahNumber');
  }

  if (recitatorId == 92) {
    return 'https://server11.mp3quran.net/yasser/'
        '${surahNumber.toString().padLeft(3, '0')}.mp3';
  }

  final url = Uri.parse(
    '$baseURL/chapter_recitations/$recitatorId/$surahNumber',
  );
  final response = await http.get(url).timeout(
        const Duration(seconds: 20),
      );

  if (response.statusCode != 200) {
    throw Exception('Failed to load audio URL: HTTP ${response.statusCode}');
  }

  final data = jsonDecode(response.body) as Map<String, dynamic>;
  final audioFile = data['audio_file'] as Map<String, dynamic>?;
  final audioUrl = audioFile?['audio_url'] as String?;

  if (audioUrl == null || audioUrl.isEmpty) {
    throw const FormatException('The API response does not contain an audio URL.');
  }

  final parsedAudioUrl = Uri.tryParse(audioUrl);
  if (parsedAudioUrl == null ||
      !parsedAudioUrl.hasAuthority ||
      (parsedAudioUrl.scheme != 'https' && parsedAudioUrl.scheme != 'http')) {
    throw const FormatException('The API returned an invalid audio URL.');
  }

  return audioUrl;
}
