import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/user_model.dart';
import '../providers/borrowing_provider.dart';

class StudentNotificationBell extends StatelessWidget {
  const StudentNotificationBell({
    super.key,
    required this.profile,
    required this.onPressed,
  });

  final UserModel profile;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => StreamBuilder<int>(
    key: ValueKey('unread-${profile.uid}'),
    stream: context.read<BorrowingProvider>().unreadCount(profile.uid),
    builder: (context, snapshot) => IconButton(
      tooltip: snapshot.hasError
          ? 'Notifications unavailable'
          : snapshot.data == null || snapshot.data == 0
          ? 'Notifications'
          : '${snapshot.data} unread notifications',
      onPressed: onPressed,
      style: IconButton.styleFrom(
        foregroundColor: Theme.of(context).colorScheme.primary,
      ),
      icon: Badge(
        isLabelVisible: !snapshot.hasError && (snapshot.data ?? 0) > 0,
        label: Text('${snapshot.data ?? 0}'),
        child: Icon(
          Icons.notifications_none_rounded,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    ),
  );
}
