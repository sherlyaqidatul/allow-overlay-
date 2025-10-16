import 'package:flutter/material.dart';
import 'package:installed_apps/app_info.dart';

Widget buildAppIcon(AppInfo? appInfo, Color fallbackColor) {
  if (appInfo?.icon != null) {
    return CircleAvatar(
      radius: 24,
      backgroundImage: MemoryImage(appInfo!.icon!),
      backgroundColor: Colors.transparent,
    );
  } else {
    return CircleAvatar(
      radius: 24,
      backgroundColor: fallbackColor,
      child: const Icon(Icons.apps, color: Colors.white),
    );
  }
}

Widget buildDefaultIcon(Color color) {
  return Container(
    width: 50,
    height: 50,
    decoration: BoxDecoration(
      color: color.withAlpha((255 * 0.2).round()),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(Icons.apps, color: color, size: 28),
  );
}
