import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/user/search_history_prefs.dart';
import '../theme/app_card.dart';
import '../theme/app_colors.dart';

/// ودجت مشترك لعرض وإدارة شرائح سجل البحث الأخيرة
class SearchHistoryChips extends ConsumerWidget {
  const SearchHistoryChips({
    super.key,
    required this.scope,
    this.onSelect,
    this.onSelectQuery,
  });

  final SearchScope scope;
  final ValueChanged<String>? onSelect;
  final ValueChanged<String>? onSelectQuery;

  ValueChanged<String>? get _callback => onSelect ?? onSelectQuery;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(searchHistoryProvider(scope));
    if (history.isEmpty) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.history_rounded,
                    size: 16,
                    color: onSurface.withValues(alpha: 0.5),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'عمليات البحث الأخيرة',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: onSurface.withValues(alpha: 0.65),
                    ),
                  ),
                ],
              ),
              InkWell(
                onTap: () => ref.read(searchHistoryProvider(scope).notifier).clearAll(),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Text(
                    'مسح الكل',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: onSurface.withValues(alpha: 0.5),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final query in history)
                InkWell(
                  onTap: () => _callback?.call(query),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.only(right: 10, left: 4, top: 4, bottom: 4),
                    decoration: BoxDecoration(
                      color: isDark ? AppCard.surface(context) : AppColors.paper2,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppCard.border(context),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          query,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: onSurface.withValues(alpha: 0.85),
                          ),
                        ),
                        const SizedBox(width: 4),
                        InkWell(
                          onTap: () => ref.read(searchHistoryProvider(scope).notifier).removeQuery(query),
                          borderRadius: BorderRadius.circular(10),
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              Icons.close_rounded,
                              size: 13,
                              color: onSurface.withValues(alpha: 0.45),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
