import 'package:flutter/foundation.dart';

import '../models/attachment.dart';
import '../models/discipline.dart';
import '../models/study_material.dart';
import '../repositories/catalog_repositories.dart';

enum EditStatus { idle, saving, success, error }

/// Спільна основа менеджерів створення/редагування: статус, помилка, обгортка дії.
abstract class _EditProvider extends ChangeNotifier {
  EditStatus status = EditStatus.idle;
  String? error;

  bool get saving => status == EditStatus.saving;

  Future<bool> run(Future<void> Function() action) async {
    status = EditStatus.saving;
    error = null;
    notifyListeners();
    try {
      await action();
      status = EditStatus.success;
      return true;
    } catch (e) {
      debugPrint('Save error: $e');
      error = 'Не вдалося зберегти. Перевірте з’єднання та спробуйте ще раз.';
      status = EditStatus.error;
      return false;
    } finally {
      notifyListeners();
    }
  }
}

/// Створення і редагування матеріалу: завантажує нові файли у Storage, потім пише документ.
class MaterialEditProvider extends _EditProvider {
  MaterialEditProvider(this._materials, this._files, this._uid);

  final MaterialsRepository _materials;
  final FileStorageRepository _files;
  final String _uid;

  /// [previous] — стара версія при редагуванні: файли, яких більше нема, видаляються зі сховища.
  Future<bool> save(StudyMaterial m, {StudyMaterial? previous}) => run(() async {
        final uploaded = <Attachment>[];
        for (final a in m.attachments) {
          uploaded.add(a.url == null && !a.isAsset ? await _files.upload(_uid, a) : a);
        }
        final saved = StudyMaterial(
          id: m.id,
          title: m.title,
          kind: m.kind,
          disciplineId: m.disciplineId,
          content: m.content,
          createdAt: m.createdAt,
          attachments: uploaded,
        );
        await _materials.save(_uid, saved);
        final kept = {for (final a in uploaded) a.url};
        for (final old in previous?.attachments ?? const <Attachment>[]) {
          if (!kept.contains(old.url)) await _files.delete(old);
        }
      });
}

/// Створення і редагування дисципліни.
class DisciplineEditProvider extends _EditProvider {
  DisciplineEditProvider(this._repo, this._uid);

  final DisciplinesRepository _repo;
  final String _uid;

  Future<bool> save(Discipline d) => run(() => _repo.save(_uid, d));
}
