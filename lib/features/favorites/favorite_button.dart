import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import 'favorites_providers.dart';

/// زر موحّد لإضافة/إزالة أي عنصر (آية، سورة، حديث الدرر، حديث محلي، تفسير)
/// إلى المفضلة الشاملة مع حفظه داخل مجلده الافتراضي فوراً (ويتيح نقله لأي
/// مجلد مخصّص من شاشة المفضلة).
class FavoriteToggleButton extends ConsumerWidget {
  const FavoriteToggleButton({
    super.key,
    required this.itemType,
    required this.itemKey,
    required this.title,
    required this.bodyText,
    this.sourceMeta,
    this.refId,
    this.refSubId,
    this.iconSize = 20,
    this.activeColor,
    this.inactiveColor,
    this.compact = false,
  });

  final String itemType;
  final String itemKey;
  final String title;
  final String bodyText;
  final String? sourceMeta;
  final int? refId;
  final int? refSubId;
  final double iconSize;
  final Color? activeColor;
  final Color? inactiveColor;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isFav =
        ref
            .watch(isFavoriteProvider((itemType: itemType, itemKey: itemKey)))
            .value ??
        false;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final color = isFav
        ? (activeColor ?? AppColors.goldDeep)
        : (inactiveColor ?? onSurface.withValues(alpha: 0.65));

    Future<void> onTap() async {
      HapticFeedback.lightImpact();
      final repo = ref.read(favoritesRepositoryProvider);
      final added = await repo.toggleFavorite(
        itemType: itemType,
        itemKey: itemKey,
        title: title,
        bodyText: bodyText,
        sourceMeta: sourceMeta,
        refId: refId,
        refSubId: refSubId,
      );
      ref.read(favoritesVersionProvider.notifier).bump();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          content: Text(
            added
                ? 'أُضيف إلى المفضلة (${FavoriteItemTypes.labelFor(itemType)})'
                : 'أُزيل من المفضلة',
          ),
        ),
      );
    }

    if (compact) {
      return IconButton(
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
        padding: EdgeInsets.zero,
        tooltip: isFav ? 'إزالة من المفضلة' : 'إضافة إلى المفضلة',
        onPressed: onTap,
        icon: Icon(
          isFav ? Icons.bookmark_added_rounded : Icons.bookmark_add_outlined,
          size: iconSize,
          color: color,
        ),
      );
    }

    return IconButton(
      tooltip: isFav ? 'إزالة من المفضلة' : 'إضافة إلى المفضلة',
      onPressed: onTap,
      icon: Icon(
        isFav ? Icons.bookmark_added_rounded : Icons.bookmark_add_outlined,
        size: iconSize,
        color: color,
      ),
    );
  }
}
