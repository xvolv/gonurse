import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;

import '../../config.dart';

/// One news item, a row of the `news` table in Supabase (or of the bundled
/// `news.json`). Only [id], [date] and [title] are required; the other parts
/// show when present.
class NewsItem {
  final String id;
  final DateTime date;

  /// A short label above the title, e.g. `2019 MID-YEAR REGISTRATION`.
  final String tag;
  final String title;
  final String body;

  /// A picture shown at the top, as a path inside the content folder,
  /// e.g. `news/exit-exam-registration.png`. The bundled copy is used when
  /// there is one; otherwise it is loaded from the content repo.
  final String image;

  /// Where things stand, e.g. "Registration is closed".
  final NewsStatus? status;

  /// "What you need": a short checklist.
  final List<String> needs;

  /// An important note, e.g. who this is for.
  final NewsNotice? notice;

  /// Buttons that open a web page or Telegram.
  final List<NewsLink> links;

  /// Set by the admin: shown above the rest.
  final bool pinned;

  const NewsItem({
    required this.id,
    required this.date,
    required this.title,
    this.tag = '',
    this.body = '',
    this.image = '',
    this.status,
    this.needs = const [],
    this.notice,
    this.links = const [],
    this.pinned = false,
  });

  factory NewsItem.fromJson(Map<String, dynamic> json) => NewsItem(
    id: json['id'] as String,
    date: DateTime.parse(json['date'] as String),
    tag: json['tag'] as String? ?? '',
    title: json['title'] as String,
    body: json['body'] as String? ?? '',
    image: json['image'] as String? ?? '',
    status: json['status'] == null
        ? null
        : NewsStatus.fromJson(json['status'] as Map<String, dynamic>),
    needs: [for (final n in json['needs'] as List? ?? const []) n as String],
    notice: json['notice'] == null
        ? null
        : NewsNotice.fromJson(json['notice'] as Map<String, dynamic>),
    links: [
      for (final l in json['links'] as List? ?? const [])
        NewsLink.fromJson(l as Map<String, dynamic>),
      // Links without an address are left out.
    ].where((l) => l.url.isNotEmpty).toList(),
    pinned: json['pinned'] as bool? ?? false,
  );
}

class NewsStatus {
  /// `open`, `closed` or `soon`: sets the colour and the badge.
  final String state;
  final String title;
  final String detail;

  const NewsStatus({
    required this.state,
    required this.title,
    this.detail = '',
  });

  factory NewsStatus.fromJson(Map<String, dynamic> json) => NewsStatus(
    state: json['state'] as String? ?? 'open',
    title: json['title'] as String,
    detail: json['detail'] as String? ?? '',
  );

  bool get isClosed => state == 'closed';
  bool get isOpen => state == 'open';

  String get badge => switch (state) {
    'closed' => 'CLOSED',
    'soon' => 'SOON',
    _ => 'OPEN',
  };
}

class NewsNotice {
  final String title;
  final String body;

  const NewsNotice({required this.title, this.body = ''});

  factory NewsNotice.fromJson(Map<String, dynamic> json) => NewsNotice(
    title: json['title'] as String,
    body: json['body'] as String? ?? '',
  );
}

class NewsLink {
  final String label;
  final String url;

  const NewsLink({required this.label, required this.url});

  factory NewsLink.fromJson(Map<String, dynamic> json) => NewsLink(
    label: json['label'] as String,
    url: json['url'] as String? ?? '',
  );
}

/// Parses `news.json` (`{"items": [...]}`): pinned first, then newest first.
List<NewsItem> parseNews(String json) {
  final items = [
    for (final i in (jsonDecode(json) as Map<String, dynamic>)['items'] as List)
      NewsItem.fromJson(i as Map<String, dynamic>),
  ];
  return items..sort(
    (a, b) =>
        a.pinned != b.pinned ? (a.pinned ? -1 : 1) : b.date.compareTo(a.date),
  );
}

/// News lives in the `news` table in Supabase, written in the admin app and
/// filled from Telegram. A copy is bundled for the first launch offline; the
/// last download is kept, so news shows offline too.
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

  /// The newest items students get; older ones stay in the admin app.
  static const shown = 30;

  /// Downloads the latest news and keeps it. Throws when offline or broken;
  /// the stored news is then left as it was.
  Future<List<NewsItem>> refresh() async {
    final res = await _client
        .get(
          Uri.parse(
            '$supabaseUrl/rest/v1/news?select=id,date,tag,title,body,image,'
            'status,needs,notice,links,pinned'
            '&order=pinned.desc,date.desc&limit=$shown',
          ),
          headers: const {'apikey': supabaseKey},
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw http.ClientException('${res.statusCode}');
    final json = jsonEncode({'items': jsonDecode(utf8.decode(res.bodyBytes))});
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
