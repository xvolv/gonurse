import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;

import '../../config.dart';

/// One news item from `news.json`.
class NewsItem {
  final String id;
  final DateTime date;
  final String title;
  final String body;

  const NewsItem({
    required this.id,
    required this.date,
    required this.title,
    required this.body,
  });

  factory NewsItem.fromJson(Map<String, dynamic> json) => NewsItem(
    id: json['id'] as String,
    date: DateTime.parse(json['date'] as String),
    title: json['title'] as String,
    body: json['body'] as String? ?? '',
  );
}

/// Parses `news.json` (`{"items": [...]}`), newest first.
List<NewsItem> parseNews(String json) {
  final items = [
    for (final i in (jsonDecode(json) as Map<String, dynamic>)['items'] as List)
      NewsItem.fromJson(i as Map<String, dynamic>),
  ];
  return items..sort((a, b) => b.date.compareTo(a.date));
}

/// News lives in `news.json` next to the notes: bundled with the app, and
/// refreshed from [contentBaseUrl] so new items show without an app update.
class NewsRepository {
  NewsRepository(
    this._box, {
    required Future<String> Function(String asset) loadAsset,
    http.Client? client,
  }) : _loadAsset = loadAsset,
       _client = client ?? http.Client();

  static const _key = 'news.json';

  final Box _box;
  final Future<String> Function(String asset) _loadAsset;
  final http.Client _client;

  /// The last downloaded news, or the bundled copy.
  Future<List<NewsItem>> load() async {
    final stored = _box.get(_key) as String?;
    if (stored != null) return parseNews(stored);
    return parseNews(await _loadAsset('${bundledContentDir}news.json'));
  }

  /// Downloads the latest news and keeps it. Throws when offline or broken;
  /// the stored news is then left as it was.
  Future<List<NewsItem>> refresh() async {
    final res = await _client
        .get(Uri.parse('${contentBaseUrl}news.json'))
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw http.ClientException('${res.statusCode}');
    final json = utf8.decode(res.bodyBytes);
    final items = parseNews(json); // Only valid news is kept.
    await _box.put(_key, json);
    return items;
  }
}

/// Overridden in `main()`; without it there is no news.
final newsRepositoryProvider = Provider<NewsRepository?>((ref) => null);

/// The news, newest first. Shows what is on the device at once, then
/// refreshes in the background.
final newsProvider = AsyncNotifierProvider<NewsNotifier, List<NewsItem>>(
  NewsNotifier.new,
);

class NewsNotifier extends AsyncNotifier<List<NewsItem>> {
  @override
  Future<List<NewsItem>> build() async {
    final repo = ref.watch(newsRepositoryProvider);
    if (repo == null) return const [];
    final items = await repo.load().catchError((_) => <NewsItem>[]);
    // After build returns, so the fresh news replaces the stored news.
    unawaited(Future(refresh));
    return items;
  }

  /// Fetches the latest news; keeps the current news when offline.
  Future<void> refresh() async {
    final repo = ref.read(newsRepositoryProvider);
    if (repo == null) return;
    try {
      state = AsyncData(await repo.refresh());
    } catch (_) {}
  }
}

/// The newest item she has opened the news page after, to mark new items.
class NewsSeen {
  static const key = 'news_seen';

  static bool isNew(Box box, NewsItem item) {
    final seen = box.get(key) as String?;
    return seen == null || DateTime.parse(seen).isBefore(item.date);
  }

  static void markAll(Box box, List<NewsItem> items) {
    if (items.isEmpty) return;
    box.put(key, items.first.date.toIso8601String());
  }
}
