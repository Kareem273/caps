import 'package:flutter/material.dart';

class CourtSport {
  final String apiValue;
  final String label;
  final String arabicLabel;
  final String subtitleEn;
  final String subtitleAr;
  final IconData icon;

  const CourtSport({
    required this.apiValue,
    required this.label,
    required this.arabicLabel,
    required this.subtitleEn,
    required this.subtitleAr,
    required this.icon,
  });

  static const football = CourtSport(
    apiValue: 'Football',
    label: 'Football',
    arabicLabel: 'كرة قدم',
    subtitleEn: '5v5 and 7v7 pitches',
    subtitleAr: 'ملاعب 5v5 و 7v7',
    icon: Icons.sports_soccer_rounded,
  );

  static const handball = CourtSport(
    apiValue: 'Handball',
    label: 'Handball',
    arabicLabel: 'كرة يد',
    subtitleEn: 'Indoor & turf courts',
    subtitleAr: 'ملاعب كرة يد',
    icon: Icons.sports_handball_rounded,
  );

  static const volleyball = CourtSport(
    apiValue: 'Volleyball',
    label: 'Volleyball',
    arabicLabel: 'كرة طائرة',
    subtitleEn: 'Net & sand courts',
    subtitleAr: 'ملاعب كرة طائرة',
    icon: Icons.sports_volleyball_rounded,
  );

  static const padel = CourtSport(
    apiValue: 'Padel',
    label: 'Padel',
    arabicLabel: 'بادل',
    subtitleEn: 'Glass cage courts',
    subtitleAr: 'ملاعب بادل',
    icon: Icons.sports_tennis_rounded,
  );

  static const multipurpose = CourtSport(
    apiValue: 'Multipurpose',
    label: 'Multipurpose',
    arabicLabel: 'متعدد الاستخدام',
    subtitleEn: 'Multi-sport courts',
    subtitleAr: 'ملاعب متعددة الألعاب',
    icon: Icons.grid_view_rounded,
  );

  static const values = [football, handball, volleyball, padel, multipurpose];

  static CourtSport fromApiValue(String? value) {
    final val = (value ?? '').trim().toLowerCase();
    if (val == 'handball' || val == 'basketball') return handball;
    if (val == 'volleyball') return volleyball;
    if (val == 'multipurpose' || val == 'multi' || val == 'multi-purpose') return multipurpose;
    if (val == 'padel' || val == 'tabletennis' || val == 'table tennis') return padel;
    return football;
  }
}
