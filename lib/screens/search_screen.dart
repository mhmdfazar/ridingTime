import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../controllers/navigation_controller.dart';
import '../core/theme/app_theme.dart';
import '../models/ride_state.dart';
import '../models/road_network.dart';
import '../models/waypoint.dart';
import '../services/place_search_service.dart';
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
  SearchPickTarget _pickTarget = SearchPickTarget.destination;
  Timer? _debounce;
  bool _isSearchingOnline = false;
  List<PlaceSearchResult> _onlineResults = const [];
  int _searchEpoch = 0;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(
      text: widget.controller.searchQuery,
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _textController.dispose();
    super.dispose();
  }

  void _handleQueryChanged(String value) {
    widget.controller.setSearchQuery(value);
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.length < 2) {
      setState(() {
        _isSearchingOnline = false;
        _onlineResults = const [];
      });
      return;
    }
    final instant = PlaceSearchService.searchInstantCatalog(trimmed);
    setState(() {
      _onlineResults = instant;
      _isSearchingOnline = widget.controller.placeSearchService.enabled;
    });
    final epoch = ++_searchEpoch;
    _debounce = Timer(const Duration(milliseconds: 360), () async {
      final fetched = await widget.controller.placeSearchService.search(trimmed);
      if (!mounted || epoch != _searchEpoch) return;
      setState(() {
        _onlineResults = fetched.isNotEmpty ? fetched : instant;
        _isSearchingOnline = false;
      });
    });
  }

  void _selectLocalWaypoint(Waypoint wp) {
    widget.controller.recordRecentSearchFromWaypoint(wp);
    if (_pickTarget == SearchPickTarget.origin) {
      widget.controller.setOriginWaypoint(wp, focusCamera: true, openMap: true);
    } else {
      widget.controller.openWaypointInMap(wp);
    }
  }

  void _selectOnlinePlace(PlaceSearchResult place) {
    if (_pickTarget == SearchPickTarget.origin) {
      widget.controller.setCustomPlaceAsOrigin(place, openMap: true);
    } else {
      widget.controller.setCustomPlaceAsDestination(place, openMap: true);
    }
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
                                '${results.length + _onlineResults.length} Lokasi',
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
                            'Pilih bebas Start State & Goal State atau cari nama jalan, komplek, sekolah, stasiun, & fasilitas umum se-Pulau Jawa.',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: palette.textMuted),
                          ),
                          const SizedBox(height: 12),
                          // Kartu Pemilih Bebas Start State <-> Goal State + Swap
                          _StartGoalSelectorCard(
                            originLabel: ctrl.activeOriginLabel,
                            goalLabel:
                                ctrl.selectedWaypoint?.name ??
                                'Pilih Tujuan (Goal State)',
                            activeTarget: _pickTarget,
                            onSelectOriginTarget: () => setState(
                              () => _pickTarget = SearchPickTarget.origin,
                            ),
                            onSelectGoalTarget: () => setState(
                              () => _pickTarget = SearchPickTarget.destination,
                            ),
                            onSwap: ctrl.swapOriginAndDestination,
                            onPickFromMap: () =>
                                ctrl.setMapTapPickTarget(_pickTarget),
                          ),
                          const SizedBox(height: 12),
                          // Search Pill Field (Real-Time Photon + Nominatim + Katalog Lokal)
                          Container(
                            decoration: BoxDecoration(
                              color: palette.cardBg,
                              borderRadius: BorderRadius.circular(
                                RidingRadius.pill,
                              ),
                              border: Border.all(
                                color: _pickTarget == SearchPickTarget.origin
                                    ? palette.statusSuccess.withValues(alpha: 0.5)
                                    : palette.cardBorder,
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
                              onChanged: _handleQueryChanged,
                              style: Theme.of(context).textTheme.bodyLarge,
                              decoration: InputDecoration(
                                hintText: _pickTarget == SearchPickTarget.origin
                                    ? 'Cari Titik Awal: Gedung Kampus, Jl., Perumahan, Stasiun...'
                                    : 'Cari Tujuan: FKIP UNIBA, Gedung Kampus, Mall, Stasiun, Kota...',
                                hintStyle: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(color: palette.textMuted),
                                prefixIcon: Icon(
                                  Icons.search_rounded,
                                  color: _pickTarget == SearchPickTarget.origin
                                      ? palette.statusSuccess
                                      : palette.brandPrimary,
                                ),
                                suffixIcon: _isSearchingOnline
                                    ? const Padding(
                                        padding: EdgeInsets.all(13),
                                        child: SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        ),
                                      )
                                    : (ctrl.searchQuery.isNotEmpty
                                          ? IconButton(
                                              tooltip: 'Hapus Pencarian',
                                              onPressed: () {
                                                _textController.clear();
                                                _handleQueryChanged('');
                                              },
                                              icon: Icon(
                                                Icons.close_rounded,
                                                size: 19,
                                                color: palette.textMuted,
                                              ),
                                            )
                                          : null),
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
                                  (WaypointCategory.hub, 'Pusat'),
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
                          // Terakhir Anda Cari (riwayat pencarian tersimpan + jarak Haversine garis lurus)
                          Builder(
                            builder: (context) {
                              final qNorm = ctrl.searchQuery.trim().toLowerCase();
                              final visibleRecent = qNorm.isEmpty
                                  ? ctrl.recentSearches
                                  : ctrl.recentSearches
                                        .where(
                                          (r) =>
                                              r.name.toLowerCase().contains(
                                                    qNorm,
                                                  ) ||
                                              r.subtitle
                                                  .toLowerCase()
                                                  .contains(qNorm),
                                        )
                                        .toList(growable: false);
                              if (visibleRecent.isEmpty) {
                                return const SizedBox.shrink();
                              }
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.history_rounded,
                                        size: 16,
                                        color: palette.brandPrimary,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          'Terakhir Anda Cari (${visibleRecent.length})',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall
                                              ?.copyWith(
                                                color: palette.brandPrimary,
                                              ),
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: ctrl.clearRecentSearches,
                                        style: TextButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          minimumSize: Size.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        child: const Text(
                                          'Hapus Semua',
                                          style: TextStyle(fontSize: 11.5),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  for (final recent in visibleRecent) ...[
                                    _OnlinePlaceResultCard(
                                      place: recent,
                                      distanceKm: haversineDistanceKm(
                                        ctrl.riderOriginPosition,
                                        recent.position,
                                      ),
                                      pickTarget: _pickTarget,
                                      isRecent: true,
                                      onRemove: () =>
                                          ctrl.removeRecentSearch(recent),
                                      onTap: () => _selectOnlinePlace(recent),
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  const SizedBox(height: 8),
                                ],
                              );
                            },
                          ),
                          // Hasil Pencarian Real-Time Pulau Jawa (Photon / Nominatim OpenStreetMap)
                          if (_onlineResults.isNotEmpty) ...[
                            Row(
                              children: [
                                Icon(
                                  Icons.public_rounded,
                                  size: 16,
                                  color: palette.brandPrimary,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Hasil Real-Time Pulau Jawa (${_onlineResults.length}) · Jarak Haversine',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.titleSmall
                                        ?.copyWith(color: palette.brandPrimary),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            for (final place in _onlineResults) ...[
                              _OnlinePlaceResultCard(
                                place: place,
                                distanceKm: haversineDistanceKm(
                                  ctrl.riderOriginPosition,
                                  place.position,
                                ),
                                pickTarget: _pickTarget,
                                onTap: () => _selectOnlinePlace(place),
                              ),
                              const SizedBox(height: 9),
                            ],
                            const SizedBox(height: 8),
                          ],
                          if (results.isEmpty &&
                              _onlineResults.isEmpty &&
                              !_isSearchingOnline)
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
                                    'Lokasi tidak ditemukan',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Coba kata kunci nama jalan, perumahan, sekolah, stasiun, atau tampilkan rekomendasi utama Pulau Jawa.',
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
                                    onPressed: () {
                                      ctrl.clearSearchFilters();
                                      setState(() => _onlineResults = const []);
                                    },
                                  ),
                                ],
                              ),
                            )
                          else if (results.isNotEmpty)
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
                                onOpenMap: () => _selectLocalWaypoint(wp),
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

class _StartGoalSelectorCard extends StatelessWidget {
  const _StartGoalSelectorCard({
    required this.originLabel,
    required this.goalLabel,
    required this.activeTarget,
    required this.onSelectOriginTarget,
    required this.onSelectGoalTarget,
    required this.onSwap,
    required this.onPickFromMap,
  });

  final String originLabel;
  final String goalLabel;
  final SearchPickTarget activeTarget;
  final VoidCallback onSelectOriginTarget;
  final VoidCallback onSelectGoalTarget;
  final VoidCallback onSwap;
  final VoidCallback onPickFromMap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.cardBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              children: [
                _EndpointSlotRow(
                  prefix: 'START',
                  value: originLabel,
                  dotColor: palette.statusSuccess,
                  selected: activeTarget == SearchPickTarget.origin,
                  onTap: onSelectOriginTarget,
                ),
                const SizedBox(height: 7),
                _EndpointSlotRow(
                  prefix: 'GOAL',
                  value: goalLabel,
                  dotColor: palette.brandPrimary,
                  selected: activeTarget == SearchPickTarget.destination,
                  onTap: onSelectGoalTarget,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            children: [
              Tooltip(
                message: 'Tukar Start ↔ Goal',
                child: InkWell(
                  onTap: onSwap,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 40,
                    height: 36,
                    decoration: BoxDecoration(
                      color: palette.brandPrimary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.swap_vert_rounded,
                      size: 20,
                      color: palette.brandPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Tooltip(
                message: 'Pilih titik langsung di peta',
                child: InkWell(
                  onTap: onPickFromMap,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 40,
                    height: 34,
                    decoration: BoxDecoration(
                      color: palette.cardAltBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.add_location_alt_rounded,
                      size: 18,
                      color: palette.textSecondary,
                    ),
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

class _EndpointSlotRow extends StatelessWidget {
  const _EndpointSlotRow({
    required this.prefix,
    required this.value,
    required this.dotColor,
    required this.selected,
    required this.onTap,
  });

  final String prefix;
  final String value;
  final Color dotColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(11),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? dotColor.withValues(alpha: palette.isDark ? 0.20 : 0.10)
              : palette.cardAltBg,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: selected ? dotColor : Colors.transparent,
            width: 1.2,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
            ),
            const SizedBox(width: 7),
            Text(
              prefix,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                color: dotColor,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OnlinePlaceResultCard extends StatelessWidget {
  const _OnlinePlaceResultCard({
    required this.place,
    required this.distanceKm,
    required this.pickTarget,
    required this.onTap,
    this.isRecent = false,
    this.onRemove,
  });

  final PlaceSearchResult place;
  final double distanceKm;
  final SearchPickTarget pickTarget;
  final VoidCallback onTap;
  final bool isRecent;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final straightLabel = distanceKm < 1.0
        ? '${(distanceKm * 1000).round()} m (Lurus)'
        : '${distanceKm.toStringAsFixed(distanceKm >= 100 ? 0 : 1)} km · Garis Lurus';

    return HoverGlowContainer(
      glowColor: place.accentColor,
      backgroundColor: palette.cardBg,
      borderColor: place.accentColor.withValues(alpha: 0.30),
      borderRadius: const BorderRadius.all(Radius.circular(18)),
      enableGlow: false,
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: place.accentColor.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isRecent ? Icons.history_rounded : place.icon,
              size: 20,
              color: place.accentColor,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  place.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontSize: 13.8,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  place.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: place.accentColor.withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(RidingRadius.pill),
                      ),
                      child: Text(
                        place.categoryBadge,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: place.accentColor,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: palette.cardAltBg,
                        borderRadius: BorderRadius.circular(RidingRadius.pill),
                      ),
                      child: Text(
                        pickTarget == SearchPickTarget.origin
                            ? 'Set Start'
                            : 'Set Tujuan',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: palette.brandPrimary,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: palette.royalBlue.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(RidingRadius.pill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.straighten_rounded,
                            size: 11,
                            color: palette.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              straightLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: palette.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (onRemove != null)
            IconButton(
              tooltip: 'Hapus dari riwayat cari',
              onPressed: onRemove,
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              icon: Icon(
                Icons.close_rounded,
                size: 17,
                color: palette.textMuted,
              ),
            )
          else
            Icon(Icons.chevron_right_rounded, color: palette.textMuted),
        ],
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
                      '${distanceKm.toStringAsFixed(1)} km · Garis Lurus',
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
