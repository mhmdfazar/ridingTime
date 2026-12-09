import 'package:material_ui/material_ui.dart';

import '../controllers/navigation_controller.dart';
import '../core/theme/app_theme.dart';
import '../models/waypoint.dart';
import '../widgets/common/floating_glass_navbar.dart';
import '../widgets/common/glow_button.dart';
import '../widgets/common/top_toast.dart';

/// Halaman Pencarian Destinasi & Rute A* untuk menemukan lokasi kota,
/// menyaring kepadatan lalu lintas, menyimpan tujuan favorit, atau membuka Graf U -> O.
class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.controller,
  });

  final NavigationController controller;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final TextEditingController _textController;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(
      text: widget.controller.searchQuery,
    );
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final ctrl = widget.controller;

    return Scaffold(
      backgroundColor: palette.canvasBg,
      body: SafeArea(
        bottom: false,
        child: AnimatedBuilder(
          animation: ctrl,
          builder: (context, _) {
            if (_textController.text != ctrl.searchQuery) {
              _textController.value = TextEditingValue(
                text: ctrl.searchQuery,
                selection: TextSelection.collapsed(
                  offset: ctrl.searchQuery.length,
                ),
              );
            }

            return LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final isCompact = width < 600;
                final maxW = width >= 920 ? 960.0 : width;
                final results = ctrl.filteredSearchWaypoints;

                return Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    width: maxW,
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        isCompact ? 16 : 24,
                        18,
                        isCompact ? 16 : 24,
                        FloatingGlassNavbar.reservedBottomSpace(context),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Flexible(
                                child: Text(
                                  'Cari Goal State',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineMedium
                                      ?.copyWith(
                                        fontFamily: 'BricolageGrotesque',
                                        fontSize: isCompact ? 25 : 29,
                                      ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                '${results.length} Lokasi',
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      color: palette.textMuted,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Mau riding kemana hari ini? Pilih Goal State di Kota & Kab. Serang atau buka graf penyelesaian A*.',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: palette.textMuted),
                          ),
                          const SizedBox(height: 14),
                          // Search Pill Field
                          Container(
                            decoration: BoxDecoration(
                              color: palette.cardBg,
                              borderRadius: BorderRadius.circular(
                                RidingRadius.pill,
                              ),
                              border: Border.all(
                                color: palette.cardBorder,
                                width: 1.0,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: palette.isDark ? 0.22 : 0.04,
                                  ),
                                  blurRadius: 14,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: TextField(
                              controller: _textController,
                              onChanged: ctrl.setSearchQuery,
                              style: Theme.of(context).textTheme.bodyLarge,
                              decoration: InputDecoration(
                                hintText:
                                    'Cari Goal State: Ciruas, Pakupatan, Anyer, kampus...',
                                hintStyle: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(color: palette.textMuted),
                                prefixIcon: Icon(
                                  Icons.search_rounded,
                                  color: palette.textMuted,
                                ),
                                suffixIcon: ctrl.searchQuery.isNotEmpty
                                    ? IconButton(
                                        tooltip: 'Hapus Pencarian',
                                        onPressed: () => ctrl.setSearchQuery(''),
                                        icon: Icon(
                                          Icons.close_rounded,
                                          size: 19,
                                          color: palette.textMuted,
                                        ),
                                      )
                                    : null,
                                border: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 14,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          // Filter Kategori Horizontal Pills
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _FilterPillChip(
                                  label: 'Semua',
                                  selected: ctrl.searchCategoryFilter == null,
                                  onTap: () =>
                                      ctrl.setSearchCategoryFilter(null),
                                ),
                                const SizedBox(width: 8),
                                for (final item in const [
                                  (WaypointCategory.transit, 'Transit'),
                                  (WaypointCategory.campus, 'Kampus'),
                                  (WaypointCategory.school, 'Sekolah'),
                                  (WaypointCategory.hospital, 'Kesehatan'),
                                  (WaypointCategory.business, 'Bisnis'),
                                  (WaypointCategory.commercial, 'Niaga'),
                                  (WaypointCategory.logistics, 'Logistik'),
                                  (WaypointCategory.park, 'Taman'),
                                ]) ...[
                                  _FilterPillChip(
                                    label: item.$2,
                                    selected:
                                        ctrl.searchCategoryFilter == item.$1,
                                    onTap: () =>
                                        ctrl.setSearchCategoryFilter(item.$1),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          // Filter Lalu Lintas
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _TrafficFilterChip(
                                  label: 'Semua Ruas',
                                  selected: ctrl.searchTrafficFilter == null,
                                  dotColor: palette.brandPrimary,
                                  onTap: () =>
                                      ctrl.setSearchTrafficFilter(null),
                                ),
                                const SizedBox(width: 8),
                                _TrafficFilterChip(
                                  label: 'Lancar',
                                  selected:
                                      ctrl.searchTrafficFilter ==
                                      TrafficBadge.lancar,
                                  dotColor: palette.statusSuccess,
                                  onTap: () => ctrl.setSearchTrafficFilter(
                                    TrafficBadge.lancar,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _TrafficFilterChip(
                                  label: 'Sedang',
                                  selected:
                                      ctrl.searchTrafficFilter ==
                                      TrafficBadge.sedang,
                                  dotColor: palette.statusWarning,
                                  onTap: () => ctrl.setSearchTrafficFilter(
                                    TrafficBadge.sedang,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _TrafficFilterChip(
                                  label: 'Padat',
                                  selected:
                                      ctrl.searchTrafficFilter ==
                                      TrafficBadge.padat,
                                  dotColor: palette.statusDanger,
                                  onTap: () => ctrl.setSearchTrafficFilter(
                                    TrafficBadge.padat,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          // Kartu Sorotan Graf A* Dinamis Sesuai Goal State Aktif
                          _AStarGraphShortcutCard(
                            destinationName:
                                ctrl.selectedWaypoint?.name ??
                                'Goal State Pilihan',
                            stepCount: ctrl.activeResult?.steps.length ?? 0,
                            onTap: ctrl.openAStarUOGraph,
                          ),
                          const SizedBox(height: 16),
                          if (results.isEmpty)
                            Container(
                              padding: const EdgeInsets.all(22),
                              decoration: BoxDecoration(
                                color: palette.cardBg,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: palette.cardBorder),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Goal State tidak ditemukan',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Coba kata kunci lain atau tampilkan kembali seluruh Goal State Kota & Kab. Serang.',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(color: palette.textMuted),
                                  ),
                                  const SizedBox(height: 14),
                                  GlowActionButton(
                                    label: 'Reset Pencarian',
                                    icon: Icons.refresh_rounded,
                                    backgroundColor: palette.brandPrimary,
                                    foregroundColor: palette.onBrandPrimary,
                                    enableGlow: false,
                                    onPressed: ctrl.clearSearchFilters,
                                  ),
                                ],
                              ),
                            )
                          else
                            for (final wp in results) ...[
                              _SearchResultCard(
                                waypoint: wp,
                                distanceKm: ctrl.straightLineDistanceKm(wp),
                                isSaved: ctrl.isWaypointSaved(wp.id),
                                onToggleSave: () {
                                  final saved = ctrl.toggleSaveWaypoint(wp);
                                  TopToast.show(
                                    context,
                                    message: saved
                                        ? 'Berhasil tersimpan: "${wp.name}"'
                                        : 'Berhasil terhapus dari simpanan: "${wp.name}"',
                                    type: saved
                                        ? TopToastType.success
                                        : TopToastType.deleted,
                                  );
                                },
                                onOpenMap: () => ctrl.openWaypointInMap(wp),
                              ),
                              const SizedBox(height: 10),
                            ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _AStarGraphShortcutCard extends StatelessWidget {
  const _AStarGraphShortcutCard({
    required this.destinationName,
    required this.stepCount,
    required this.onTap,
  });

  final String destinationName;
  final int stepCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return HoverGlowContainer(
      glowColor: palette.royalBlue,
      backgroundColor: palette.etaCardBg,
      borderRadius: const BorderRadius.all(Radius.circular(20)),
      enableGlow: false,
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: palette.iceBlue.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              Icons.hub_rounded,
              color: palette.iceBlue,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Graf Rute A* · $destinationName',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontFamily: 'BricolageGrotesque',
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'f(n) = g(n) + h(n) · ${stepCount > 0 ? "$stepCount halaman evaluasi" : "berubah sesuai Goal State"}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: palette.iceBlue,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              color: palette.iceBlue,
              borderRadius: BorderRadius.circular(RidingRadius.pill),
            ),
            child: Text(
              'Buka Graf',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontSize: 11.5,
                color: palette.midnightNavy,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchResultCard extends StatelessWidget {
  const _SearchResultCard({
    required this.waypoint,
    required this.distanceKm,
    required this.isSaved,
    required this.onToggleSave,
    required this.onOpenMap,
  });

  final Waypoint waypoint;
  final double distanceKm;
  final bool isSaved;
  final VoidCallback onToggleSave;
  final VoidCallback onOpenMap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final badgeColor = switch (waypoint.trafficBadge) {
      TrafficBadge.lancar => palette.statusSuccess,
      TrafficBadge.sedang => palette.statusWarning,
      TrafficBadge.padat => palette.statusDanger,
    };

    return HoverGlowContainer(
      glowColor: palette.royalBlue,
      backgroundColor: palette.cardBg,
      borderRadius: const BorderRadius.all(Radius.circular(18)),
      enableGlow: false,
      baseShadows: [
        BoxShadow(
          color: Colors.black.withValues(alpha: palette.isDark ? 0.22 : 0.04),
          blurRadius: 14,
          offset: const Offset(0, 4),
        ),
      ],
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      onTap: onOpenMap,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: palette.cardAltBg,
              shape: BoxShape.circle,
            ),
            child: Icon(
              waypoint.icon,
              size: 20,
              color: palette.brandPrimary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  waypoint.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${waypoint.categoryLabel} · ${waypoint.district}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(RidingRadius.pill),
                      ),
                      child: Text(
                        waypoint.trafficLabel,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: badgeColor,
                        ),
                      ),
                    ),
                    Text(
                      '${distanceKm.toStringAsFixed(1)} km',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: isSaved ? 'Hapus dari Tersimpan' : 'Simpan Rute',
            onPressed: onToggleSave,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            icon: Icon(
              isSaved
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              color: isSaved ? palette.brandPrimary : palette.textMuted,
              size: 22,
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterPillChip extends StatelessWidget {
  const _FilterPillChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(RidingRadius.pill),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          constraints: const BoxConstraints(minHeight: 38),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? palette.brandPrimary : palette.cardAltBg,
            borderRadius: BorderRadius.circular(RidingRadius.pill),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? palette.onBrandPrimary : palette.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _TrafficFilterChip extends StatelessWidget {
  const _TrafficFilterChip({
    required this.label,
    required this.selected,
    required this.dotColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color dotColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(RidingRadius.pill),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? dotColor.withValues(alpha: 0.14)
                : palette.cardBg,
            borderRadius: BorderRadius.circular(RidingRadius.pill),
            border: Border.all(
              color: selected ? dotColor : palette.cardBorder,
              width: 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: selected ? palette.textPrimary : palette.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
