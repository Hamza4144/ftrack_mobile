import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';
import '../theme/app_theme.dart';

class RiderAvatar extends StatelessWidget {
  const RiderAvatar({super.key, this.radius = 20, this.ringColor});

  final double radius;
  final Color? ringColor;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final preview = auth.avatarPreview;
    final url = auth.rider?.photoUrl;
    final fallback = ColoredBox(
      color: AppTheme.brandSoft,
      child: Center(
        child: Text(
          _initials(auth.rider?.name ?? ''),
          style: TextStyle(
            color: AppTheme.brand,
            fontWeight: FontWeight.w800,
            fontSize: radius * 0.72,
          ),
        ),
      ),
    );

    final Widget photo;
    if (preview != null) {
      photo = Image.memory(preview, fit: BoxFit.cover, gaplessPlayback: true);
    } else if (url != null && url.isNotEmpty) {
      photo = Image.network(
        url,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback,
      );
    } else {
      photo = fallback;
    }

    final avatar = ClipOval(
      child: SizedBox(width: radius * 2, height: radius * 2, child: photo),
    );

    final ring = ringColor;
    if (ring == null) {
      return avatar;
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: ring, width: 2),
      ),
      child: Padding(padding: const EdgeInsets.all(2), child: avatar),
    );
  }
}

String _initials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .toList();
  if (parts.isEmpty) {
    return 'R';
  }
  String letter(String word) => word[0].toUpperCase();
  if (parts.length == 1) {
    return letter(parts.first);
  }
  return '${letter(parts.first)}${letter(parts.last)}';
}
