import 'dart:io';

import 'package:supabase/supabase.dart';

import '../models/attachment.dart';
import '../models/discipline.dart';
import '../models/study_material.dart';

/// Дисципліни поточного користувача: таблиця disciplines (колонки id, owner, data).
abstract class DisciplinesRepository {
  Stream<List<Discipline>> watch(String uid);
  Future<List<Discipline>> getAll(String uid);
  Future<void> save(String uid, Discipline d); // створення і редагування (upsert)
  Future<void> delete(String uid, String id);
}

/// Матеріали поточного користувача: таблиця materials (колонки id, owner, data).
abstract class MaterialsRepository {
  Stream<List<StudyMaterial>> watch(String uid);
  Future<List<StudyMaterial>> getPage(String uid, {required int page, required int perPage});
  Future<void> save(String uid, StudyMaterial m);
  Future<void> delete(String uid, String id);
}

/// Файли матеріалів у хмарному сховищі.
abstract class FileStorageRepository {
  /// Завантажує локальний файл і повертає вкладення з [Attachment.url].
  Future<Attachment> upload(String uid, Attachment local);
  Future<void> delete(Attachment a);
}

const _bucket = 'attachments';

/// Спільна логіка таблиці Supabase: рядок {id, owner, data jsonb}, де data — JSON моделі.
class _Table<T> {
  _Table(this._db, this._name, this._from, this._to);
  final SupabaseClient _db;
  final String _name;
  final T Function(Map<String, dynamic>) _from;
  final Map<String, dynamic> Function(T) _to;

  List<T> _map(List<Map<String, dynamic>> rows) =>
      [for (final r in rows) _from({...(r['data'] as Map<String, dynamic>), 'id': r['id']})];

  Stream<List<T>> watch(String uid) =>
      _db.from(_name).stream(primaryKey: ['id']).eq('owner', uid).map(_map);

  Future<void> save(String uid, String id, T v) =>
      _db.from(_name).upsert({'id': id, 'owner': uid, 'data': _to(v)});

  Future<void> delete(String uid, String id) => _db.from(_name).delete().eq('id', id).eq('owner', uid);
}

class SupabaseDisciplinesRepository implements DisciplinesRepository {
  SupabaseDisciplinesRepository(this._db) : _t = _Table(_db, 'disciplines', Discipline.fromJson, (d) => d.toJson());
  final SupabaseClient _db;
  final _Table<Discipline> _t;

  @override
  Stream<List<Discipline>> watch(String uid) => _t.watch(uid);

  @override
  Future<List<Discipline>> getAll(String uid) async =>
      _t._map(await _db.from('disciplines').select().eq('owner', uid));

  @override
  Future<void> save(String uid, Discipline d) => _t.save(uid, d.id, d);

  @override
  Future<void> delete(String uid, String id) => _t.delete(uid, id);
}

class SupabaseMaterialsRepository implements MaterialsRepository {
  SupabaseMaterialsRepository(this._db) : _t = _Table(_db, 'materials', StudyMaterial.fromJson, (m) => m.toJson());
  final SupabaseClient _db;
  final _Table<StudyMaterial> _t;

  @override
  Stream<List<StudyMaterial>> watch(String uid) => _t.watch(uid);

  /// Пагінація через range (offset/limit у PostgREST).
  @override
  Future<List<StudyMaterial>> getPage(String uid, {required int page, required int perPage}) async => _t._map(
        await _db
            .from('materials')
            .select()
            .eq('owner', uid)
            .order('data->>createdAt', ascending: false)
            .range(page * perPage, (page + 1) * perPage - 1),
      );

  @override
  Future<void> save(String uid, StudyMaterial m) => _t.save(uid, m.id, m);

  @override
  Future<void> delete(String uid, String id) => _t.delete(uid, id);
}

class SupabaseFileStorageRepository implements FileStorageRepository {
  SupabaseFileStorageRepository(this._db);
  final SupabaseClient _db;

  @override
  Future<Attachment> upload(String uid, Attachment local) async {
    // Ключ лише з ASCII (час + розширення): кирилиця й пробіли в іменах Storage недопустимі.
    final key = '$uid/${DateTime.now().microsecondsSinceEpoch}${local.ext.isEmpty ? '' : '.${local.ext}'}';
    final bucket = _db.storage.from(_bucket);
    await bucket.upload(key, File(local.path));
    return Attachment(name: local.name, path: local.path, size: local.size, url: bucket.getPublicUrl(key));
  }

  @override
  Future<void> delete(Attachment a) async {
    final i = a.url?.indexOf('/$_bucket/');
    if (a.url == null || i == null || i < 0) return;
    await _db.storage.from(_bucket).remove([a.url!.substring(i + _bucket.length + 2)]);
  }
}
