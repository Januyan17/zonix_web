import 'package:flutter/material.dart';

import 'package:zonixweb/core/theme/app_dimens.dart';
import 'package:zonixweb/core/theme/zonix_colors.dart';
import 'package:zonixweb/core/utils/date_format.dart';

String supportAgo(DateTime d) {
  final diff = DateTime.now().difference(d);
  if (diff.inSeconds < 60) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min';
  if (diff.inHours < 24) return '${diff.inHours} h';
  if (diff.inDays < 7) return '${diff.inDays} d';
  return formatShortDate(d);
}

String supportClock(DateTime d) {
  final hh = d.hour.toString().padLeft(2, '0');
  final mm = d.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}

String supportInitials(String name) {
  final words = name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return '?';
  return words.take(2).map((w) => w.characters.first).join().toUpperCase();
}

IconData supportPlatformIcon(String? platform) =>
    switch (platform?.toLowerCase()) {
      'android' => Icons.android_rounded,
      'ios' => Icons.phone_iphone_rounded,
      _ => Icons.devices_rounded,
    };

String? supportPlatformLabel(String? platform, String? appVersion) {
  final parts = [
    if (platform != null)
      switch (platform.toLowerCase()) {
        'android' => 'Android',
        'ios' => 'iOS',
        _ => 'Other',
      },
    if (appVersion != null) 'v$appVersion',
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

class SupportAvatar extends StatelessWidget {
  const SupportAvatar({super.key, required this.name, this.size = 44});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            ZonixColors.chartBlue.withValues(alpha: 0.18),
            ZonixColors.chartBlue.withValues(alpha: 0.08),
          ],
        ),
        borderRadius: BorderRadius.circular(AppDimens.radiusLarge),
      ),
      child: Text(
        supportInitials(name),
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: size * 0.34,
          color: ZonixColors.chartBlue,
        ),
      ),
    );
  }
}

class SupportMetaChip extends StatelessWidget {
  const SupportMetaChip({super.key, required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimens.spacing8,
        vertical: AppDimens.spacing4,
      ),
      decoration: BoxDecoration(
        color: ZonixColors.navy.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: AppDimens.iconXs, color: color),
          const SizedBox(width: AppDimens.spacing4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: AppDimens.fontCaption,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SupportLivePill extends StatelessWidget {
  const SupportLivePill({
    super.key,
    required this.live,
    this.offline = false,
    this.liveTooltip = 'New messages appear here automatically',
  });

  final bool live;
  final bool offline;
  final String liveTooltip;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (label, fg, bg, dot, tooltip) = live
        ? (
            'Live',
            ZonixColors.onEmeraldContainer,
            ZonixColors.emeraldContainer,
            ZonixColors.emerald,
            liveTooltip,
          )
        : (
            offline ? 'Offline' : 'Reconnecting…',
            scheme.onErrorContainer,
            scheme.errorContainer,
            scheme.error,
            offline
                ? 'No connection. Messages will refresh once you are back '
                      'online.'
                : 'Live updates were interrupted. Retrying automatically.',
          );
    return Tooltip(
      message: tooltip,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppDimens.spacing10,
          vertical: AppDimens.spacing4,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: dot,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: dot.withValues(alpha: 0.5), blurRadius: 6),
                ],
              ),
            ),
            const SizedBox(width: AppDimens.spacing6),
            Text(
              label,
              style: TextStyle(
                fontSize: AppDimens.fontCaption,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SupportOfflineBanner extends StatelessWidget {
  const SupportOfflineBanner({super.key, this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = scheme.onErrorContainer;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(AppDimens.radiusMedium),
      ),
      child: Row(
        children: [
          Icon(Icons.wifi_off_rounded, color: fg, size: AppDimens.iconXl),
          const SizedBox(width: AppDimens.spacing10),
          Expanded(
            child: Text(
              'You\'re offline. Support messages will refresh when the '
              'connection is back.',
              style: TextStyle(color: fg, fontWeight: FontWeight.w600),
            ),
          ),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

BoxDecoration supportPanelDecoration() => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(AppDimens.radiusCard),
  border: Border.all(color: ZonixColors.navy.withValues(alpha: 0.08)),
  boxShadow: [
    BoxShadow(
      color: ZonixColors.navy.withValues(alpha: 0.05),
      blurRadius: 12,
      offset: const Offset(0, 4),
    ),
  ],
);
