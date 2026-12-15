import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'api.dart';
import 'news_screen.dart';

/// Opens the editor: [item] null writes a new item.
void openNewsEditor(BuildContext context, Map<String, dynamic>? item) =>
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => NewsEditor(item: item)));

/// Writes or changes one news item, laid out as students read it: label,
/// title, text, then where things stand, what they need, a note and buttons.
class NewsEditor extends StatefulWidget {
  const NewsEditor({super.key, this.item});

  final Map<String, dynamic>? item;

  @override
  State<NewsEditor> createState() => _NewsEditorState();
}

class _LinkFields {
  _LinkFields([String label = '', String url = ''])
    : label = TextEditingController(text: label),
      url = TextEditingController(text: url);

  final TextEditingController label;
  final TextEditingController url;
}

class _NewsEditorState extends State<NewsEditor> {
  late final Map<String, dynamic> _n = widget.item ?? const {};
  late final _tag = _text('tag');
  late final _title = _text('title');
  late final _body = _text('body');
  late final _statusTitle = TextEditingController(
    text: _map('status')['title'] ?? '',
  );
  late final _statusDetail = TextEditingController(
    text: _map('status')['detail'] ?? '',
  );
  late final _needs = TextEditingController(
    text: [for (final x in _n['needs'] as List? ?? const []) '$x'].join('\n'),
  );
  late final _noticeTitle = TextEditingController(
    text: _map('notice')['title'] ?? '',
  );
  late final _noticeBody = TextEditingController(
    text: _map('notice')['body'] ?? '',
  );
  late final List<_LinkFields> _links = [
    for (final l in _n['links'] as List? ?? const [])
      _LinkFields('${(l as Map)['label'] ?? ''}', '${l['url'] ?? ''}'),
  ];
  late String _state = '${_map('status')['state'] ?? 'none'}';
  late DateTime _date = DateTime.tryParse('${_n['date']}') ?? DateTime.now();
  late bool _pinned = _n['pinned'] == true;
  bool _saving = false;

  bool get _isNew => widget.item == null;
  bool get _deleted => _n['deleted_at'] != null;

  TextEditingController _text(String key) =>
      TextEditingController(text: '${_n[key] ?? ''}');

  Map<String, dynamic> _map(String key) =>
      (_n[key] as Map?)?.cast<String, dynamic>() ?? const {};

  Map<String, Object?> _values() {
    String t(TextEditingController c) => c.text.trim();
    return {
      'tag': t(_tag),
      'title': t(_title),
      'body': t(_body),
      'date': DateFormat('yyyy-MM-dd').format(_date),
      'pinned': _pinned,
      'status': _state == 'none' || t(_statusTitle).isEmpty
          ? null
          : {
              'state': _state,
              'title': t(_statusTitle),
              'detail': t(_statusDetail),
            },
      'needs': [
        for (final l in _needs.text.split('\n'))
          if (l.trim().isNotEmpty) l.trim(),
      ],
      'notice': t(_noticeTitle).isEmpty
          ? null
          : {'title': t(_noticeTitle), 'body': t(_noticeBody)},
      'links': [
        for (final l in _links)
          if (t(l.label).isNotEmpty && t(l.url).isNotEmpty)
            {'label': t(l.label), 'url': _withScheme(t(l.url))},
      ],
    };
  }

