import 'dart:convert';
import 'package:flutter/services.dart';

class ScienceSubject {
  ScienceSubject.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      label = json['label'] as String,
      color = int.parse(
        (json['color'] as String).replaceFirst('#', 'ff'),
        radix: 16,
      ),
      x = (json['x'] as num).toDouble() / 100,
      y = (json['y'] as num).toDouble() / 100;
  final String id, label;
  final int color;
  final double x, y;
}

class ScienceActivity {
  ScienceActivity.fromJson(this.data);
  final Map<String, dynamic> data;
  String get id => data['id'] as String;
  String get title => data['title'] as String;
  String get subject => data['subject'] as String;
  String text(String key) => data[key] as String;
  int number(String key) => data[key] as int;
  List<String> strings(String key) => (data[key] as List).cast<String>();
  List<Map<String, dynamic>> records(String key) =>
      (data[key] as List).cast<Map<String, dynamic>>();
}

class ScienceCatalog {
  ScienceCatalog.fromJson(Map<String, dynamic> json)
    : subjects = (json['subjects'] as List)
          .map((s) => ScienceSubject.fromJson(s as Map<String, dynamic>))
          .toList(),
      activities = (json['activities'] as List)
          .map((a) => ScienceActivity.fromJson(a as Map<String, dynamic>))
          .toList();
  final List<ScienceSubject> subjects;
  final List<ScienceActivity> activities;
  static Future<ScienceCatalog> load() async => ScienceCatalog.fromJson(
    jsonDecode(await rootBundle.loadString('assets/science.json'))
        as Map<String, dynamic>,
  );

  List<ScienceActivity> filter({
    String query = '',
    String? subject,
    int? age,
    String? setting,
    int? maxMinutes,
    String? adult,
  }) {
    final terms = query
        .toLowerCase()
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty);
    return activities.where((a) {
      final searchable =
          '${a.title} ${a.text('question')} ${a.records('materials').map((m) => m['name']).join(' ')} ${a.strings('concepts').join(' ')}'
              .toLowerCase();
      return terms.every(searchable.contains) &&
          (subject == null || a.subject == subject) &&
          (age == null ||
              age >= a.number('ageMin') && age <= a.number('ageMax')) &&
          (setting == null ||
              a.text('setting') == setting ||
              a.text('setting') == 'either') &&
          (maxMinutes == null || a.number('activeMinutes') <= maxMinutes) &&
          (adult == null || a.text('adult') == adult);
    }).toList();
  }

  List<ScienceActivity> related(ScienceActivity activity) {
    final matches = activities
        .where(
          (a) =>
              a.id != activity.id &&
              a.strings('concepts').any(activity.strings('concepts').contains),
        )
        .toList();
    int score(ScienceActivity a) => a
        .strings('concepts')
        .where(activity.strings('concepts').contains)
        .length;
    matches.sort((a, b) {
      final diff = score(b).compareTo(score(a));
      return diff == 0 ? a.title.compareTo(b.title) : diff;
    });
    return matches.take(5).toList();
  }
}
