import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/attachment.dart';
import '../models/discipline.dart';
import '../models/study_material.dart';
import '../repositories/catalog_repositories.dart';

enum SortMode { newest, oldest, title }

/// Стан каталогу: дисципліни та матеріали, пошук, фільтри, сортування.
/// Дані синхронізуються з Supabase через репозиторії (потоки Realtime).
class CatalogProvider extends ChangeNotifier {
  CatalogProvider(this._disciplines, this._materials, this._files);

  final DisciplinesRepository _disciplines;
  final MaterialsRepository _materials;
  final FileStorageRepository _files;

  String? _uid;
  StreamSubscription<List<Discipline>>? _dSub;
  StreamSubscription<List<StudyMaterial>>? _mSub;
  String? error;

  bool loading = true;
  List<Discipline> disciplines = [];
  List<StudyMaterial> materials = [];
  String query = '';
  MaterialKind? kindFilter;
  String? disciplineFilter;
  SortMode sort = SortMode.newest;

  /// Привʼязує каталог до користувача: підписується на його колекції (null — вихід).
  void bindUser(String? uid) {
    if (uid == _uid) return;
    _uid = uid;
    _dSub?.cancel();
    _mSub?.cancel();
    disciplines = [];
    materials = [];
    error = null;
    loading = uid != null;
    if (uid != null) {
      _dSub = _disciplines.watch(uid).listen((v) {
        disciplines = v;
        _loaded();
      }, onError: _onError);
      _mSub = _materials.watch(uid).listen((v) {
        materials = v;
        _loaded();
      }, onError: _onError);
    }
    // Викликається з ProxyProvider.update під час build — сповіщаємо після кадру.
    scheduleMicrotask(notifyListeners);
  }

  void _loaded() {
    loading = false;
    notifyListeners();
  }

  void _onError(Object e) {
    debugPrint('Supabase error: $e');
    error = 'Не вдалося синхронізувати дані. Перевірте з’єднання.';
    loading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _dSub?.cancel();
    _mSub?.cancel();
    super.dispose();
  }

  // ---------- Вибірки ----------

  Discipline? disciplineById(String id) {
    for (final d in disciplines) {
      if (d.id == id) return d;
    }
    return null;
  }

  StudyMaterial? materialById(String id) {
    for (final m in materials) {
      if (m.id == id) return m;
    }
    return null;
  }

  List<StudyMaterial> materialsOf(String disciplineId) =>
      materials.where((m) => m.disciplineId == disciplineId).toList();

  List<StudyMaterial> get recent => (List.of(materials)..sort(_byNewest)).take(3).toList();

  /// Матеріали після пошуку, фільтрації за типом/дисципліною та сортування.
  List<StudyMaterial> get visibleMaterials {
    final q = query.trim().toLowerCase();
    final list = materials.where((m) {
      if (kindFilter != null && m.kind != kindFilter) return false;
      if (disciplineFilter != null && m.disciplineId != disciplineFilter) return false;
      return q.isEmpty || m.title.toLowerCase().contains(q);
    }).toList();
    switch (sort) {
      case SortMode.newest:
        list.sort(_byNewest);
      case SortMode.oldest:
        list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      case SortMode.title:
        list.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    }
    return list;
  }

  static int _byNewest(StudyMaterial a, StudyMaterial b) => b.createdAt.compareTo(a.createdAt);

  // ---------- Фільтри ----------

  void setQuery(String v) {
    query = v;
    notifyListeners();
  }

  void setKindFilter(MaterialKind? v) {
    kindFilter = v;
    notifyListeners();
  }

  void setDisciplineFilter(String? v) {
    disciplineFilter = v;
    notifyListeners();
  }

  void setSort(SortMode v) {
    sort = v;
    notifyListeners();
  }

  // ---------- CRUD: дисципліни ----------
  Future<void> saveDiscipline(Discipline d) => _disciplines.save(_uid!, d);

  /// Видаляє дисципліну разом з її матеріалами (і файлами у сховищі).
  Future<void> deleteDiscipline(String id) async {
    if (disciplineFilter == id) disciplineFilter = null;
    for (final m in materialsOf(id)) {
      await deleteMaterial(m.id);
    }
    await _disciplines.delete(_uid!, id);
  }

  // ---------- CRUD: матеріали ----------
  Future<void> saveMaterial(StudyMaterial m) => _materials.save(_uid!, m);

  Future<void> deleteMaterial(String id) async {
    final m = materialById(id);
    for (final a in m?.attachments ?? const <Attachment>[]) {
      await _files.delete(a);
    }
    await _materials.delete(_uid!, id);
  }

  static String newId() => DateTime.now().microsecondsSinceEpoch.toString();
}
