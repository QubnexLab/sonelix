import 'package:material_ui/material_ui.dart';

import '../../data/data_barrel.dart';
import '../../localization/labels.dart';
import '../../theme/theme_barrel.dart';
import '../../widgets/widgets_barrel.dart';
import '../home/home_screen.dart';

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key, this.loadGroups, this.loadMood});

  final Future<ApiResult<List<MoodGroupDto>>> Function()? loadGroups;
  final Future<ApiResult<MoodPage>> Function(String)? loadMood;

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  late Future<ApiResult<List<MoodGroupDto>>> groups = _load();

  Future<ApiResult<List<MoodGroupDto>>> _load() =>
      (widget.loadGroups?.call() ?? YtmApiClient.instance.moods())
          .timeout(const Duration(seconds: 15));

  void _retry() => setState(() {
        groups = _load();
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              SpacingTokens.lg,
              SpacingTokens.md,
              SpacingTokens.lg,
              SpacingTokens.sm,
            ),
            child: SoneliScreenTitle(
              tr(context, 'mobile-explore'),
              subtitle: 'Browse moods and genres',
            ),
          ),
          Expanded(
            child: FutureBuilder<ApiResult<List<MoodGroupDto>>>(
              future: groups,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const SoneliLoadingState(label: 'Finding moods…');
                }
                final items = snapshot.data?.data;
                if (items == null) {
                  return SoneliErrorState(
                    title: 'Could not load Explore',
                    message: snapshot.data?.error,
                    onRetry: _retry,
                    retryLabel: tr(context, 'ui-try-again'),
                  );
                }
                final sections = <Widget>[];
                for (final group in items) {
                  final moods = group.moods
                      .where((m) => m.params.isNotEmpty && m.title.isNotEmpty)
                      .toList();
                  if (moods.isEmpty) continue;
                  sections.add(Padding(
                    padding: const EdgeInsets.only(bottom: SpacingTokens.xl),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (group.title.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: SpacingTokens.sm),
                            child: SoneliSectionHeader(
                              title: group.title,
                              padding: EdgeInsets.zero,
                            ),
                          ),
                        Wrap(
                          spacing: SpacingTokens.sm,
                          runSpacing: SpacingTokens.sm,
                          children: [
                            for (final mood in moods)
                              _MoodChip(
                                label: mood.title,
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => MoodScreen(
                                      title: mood.title,
                                      params: mood.params,
                                      loadMood: widget.loadMood,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ));
                }
                if (sections.isEmpty) {
                  return SoneliEmptyState(
                    icon: Icons.explore_off_rounded,
                    title: tr(context, 'mobile-explore-empty'),
                  );
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(
                    SpacingTokens.lg,
                    SpacingTokens.sm,
                    SpacingTokens.lg,
                    SpacingTokens.xl,
                  ),
                  children: sections,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _MoodChip extends StatelessWidget {
  const _MoodChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(RadiusTokens.lg),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: SpacingTokens.md + 2,
            vertical: SpacingTokens.sm + 2,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.graphic_eq_rounded, size: 16, color: scheme.primary),
                const SizedBox(width: SpacingTokens.sm),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TypographyTokens.labelLarge.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
