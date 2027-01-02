import 'models.dart';
import 'notes.dart';
import 'repository.dart';

/// Що треба зробити, щоб збереження огляду скасувати.
class VisitUndo {
  final EntityRef entity;
  final Map<String, String> restore;
  final String? noteId;

  /// Підгодівля, списана зі складу разом з оглядом.
  final String? moveId;
  const VisitUndo({required this.entity, required this.restore, this.noteId, this.moveId});
}

/// Записати огляд вулика: значення показників, нотатку й дату огляду (сьогодні, якщо її не вказали самі).
/// Один шлях для форми огляду й для обходу голосом. [feed] - списати підгодівлю, повертає id списання.
Future<VisitUndo> saveVisit(Repository repo, EntityRef entity, Map<String, String> values,
    {String elType = 'hive', String? note, Future<String?> Function()? feed}) async {
  final before = await repo.latestParameterValues(entity);
  for (final e in values.entries) {
    await repo.addParameterRecord(e.key, e.value, entity);
  }
  final moveId = await feed?.call();
  String? noteId;
  if (elType == 'hive') {
    if (note != null) noteId = await repo.addInspectionNote(entity, note);
    final visitId = await repo.baseParameterId(elType, 'visit_start');
    if (visitId != null && !values.containsKey(visitId)) await repo.markVisited(entity, elType: elType);
  }
  final after = await repo.latestParameterValues(entity);
  return VisitUndo(
    entity: entity,
    restore: {
      for (final k in after.keys)
        if (after[k] != before[k]) k: before[k] ?? '',
    },
    noteId: noteId,
    moveId: moveId,
  );
}

/// Скасувати огляд: попередні значення - новими записами (історія не стирається), нотатка видаляється.
/// Підгодівлю ([VisitUndo.moveId]) на склад повертає викликач: там може бути помилка для людини.
Future<void> undoVisit(Repository repo, VisitUndo u) async {
  for (final e in u.restore.entries) {
    await repo.addParameterRecord(e.key, e.value, u.entity);
  }
  final note = u.noteId;
  if (note != null) await repo.deleteHiveNote(note);
}
