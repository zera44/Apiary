import 'package:apiary/logic/app_part.dart';

/// У якій частині застосунку урок [title] («Навчання» показує лише уроки своєї частини).
AppPart partOfLesson(String title) => switch (title) {
      'Склад' => AppPart.stock,
      'Фінанси' || 'Статистика' => AppPart.fin,
      _ => AppPart.rounds,
    };
