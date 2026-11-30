import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:study_materials_catalog/core/models/attachment.dart';
import 'package:study_materials_catalog/core/models/discipline.dart';
import 'package:study_materials_catalog/core/models/study_material.dart';
import 'package:study_materials_catalog/core/repositories/catalog_repositories.dart';
import 'package:study_materials_catalog/core/state/catalog_provider.dart';
import 'package:study_materials_catalog/core/state/edit_providers.dart';

/// Репозиторії в памʼяті замість Supabase.
class _Mem<T> {
  final items = <String, T>{};
  final _c = StreamController<List<T>>.broadcast();
  Stream<List<T>> get stream async* {
    yield items.values.toList();
    yield* _c.stream;
  }

  void put(String id, T v) {
    items[id] = v;
    _c.add(items.values.toList());
  }

  void remove(String id) {
    items.remove(id);
    _c.add(items.values.toList());
  }
}

class _Disciplines extends _Mem<Discipline> implements DisciplinesRepository {
  @override
  Stream<List<Discipline>> watch(String uid) => stream;
  @override
  Future<List<Discipline>> getAll(String uid) async => items.values.toList();
  @override
  Future<void> save(String uid, Discipline d) async => put(d.id, d);
  @override
  Future<void> delete(String uid, String id) async => remove(id);
}

class _Materials extends _Mem<StudyMaterial> implements MaterialsRepository {
  @override
  Stream<List<StudyMaterial>> watch(String uid) => stream;
  @override
  Future<List<StudyMaterial>> getPage(String uid, {required int page, required int perPage}) async =>
      items.values.skip(page * perPage).take(perPage).toList();
  @override
  Future<void> save(String uid, StudyMaterial m) async => put(m.id, m);
  @override
  Future<void> delete(String uid, String id) async => remove(id);
}

class _Files implements FileStorageRepository {
  final deleted = <String>[];
  @override
  Future<Attachment> upload(String uid, Attachment l) async =>
      Attachment(name: l.name, path: l.path, size: l.size, url: 'https://x/${l.name}');
  @override
  Future<void> delete(Attachment a) async => deleted.add(a.name);
}

const _d1 = Discipline(id: 'd1', title: 'КП', teacher: 'Т', semester: 5, color: 1);

StudyMaterial _m(String id, String title, {MaterialKind kind = MaterialKind.note, List<Attachment> files = const []}) =>
    StudyMaterial(
        id: id,
        title: title,
        kind: kind,
        disciplineId: 'd1',
        content: 'c',
        createdAt: DateTime(2026, 1, int.parse(id.substring(1))),
        attachments: files);

Future<(CatalogProvider, _Disciplines, _Materials, _Files)> _open() async {
  final d = _Disciplines()..put('d1', _d1);
  final m = _Materials()
    ..put('m1', _m('m1', 'Provider'))
    ..put('m2', _m('m2', 'SQL', kind: MaterialKind.link));
  final f = _Files();
  final p = CatalogProvider(d, m, f)..bindUser('u1');
  await pumpEventQueue();
  return (p, d, m, f);
}

void main() {
  test('після bindUser дані приходять зі сховища', () async {
    final p = (await _open()).$1;
    expect(p.loading, isFalse);
    expect(p.disciplines, hasLength(1));
    expect(p.materials, hasLength(2));
  });

  test('збереження і видалення матеріалу відображаються у стані', () async {
    final (p, _, _, f) = await _open();
    await p.saveMaterial(_m('m3', 'Новий'));
    await pumpEventQueue();
    expect(p.materialById('m3')?.title, 'Новий');

    await p.saveMaterial(_m('m4', 'З файлом', kind: MaterialKind.pdf, files: const [Attachment(name: 'a.pdf', path: 'p', url: 'https://x/a.pdf')]));
    await p.deleteMaterial('m4');
    await pumpEventQueue();
    expect(p.materialById('m4'), isNull);
    expect(f.deleted, ['a.pdf']); // файл видалено зі Storage разом із записом
  });

  test('видалення дисципліни видаляє її матеріали', () async {
    final p = (await _open()).$1;
    await p.deleteDiscipline('d1');
    await pumpEventQueue();
    expect(p.materialsOf('d1'), isEmpty);
    expect(p.disciplineById('d1'), isNull);
  });

  test('MaterialEditProvider вантажить нові файли і чистить видалені', () async {
    final (_, _, m, f) = await _open();
    final editor = MaterialEditProvider(m, f, 'u1');
    final old = _m('m5', 'Старий', kind: MaterialKind.pdf, files: const [Attachment(name: 'old.pdf', path: 'p', url: 'https://x/old.pdf')]);
    final ok = await editor.save(
        _m('m5', 'Новий', kind: MaterialKind.pdf, files: const [Attachment(name: 'new.pdf', path: '/tmp/new.pdf')]),
        previous: old);
    expect(ok, isTrue);
    expect(editor.status, EditStatus.success);
    expect(m.items['m5']!.attachments.single.url, 'https://x/new.pdf');
    expect(f.deleted, ['old.pdf']);
  });

  test('вкладення зберігаються, а старі дані без вкладень читаються', () {
    final m = StudyMaterial.fromJson(
        _m('m1', 't', kind: MaterialKind.pdf, files: const [Attachment(name: 'x.pdf', path: '/p/x.pdf', size: 5, url: 'https://x')]).toJson());
    expect(m.attachments.single.url, 'https://x');
    final old = Map<String, dynamic>.from(m.toJson())..remove('attachments');
    expect(StudyMaterial.fromJson(old).attachments, isEmpty);
  });

  test('пошук, фільтр і сортування', () async {
    final p = (await _open()).$1;
    p.setQuery('sql');
    expect(p.visibleMaterials.map((m) => m.id), ['m2']);
    p.setQuery('');
    p.setKindFilter(MaterialKind.link);
    expect(p.visibleMaterials.every((m) => m.kind == MaterialKind.link), isTrue);
    p.setKindFilter(null);
    p.setSort(SortMode.title);
    final titles = p.visibleMaterials.map((m) => m.title.toLowerCase()).toList();
    expect(titles, [...titles]..sort());
  });
}
