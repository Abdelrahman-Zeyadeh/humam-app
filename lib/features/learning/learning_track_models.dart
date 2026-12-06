import 'package:flutter/material.dart';

/// نموذج بيانات درس واحد في المسار التعليمي (3-5 دقائق يومياً)
class LearningLesson {
  final int dayNumber;
  final String title;
  final String subtitle;
  final String mainContent;
  final String practicalTakeaway;
  final String? proofOrReference;

  const LearningLesson({
    required this.dayNumber,
    required this.title,
    required this.subtitle,
    required this.mainContent,
    required this.practicalTakeaway,
    this.proofOrReference,
  });
}

/// نموذج مسار التعلم القصير
class LearningTrack {
  final String id;
  final String title;
  final String description;
  final int totalDays;
  final IconData icon;
  final Color color;
  final List<LearningLesson> lessons;

  const LearningTrack({
    required this.id,
    required this.title,
    required this.description,
    required this.totalDays,
    required this.icon,
    required this.color,
    required this.lessons,
  });
}
