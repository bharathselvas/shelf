import 'dart:io';

import 'package:flutter/material.dart';

import '../images/disk_cached_image.dart';

/// The reader's avatar, iOS Contacts style: their photo (picked from the
/// gallery and kept on device, or an older web address) when one loads,
/// otherwise their initials on a soft grey gradient.
///
/// The photo is disk-cached, so it survives a restart offline. Until it has
/// actually arrived — and if it never does (offline, a dead link) — the
/// initials are shown. Previously a set-but-unreachable URL rendered an empty
/// circle, because initials only appeared when there was no URL at all.
class ShelfAvatar extends StatelessWidget {
  const ShelfAvatar({
    super.key,
    required this.name,
    required this.avatarUrl,
    required this.radius,
  });

  final String name;
  final String avatarUrl;
  final double radius;

  /// Up to two initials: first and last word. `?` for an empty name.
  static String initialsOf(String name) {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    if (words.isEmpty) return '?';
    if (words.length == 1) return words.first.characters.first.toUpperCase();
    return (words.first.characters.first + words.last.characters.first)
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final size = radius * 2;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final initials = DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [Color(0xFF8E8E93), Color(0xFF636366)]
              : const [Color(0xFFA5A5AA), Color(0xFF85858B)],
        ),
      ),
      child: Center(
        child: Text(
          initialsOf(name),
          maxLines: 1,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            color: Colors.white,
            fontSize: radius * 0.8,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );

    return SizedBox.square(
      dimension: size,
      child: ClipOval(
        child: avatarUrl.isEmpty
            ? initials
            : Image(
                image: ResizeImage.resizeIfNeeded(
                  (size * MediaQuery.devicePixelRatioOf(context)).round(),
                  null,
                  avatarUrl.startsWith('file:')
                      ? FileImage(File(Uri.parse(avatarUrl).toFilePath()))
                      : DiskCachedImage(avatarUrl) as ImageProvider,
                ),
                fit: BoxFit.cover,
                width: size,
                height: size,
                errorBuilder: (_, _, _) => initials,
                frameBuilder: (_, child, frame, sync) =>
                    sync || frame != null ? child : initials,
              ),
      ),
    );
  }
}
