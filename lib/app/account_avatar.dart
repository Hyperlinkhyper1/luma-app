import 'dart:io';

import 'package:flutter/material.dart';

import '../theme/luma_theme.dart';

/// The user's profile picture in a purple ring, standing in for the Account
/// icon wherever the app links to the Account page. Falls back to a person
/// glyph inside the same ring when no picture is set or the file is gone.
class AccountAvatar extends StatelessWidget {
  const AccountAvatar({super.key, required this.path, this.size = 32});

  final String? path;
  final double size;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final file = path == null ? null : File(path!);
    final image = file != null && file.existsSync() ? FileImage(file) : null;
    final ring = size / 16;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(ring),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: luma.accent, width: ring),
      ),
      child: CircleAvatar(
        backgroundColor: luma.accentSubtle,
        backgroundImage: image,
        child: image != null
            ? null
            : Icon(Icons.person_rounded, color: luma.accent, size: size * 0.56),
      ),
    );
  }
}
