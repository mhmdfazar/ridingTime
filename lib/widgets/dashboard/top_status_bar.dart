import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../controllers/navigation_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../models/ride_state.dart';
import '../../models/road_network.dart';
import '../../models/waypoint.dart';
import '../../services/place_search_service.dart';
import '../common/animated_theme_toggle.dart';
import '../common/glow_button.dart';
import '../common/top_toast.dart';

/// Bilah navigasi atas responsif yang menampilkan identitas ridingTime,
/// statistik sistem langsung (Perjalanan Aktif, Total Jarak, Status Sistem),
/// serta kontrol cepat peta dan tema.
class TopStatusBar extends StatelessWidget {
  const TopStatusBar({
    super.key,
    required this.controller,
    required this.isCompact,
    required this.isMedium,
  });

  final NavigationController controller;
  final bool isCompact;
  final bool isMedium;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final statusColor = _statusColor(palette, controller.phase);

        if (isCompact) {
          return _GlassTopBarShell(
            compact: true,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    _HeaderIconButton(
                      tooltip: 'Kembali ke Beranda',
                      icon: Icons.arrow_back_rounded,
                      onPressed: () => controller.setTab(AppViewTab.home),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _MapGoalSearchBar(
                        controller: controller,
                        palette: palette,
                        compact: true,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _HeaderIconButton(
                      tooltip: 'Acak Peta & Lalu Lintas',
                      icon: Icons.shuffle_rounded,
                      onPressed: controller.regenerateMap,
                    ),
                    const SizedBox(width: 6),
                    AnimatedThemeToggleButton(
                      isDarkMode: controller.isDarkMode,
                      onToggle: controller.toggleThemeMode,
                      size: 36,
                      iconSize: 18,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _MapModeTogglePill(
                        controller: controller,
                        compact: true,
                        expandSegments: true,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _SpeedSelector(controller: controller, compact: true),
                  ],
                ),
                const SizedBox(height: 8),
                ValueListenableBuilder<double>(
                  valueListenable: controller.rideProgress,
                  builder: (context, _, _) {
                    return Row(
                      children: [
                        Expanded(
                          child: _StatPill(
                            label: 'Perjalanan Aktif',
                            value: '${controller.activeTripsCount} Aktif',
                            dotColor: controller.activeTripsCount > 0
                                ? palette.statusSuccess
                                : palette.textMuted,
                            compact: true,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _StatPill(
                            label: 'Total Jarak',
                            value:
                                '${controller.activeRouteDistanceKm.toStringAsFixed(2)} km',
                            dotColor: palette.brandSecondary,
                            compact: true,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _StatPill(
                            label: 'Status Sistem',
                            value: controller.systemStatusLabel,
                            dotColor: statusColor,
                            compact: true,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          );
        }

        return _GlassTopBarShell(
          compact: false,
          height: 68,
          padding: EdgeInsets.symmetric(horizontal: isMedium ? 12 : 16),
          child: Row(
            children: [
              _HeaderIconButton(
                tooltip: 'Kembali ke Beranda Awal',
                icon: Icons.home_rounded,
                onPressed: () => controller.setTab(AppViewTab.home),
              ),
              SizedBox(width: isMedium ? 8 : 10),
              ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: isMedium ? 185 : 230,
                  maxWidth: isMedium ? 225 : 276,
                ),
                child: _MapGoalSearchBar(
                  controller: controller,
                  palette: palette,
                  compact: isMedium,
                ),
              ),
              SizedBox(width: isMedium ? 8 : 14),
              Expanded(
                child: ValueListenableBuilder<double>(
                  valueListenable: controller.rideProgress,
                  builder: (context, _, _) {
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _StatPill(
                            label: 'Perjalanan Aktif',
                            value:
                                '${controller.activeTripsCount} Aktif · ${controller.completedRidesCount} Selesai',
                            dotColor: controller.activeTripsCount > 0
                                ? palette.statusSuccess
                                : palette.textMuted,
                          ),
                          const SizedBox(width: 8),
                          _StatPill(
                            label: 'Total Jarak',
                            value:
                                '${controller.activeRouteDistanceKm.toStringAsFixed(2)} km',
                            dotColor: palette.brandSecondary,
                          ),
                          const SizedBox(width: 8),
                          _StatPill(
                            label: 'Status Sistem',
                            value: controller.systemStatusLabel,
                            dotColor: statusColor,
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              _MapModeTogglePill(controller: controller, compact: isMedium),
              const SizedBox(width: 8),
              _SpeedSelector(controller: controller, compact: isMedium),
              const SizedBox(width: 8),
              if (!isMedium) ...[
                _ActionPillButton(
                  icon: Icons.restart_alt_rounded,
                  label: 'Reset',
                  onPressed: controller.resetToHub,
                ),
                const SizedBox(width: 6),
                GlowActionButton(
                  label: 'Acak Peta',
                  icon: Icons.shuffle_rounded,
                  backgroundColor: palette.brandPrimary,
                  foregroundColor: Colors.white,
                  glowColor: palette.brandPrimary,
                  borderRadius: const BorderRadius.all(Radius.circular(11)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  iconSize: 16,
                  onPressed: controller.regenerateMap,
                ),
                const SizedBox(width: 6),
              ] else ...[
                _HeaderIconButton(
                  tooltip: 'Reset Posisi ke Hub Awal',
                  icon: Icons.restart_alt_rounded,
                  onPressed: controller.resetToHub,
                ),
                const SizedBox(width: 6),
                _HeaderIconButton(
                  tooltip: 'Acak Peta & Lalu Lintas',
                  icon: Icons.shuffle_rounded,
                  onPressed: controller.regenerateMap,
                ),
                const SizedBox(width: 6),
              ],
              AnimatedThemeToggleButton(
                isDarkMode: controller.isDarkMode,
                onToggle: controller.toggleThemeMode,
                size: 36,
                iconSize: 18,
              ),
              const SizedBox(width: 6),
              _HeaderIconButton(
                tooltip: 'Settings & Pengaturan',
                icon: Icons.settings_rounded,
                onPressed: () => controller.setTab(AppViewTab.settings),
              ),
            ],
          ),
        );
      },
    );
  }

  Color _statusColor(RidingPalette palette, RidePhase phase) {
    if (controller.activeResult != null && !controller.activeResult!.found) {
      return palette.statusDanger;
    }
    switch (phase) {
      case RidePhase.idle:
        return palette.textMuted;
      case RidePhase.searchingPath:
        return palette.statusWarning;
      case RidePhase.routeReady:
        return palette.brandPrimary;
      case RidePhase.riding:
        return palette.statusSuccess;
      case RidePhase.paused:
        return palette.statusWarning;
      case RidePhase.arrived:
        return palette.statusSuccess;
    }
  }
}

class _GlassTopBarShell extends StatelessWidget {
  const _GlassTopBarShell({
    required this.compact,
    required this.padding,
    required this.child,
    this.height,
  });

  final bool compact;
  final EdgeInsetsGeometry padding;
  final Widget child;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final radius = compact ? 18.0 : 22.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(compact ? 10 : 16, 10, compact ? 10 : 16, 2),
      child: AdaptiveGlassBar(
        borderRadius: radius,
        height: height,
        padding: padding,
        child: child,
      ),
    );
  }
}

/// Bilah Pencarian Bebas **Start State ↔ Goal State** + Tombol Tukar (Swap) di bagian atas peta
/// dengan dukungan pencarian real-time se-Pulau Jawa (Photon Komoot + Nominatim OpenStreetMap).
class _MapGoalSearchBar extends StatelessWidget {
  const _MapGoalSearchBar({
    required this.controller,
    required this.palette,
    required this.compact,
  });

  final NavigationController controller;
  final RidingPalette palette;
  final bool compact;

  void _openLocationSearchSheet(
    BuildContext context,
    SearchPickTarget initialTarget,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => _MapGoalSearchSheet(
        controller: controller,
        initialTarget: initialTarget,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeOrigin = controller.activeOriginLabel;
    final activeGoal = controller.selectedWaypoint;
    final goalText = activeGoal != null
        ? 'Cari tujuan · ${activeGoal.name}'
        : 'Cari tujuan (Goal State)...';

    return Container(
      height: compact ? 38 : 42,
      padding: const EdgeInsets.only(left: 10, right: 4),
      decoration: BoxDecoration(
        color: palette.cardAltBg,
        borderRadius: BorderRadius.circular(RidingRadius.pill),
        border: Border.all(
          color: palette.brandPrimary.withValues(
            alpha: palette.isDark ? 0.34 : 0.24,
          ),
          width: 1.1,
        ),
      ),
      child: Row(
        children: [
          // Tombol cepat pilih / ubah Start State
          Tooltip(
            message: 'Ubah Start State ($activeOrigin)',
            child: InkWell(
              onTap: () =>
                  _openLocationSearchSheet(context, SearchPickTarget.origin),
              borderRadius: BorderRadius.circular(RidingRadius.pill),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: palette.statusSuccess,
                        shape: BoxShape.circle,
                      ),
                    ),
                    if (!compact) ...[
                      const SizedBox(width: 5),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 74),
                        child: Text(
                          activeOrigin,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: palette.statusSuccess,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          // Tombol Tukar (Swap Start <-> Goal)
          Tooltip(
            message: 'Tukar Start ↔ Goal',
            child: InkWell(
              onTap: controller.swapOriginAndDestination,
              borderRadius: BorderRadius.circular(RidingRadius.pill),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.swap_horiz_rounded,
                  size: compact ? 16 : 17,
                  color: palette.brandPrimary,
                ),
              ),
            ),
          ),
          // Bidang utama klik untuk mencari Goal State (dan bisa switch ke Start)
          Expanded(
            child: InkWell(
              onTap: () => _openLocationSearchSheet(
                context,
                SearchPickTarget.destination,
              ),
              borderRadius: BorderRadius.circular(RidingRadius.pill),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
                child: Row(
                  children: [
                    Icon(
                      Icons.search_rounded,
                      size: compact ? 16 : 17,
                      color: palette.brandPrimary,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        goalText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontSize: compact ? 11.8 : 12.5,
                          fontWeight: FontWeight.w600,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MapGoalSearchSheet extends StatefulWidget {
  const _MapGoalSearchSheet({
    required this.controller,
    required this.initialTarget,
  });

  final NavigationController controller;
  final SearchPickTarget initialTarget;

  @override
  State<_MapGoalSearchSheet> createState() => _MapGoalSearchSheetState();
}

class _MapGoalSearchSheetState extends State<_MapGoalSearchSheet> {
  final TextEditingController _queryController = TextEditingController();
  late SearchPickTarget _target;
  String _query = '';
  Timer? _debounce;
  bool _isLoadingRemote = false;
  List<PlaceSearchResult> _remoteResults = const [];
  int _searchEpoch = 0;

  @override
  void initState() {
    super.initState();
    _target = widget.initialTarget;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _queryController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    setState(() => _query = value);
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.length < 2) {
      setState(() {
        _isLoadingRemote = false;
        _remoteResults = const [];
      });
      return;
    }
    final instant = PlaceSearchService.searchInstantCatalog(trimmed);
    setState(() {
      _remoteResults = instant;
      _isLoadingRemote = widget.controller.placeSearchService.enabled;
    });
    final epoch = ++_searchEpoch;
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      final results = await widget.controller.placeSearchService.search(trimmed);
      if (!mounted || epoch != _searchEpoch) return;
      setState(() {
        _remoteResults = results.isNotEmpty ? results : instant;
        _isLoadingRemote = false;
      });
    });
  }

  List<Waypoint> _filteredLocal() {
    final all = widget.controller.waypoints;
    if (_query.trim().isEmpty) return all;
    return all
        .where((wp) => NavigationController.matchesWaypointQuery(wp, _query))
        .toList(growable: false);
  }

  void _pickLocalWaypoint(Waypoint wp) {
    widget.controller.recordRecentSearchFromWaypoint(wp);
    Navigator.of(context).pop();
    if (_target == SearchPickTarget.origin) {
      widget.controller.setOriginWaypoint(wp, focusCamera: true);
    } else {
      widget.controller.selectWaypoint(wp, focusCamera: true);
    }
  }

  void _pickRemotePlace(PlaceSearchResult place) {
    Navigator.of(context).pop();
    if (_target == SearchPickTarget.origin) {
      widget.controller.setCustomPlaceAsOrigin(place, openMap: false);
    } else {
      widget.controller.setCustomPlaceAsDestination(place, openMap: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final ctrl = widget.controller;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.84;

    return AnimatedBuilder(
      animation: ctrl,
      builder: (context, _) {
        final originLabel = ctrl.activeOriginLabel;
        final goalLabel = ctrl.selectedWaypoint?.name ?? 'Belum dipilih';
        final localResults = _filteredLocal();

        return Container(
          constraints: BoxConstraints(maxHeight: maxSheetHeight),
          padding: EdgeInsets.fromLTRB(16, 12, 16, bottomInset + 16),
          decoration: BoxDecoration(
            color: palette.canvasBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            border: Border(top: BorderSide(color: palette.cardBorder)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4.5,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: palette.textMuted.withValues(alpha: 0.36),
                    borderRadius: BorderRadius.circular(RidingRadius.pill),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Pencarian Lokasi Pulau Jawa',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontFamily: 'BricolageGrotesque',
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      ctrl.swapOriginAndDestination();
                    },
                    icon: const Icon(Icons.swap_vert_rounded, size: 16),
                    label: const Text(
                      'Tukar',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: palette.textMuted),
                  ),
                ],
              ),
              // Pemilih Target: Start State vs Goal State + Tombol Pilih Langsung di Peta
              Row(
                children: [
                  Expanded(
                    child: _PickTargetPill(
                      label: 'Start: $originLabel',
                      selected: _target == SearchPickTarget.origin,
                      accentColor: palette.statusSuccess,
                      onTap: () =>
                          setState(() => _target = SearchPickTarget.origin),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _PickTargetPill(
                      label: 'Goal: $goalLabel',
                      selected: _target == SearchPickTarget.destination,
                      accentColor: palette.brandPrimary,
                      onTap: () => setState(
                        () => _target = SearchPickTarget.destination,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: palette.cardBg,
                        borderRadius: BorderRadius.circular(RidingRadius.pill),
                        border: Border.all(
                          color: palette.brandPrimary.withValues(alpha: 0.35),
                        ),
                      ),
                      child: TextField(
                        controller: _queryController,
                        autofocus: true,
                        onChanged: _onQueryChanged,
                        style: Theme.of(context).textTheme.bodyLarge,
                        decoration: InputDecoration(
                          hintText:
                              'Cari gedung kampus (FKIP UNIBA), jalan, komplek, stasiun, mall...',
                          hintStyle: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: palette.textMuted, fontSize: 12.5),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            color: palette.brandPrimary,
                          ),
                          suffixIcon: _isLoadingRemote
                              ? const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                )
                              : (_query.isNotEmpty
                                    ? IconButton(
                                        onPressed: () {
                                          _queryController.clear();
                                          _onQueryChanged('');
                                        },
                                        icon: Icon(
                                          Icons.close_rounded,
                                          size: 18,
                                          color: palette.textMuted,
                                        ),
                                      )
                                    : null),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: 'Pilih titik langsung di peta',
                    child: InkWell(
                      onTap: () {
                        Navigator.of(context).pop();
                        ctrl.setMapTapPickTarget(_target);
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        height: 46,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: palette.cardBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: palette.cardBorder),
                        ),
                        child: Icon(
                          Icons.add_location_alt_rounded,
                          size: 20,
                          color: palette.brandPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    Builder(
                      builder: (context) {
                        final qNorm = _query.trim().toLowerCase();
                        final visibleRecent = qNorm.isEmpty
                            ? ctrl.recentSearches
                            : ctrl.recentSearches
                                  .where(
                                    (r) =>
                                        r.name.toLowerCase().contains(qNorm) ||
                                        r.subtitle.toLowerCase().contains(
                                          qNorm,
                                        ),
                                  )
                                  .toList(growable: false);
                        if (visibleRecent.isEmpty) {
                          return const SizedBox.shrink();
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'TERAKHIR ANDA CARI (${visibleRecent.length})',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.4,
                                        color: palette.brandPrimary,
                                      ),
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: ctrl.clearRecentSearches,
                                    child: Text(
                                      'Hapus Semua',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: palette.textMuted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            for (final recent in visibleRecent) ...[
                              _RemotePlaceSheetRow(
                                place: recent,
                                distanceKm: haversineDistanceKm(
                                  ctrl.riderOriginPosition,
                                  recent.position,
                                ),
                                isRecent: true,
                                onRemove: () => ctrl.removeRecentSearch(recent),
                                onTap: () => _pickRemotePlace(recent),
                              ),
                              const SizedBox(height: 7),
                            ],
                            const SizedBox(height: 6),
                          ],
                        );
                      },
                    ),
                    if (_remoteResults.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          'HASIL REAL-TIME PULAU JAWA (${_remoteResults.length}) · HAVERSINE',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                            color: palette.brandPrimary,
                          ),
                        ),
                      ),
                      for (final place in _remoteResults) ...[
                        _RemotePlaceSheetRow(
                          place: place,
                          distanceKm: haversineDistanceKm(
                            ctrl.riderOriginPosition,
                            place.position,
                          ),
                          onTap: () => _pickRemotePlace(place),
                        ),
                        const SizedBox(height: 7),
                      ],
                      const SizedBox(height: 6),
                    ],
                    if (localResults.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          _query.trim().isEmpty
                              ? 'REKOMENDASI BANTEN, JAKARTA, & PULAU JAWA'
                              : 'REKOMENDASI LOKAL (${localResults.length})',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                      for (final wp in localResults) ...[
                        _LocalWaypointSheetRow(
                          waypoint: wp,
                          isSelected: _target == SearchPickTarget.origin
                              ? ctrl.riderOriginNodeId == wp.nodeId
                              : ctrl.selectedWaypoint?.id == wp.id,
                          isSaved: ctrl.isWaypointSaved(wp.id),
                          distKm: ctrl.straightLineDistanceKm(wp),
                          onTap: () => _pickLocalWaypoint(wp),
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
                        ),
                        const SizedBox(height: 7),
                      ],
                    ],
                    if (!_isLoadingRemote &&
                        _remoteResults.isEmpty &&
                        localResults.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: Text(
                            'Lokasi "$_query" tidak ditemukan di Pulau Jawa. Coba nama jalan, perumahan, sekolah, atau kota lain.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: palette.textMuted),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PickTargetPill extends StatelessWidget {
  const _PickTargetPill({
    required this.label,
    required this.selected,
    required this.accentColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? accentColor.withValues(alpha: palette.isDark ? 0.22 : 0.12)
              : palette.cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? accentColor : palette.cardBorder,
            width: selected ? 1.4 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: accentColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? accentColor : palette.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RemotePlaceSheetRow extends StatelessWidget {
  const _RemotePlaceSheetRow({
    required this.place,
    required this.distanceKm,
    required this.onTap,
    this.isRecent = false,
    this.onRemove,
  });

  final PlaceSearchResult place;
  final double distanceKm;
  final VoidCallback onTap;
  final bool isRecent;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final distText = distanceKm < 1.0
        ? '${(distanceKm * 1000).round()} m'
        : '~${distanceKm.toStringAsFixed(1)} km';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            color: palette.cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: palette.brandPrimary.withValues(alpha: 0.25),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: place.accentColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isRecent ? Icons.history_rounded : place.icon,
                  size: 18,
                  color: place.accentColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      place.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$distText Lurus',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontSize: 10.5,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: place.accentColor.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(RidingRadius.pill),
                    ),
                    child: Text(
                      place.categoryBadge,
                      style: TextStyle(
                        fontSize: 9.2,
                        fontWeight: FontWeight.w800,
                        color: place.accentColor,
                      ),
                    ),
                  ),
                ],
              ),
              if (onRemove != null) ...[
                const SizedBox(width: 2),
                IconButton(
                  tooltip: 'Hapus dari riwayat cari',
                  onPressed: onRemove,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  icon: Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: palette.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LocalWaypointSheetRow extends StatelessWidget {
  const _LocalWaypointSheetRow({
    required this.waypoint,
    required this.isSelected,
    required this.isSaved,
    required this.distKm,
    required this.onTap,
    required this.onToggleSave,
  });

  final Waypoint waypoint;
  final bool isSelected;
  final bool isSaved;
  final double distKm;
  final VoidCallback onTap;
  final VoidCallback onToggleSave;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            color: isSelected
                ? palette.brandPrimary.withValues(
                    alpha: palette.isDark ? 0.22 : 0.09,
                  )
                : palette.cardBg,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: isSelected
                  ? palette.brandPrimary
                  : palette.cardBorder.withValues(alpha: 0.7),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: waypoint.accentColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  waypoint.icon,
                  size: 18,
                  color: waypoint.accentColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      waypoint.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${waypoint.categoryLabel} · ${waypoint.district}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '~${distKm.toStringAsFixed(1)} km',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: palette.textSecondary,
                ),
              ),
              IconButton(
                tooltip: isSaved ? 'Hapus Simpanan' : 'Simpan Tujuan',
                onPressed: onToggleSave,
                icon: Icon(
                  isSaved
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  size: 18,
                  color: isSaved ? palette.brandPrimary : palette.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.label,
    required this.value,
    required this.dotColor,
    this.compact = false,
  });

  final String label;
  final String value;
  final Color dotColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 12,
        vertical: compact ? 6 : 7,
      ),
      decoration: BoxDecoration(
        color: palette.cardAltBg,
        borderRadius: BorderRadius.circular(11),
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
              boxShadow: [
                BoxShadow(
                  color: dotColor.withValues(alpha: 0.45),
                  blurRadius: 6,
                ),
              ],
            ),
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 9.5 : 10,
                    fontWeight: FontWeight.w600,
                    color: palette.textMuted,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 11.5 : 12.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MapModeTogglePill extends StatelessWidget {
  const _MapModeTogglePill({
    required this.controller,
    required this.compact,
    this.expandSegments = false,
  });

  final NavigationController controller;
  final bool compact;
  final bool expandSegments;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isGraph = controller.mapViewMode == MapViewMode.astarGraphUO;

    final citySegment = _ModeSegment(
      label: (compact && !expandSegments) ? 'Peta' : 'Peta Serang',
      selected: !isGraph,
      onTap: () => controller.setMapViewMode(MapViewMode.cityMap),
    );
    final graphSegment = _ModeSegment(
      label: (compact && !expandSegments) ? 'Graf' : 'Graf A*',
      selected: isGraph,
      onTap: () => controller.setMapViewMode(MapViewMode.astarGraphUO),
    );

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: palette.cardAltBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: expandSegments ? MainAxisSize.max : MainAxisSize.min,
        children: expandSegments
            ? [
                Expanded(child: citySegment),
                Expanded(child: graphSegment),
              ]
            : [citySegment, graphSegment],
      ),
    );
  }
}

class _ModeSegment extends StatelessWidget {
  const _ModeSegment({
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
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? palette.brandPrimary : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: selected ? palette.onBrandPrimary : palette.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _SpeedSelector extends StatelessWidget {
  const _SpeedSelector({required this.controller, required this.compact});

  final NavigationController controller;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: palette.cardAltBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: SimulationSpeed.values.map((speed) {
          final selected = controller.simulationSpeed == speed;
          return GestureDetector(
            onTap: () => controller.setSimulationSpeed(speed),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 7 : 9,
                vertical: 5,
              ),
              decoration: BoxDecoration(
                color: selected ? palette.cardBg : Colors.transparent,
                borderRadius: BorderRadius.circular(7),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.06),
                          blurRadius: 4,
                        ),
                      ]
                    : null,
              ),
              child: Text(
                speed.label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? palette.brandPrimary : palette.textSecondary,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _ActionPillButton extends StatelessWidget {
  const _ActionPillButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return HoverGlowContainer(
      glowColor: palette.brandPrimary,
      backgroundColor: palette.cardAltBg,
      borderColor: palette.cardBorder,
      borderRadius: const BorderRadius.all(Radius.circular(11)),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      hoverScale: 1.03,
      hoverGlowOpacity: 0.28,
      onTap: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: palette.textSecondary),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GlowIconButton(
      tooltip: tooltip,
      icon: icon,
      onPressed: onPressed,
      backgroundColor: palette.cardAltBg,
      foregroundColor: palette.textPrimary,
      borderColor: palette.cardBorder,
      glowColor: palette.brandPrimary,
      size: 36,
      iconSize: 18,
    );
  }
}
