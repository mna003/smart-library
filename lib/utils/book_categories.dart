import 'package:flutter/material.dart';

class BookCategory {
  const BookCategory(this.name, this.icon, this.color);
  final String name;
  final IconData icon;
  final Color color;
}

abstract final class BookCategories {
  static const all = [
    BookCategory('Computer Science', Icons.computer_rounded, Color(0xFF2563EB)),
    BookCategory('Engineering', Icons.engineering_rounded, Color(0xFFEA580C)),
    BookCategory('Mathematics', Icons.functions_rounded, Color(0xFF7C3AED)),
    BookCategory('Physics', Icons.science_rounded, Color(0xFF0891B2)),
    BookCategory('Chemistry', Icons.biotech_rounded, Color(0xFF16A34A)),
    BookCategory('Biology', Icons.eco_rounded, Color(0xFF15803D)),
    BookCategory(
      'Business and Management',
      Icons.business_center_rounded,
      Color(0xFFCA8A04),
    ),
    BookCategory('Economics', Icons.account_balance_rounded, Color(0xFF4F46E5)),
    BookCategory(
      'English and Literature',
      Icons.menu_book_rounded,
      Color(0xFFDB2777),
    ),
    BookCategory('History', Icons.history_edu_rounded, Color(0xFF92400E)),
    BookCategory('Social Sciences', Icons.groups_rounded, Color(0xFF0F766E)),
    BookCategory('Islamic Studies', Icons.mosque_rounded, Color(0xFF047857)),
    BookCategory('General Knowledge', Icons.public_rounded, Color(0xFF475569)),
    BookCategory('Other', Icons.auto_stories_rounded, Color(0xFF64748B)),
  ];
  static BookCategory forName(String name) => all.firstWhere(
    (category) => category.name == name,
    orElse: () => all.last,
  );

  static Color colorFor(BuildContext context, String name) {
    final color = forName(name).color;
    return Theme.of(context).brightness == Brightness.dark
        ? Color.lerp(color, Colors.white, .32)!
        : color;
  }
}
