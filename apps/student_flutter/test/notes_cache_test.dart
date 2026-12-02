import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uksssc_prep/data/local/notes_cache.dart';
import 'package:uksssc_prep/data/models/content.dart';
import 'package:uksssc_prep/domain/notes_sync.dart';

import 'fakes.dart';

Note note(String id, int v, {String body = '# Body'}) => Note(
  id: id,
  streamId: 's',
  topicId: null,
  title: '[SYNTHETIC] $id',
  body: body,
  language: 'hi',
  version: v,
  publishedAt: DateTime.utc(2026),
  lastReviewedAt: DateTime.utc(2026),
  sourceTitle: 'Fixture',
  sourceLocator: 'p.1',
  isSynthetic: true,
);

void main() {
  sqfliteFfiInit();
  late NotesCache cache;
  setUp(() async => cache = await NotesCache.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath));

  test('stores and reads published note versions', () async {
    await cache.upsert(note('n1', 1));
    expect((await cache.get('n1'))!.title, '[SYNTHETIC] n1');
    expect(await cache.knownVersions(), {'n1': 1});
    await cache.upsert(note('n1', 2, body: 'v2'));
    expect((await cache.get('n1'))!.body, 'v2');
  });

  test('sync downloads changed versions and removes retracted notes with a notice', () async {
    await cache.upsert(note('n1', 1));
    await cache.upsert(note('n2', 1));
    final api = FakeContentApi()
      ..serverNotes = [note('n1', 2, body: 'updated')]
      ..removed = {'n2': ('RETRACTED', 'outdated fact')};
    final r = await syncNotes(api: api, cache: cache, streamIds: ['s']);
    expect([r.updated, r.removed], [1, 1]);
    expect((await cache.get('n1'))!.body, 'updated');
    expect(await cache.get('n2'), isNull);
    final rem = await cache.removals();
    expect(rem.single.reason, 'RETRACTED');
    expect(rem.single.retractedReason, 'outdated fact');
    expect(rem.single.title, '[SYNTHETIC] n2');
    expect(await cache.lastSync(), isNotNull);
    await cache.clearAll();
    expect(await cache.all(), isEmpty);
  });
}