  /// "t.me/x" works as a link only with https:// in front.
  String _withScheme(String url) =>
      RegExp(r'^[a-z]+:', caseSensitive: false).hasMatch(url)
      ? url
      : 'https://$url';

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      _say('Write a title first.');
      return;
    }
    setState(() => _saving = true);
    try {
      if (_isNew) {
        await db.from('news').insert({..._values(), 'source': 'admin'});
      } else {
        await updateNews(_n['id'] as String, _values());
      }
      if (!mounted) return;
      _say(
        _isNew
            ? 'Posted. Students see it next time they open the app.'
            : 'Saved.',
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _say('Failed: $e');
    }
  }

  Future<void> _deleteOrRestore() async {
    setState(() => _saving = true);
    try {
      final id = _n['id'] as String;
      await (_deleted ? restoreNews(id) : deleteNews(id));
      if (!mounted) return;
      _say(
        _deleted
            ? 'Restored. Students see it again.'
            : 'Deleted. Find it under Deleted to restore it.',
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _say('Failed: $e');
    }
  }

  void _say(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2024),
      lastDate: DateTime(2035),
    );
    if (d != null) setState(() => _date = d);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    const border = OutlineInputBorder(borderRadius: BorderRadius.zero);
    InputDecoration field(String label, {String? hint}) =>
        InputDecoration(labelText: label, hintText: hint, border: border);
    Widget heading(String text, [String? help]) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          if (help != null)
            Text(
              help,
              style: TextStyle(fontSize: 12.5, color: colors.onSurfaceVariant),
            ),
        ],
      ),
    );
    const gap = SizedBox(height: 12);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'New news' : 'Edit news'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            child: Text(_isNew ? 'Post' : 'Save'),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            if (_deleted)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: colors.error),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'Deleted: students do not see this. Restore it at the '
                      'bottom.',
                    ),
                  ),
                ),
              ),
            if (_n['source'] == 'telegram')
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'From Telegram. Your changes stay: the next fetch does not '
                  'overwrite them.',
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
              ),
            TextField(
              controller: _tag,
              decoration: field(
                'Label (optional)',
                hint: 'e.g. 2019 Mid-year registration',
              ),
            ),
            gap,
            TextField(
              controller: _title,
              maxLines: null,
              decoration: field('Title'),
            ),
            gap,
            TextField(
              controller: _body,
              minLines: 4,
              maxLines: null,
              decoration: field('Text'),
            ),
            gap,
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                shape: const RoundedRectangleBorder(),
                alignment: Alignment.centerLeft,
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: _pickDate,
              icon: const Icon(Icons.event_outlined),
              label: Text('Date: ${DateFormat('d MMM yyyy').format(_date)}'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Pin to the top'),
              subtitle: const Text('Shown above all other news'),
              value: _pinned,
              onChanged: (v) => setState(() => _pinned = v),
            ),
            heading(
              'Where things stand (optional)',
              'A coloured box, e.g. "Registration is open".',
            ),
            DropdownButtonFormField<String>(
              initialValue: _state,
              decoration: field('State'),
              items: const [
                DropdownMenuItem(value: 'none', child: Text('No box')),
                DropdownMenuItem(value: 'open', child: Text('Open')),
                DropdownMenuItem(value: 'soon', child: Text('Soon')),
                DropdownMenuItem(value: 'closed', child: Text('Closed')),
              ],
              onChanged: (v) => setState(() => _state = v ?? 'none'),
            ),
            if (_state != 'none') ...[
              gap,
              TextField(
                controller: _statusTitle,
                decoration: field('Headline', hint: 'Registration is open'),
              ),
              gap,
              TextField(
                controller: _statusDetail,
                maxLines: null,
                decoration: field('Detail (optional)'),
              ),
            ],
            heading('What you need (optional)', 'One item per line.'),
            TextField(
              controller: _needs,
              minLines: 2,
              maxLines: null,
              decoration: field('Checklist'),
            ),
            heading('Important note (optional)', 'e.g. who this is for.'),
            TextField(
              controller: _noticeTitle,
              decoration: field('Note title'),
            ),
            gap,
            TextField(
              controller: _noticeBody,
              maxLines: null,
              decoration: field('Note text'),
            ),
            heading('Buttons (optional)', 'Open a web page or Telegram.'),
            for (final (i, l) in _links.indexed) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        TextField(
                          controller: l.label,
                          decoration: field('Button text', hint: 'Register'),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: l.url,
                          keyboardType: TextInputType.url,
                          decoration: field('Address', hint: 'https://...'),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove',
                    onPressed: () => setState(() => _links.removeAt(i)),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              gap,
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _links.add(_LinkFields())),
                icon: const Icon(Icons.add),
                label: const Text('Add a button'),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: const RoundedRectangleBorder(),
              ),
              onPressed: _saving ? null : _save,
              child: Text(
                _saving
                    ? 'Saving'
                    : _isNew
                    ? 'Post'
                    : 'Save',
              ),
            ),
            if (!_isNew) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  shape: const RoundedRectangleBorder(),
                  foregroundColor: _deleted ? null : colors.error,
                  side: BorderSide(
                    color: _deleted ? colors.outline : colors.error,
                  ),
                ),
                onPressed: _saving ? null : _deleteOrRestore,
                child: Text(_deleted ? 'Restore' : 'Delete'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
