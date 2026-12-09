import 'package:material_ui/material_ui.dart';

import '../../controllers/navigation_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../models/ride_state.dart';
import '../../models/waypoint.dart';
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

/// Bilah Pencarian Tujuan (Goal State) di bagian atas peta (menggantikan logo
/// ridingTime pada mode Peta agar pengguna bisa langsung mencari & memilih tujuan).
class _MapGoalSearchBar extends StatelessWidget {
  const _MapGoalSearchBar({
    required this.controller,
    required this.palette,
    required this.compact,
  });

  final NavigationController controller;
  final RidingPalette palette;
  final bool compact;

  void _openGoalSearchSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => _MapGoalSearchSheet(controller: controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeGoal = controller.selectedWaypoint;
    final labelText = activeGoal != null
        ? 'Cari tujuan · ${activeGoal.name}'
        : 'Cari tujuan (Goal State)...';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openGoalSearchSheet(context),
        borderRadius: BorderRadius.circular(RidingRadius.pill),
        child: Container(
          height: compact ? 38 : 42,
          padding: const EdgeInsets.symmetric(horizontal: 12),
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
              Icon(
                Icons.search_rounded,
                size: compact ? 18 : 19,
                color: palette.brandPrimary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  labelText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontSize: compact ? 12.5 : 13,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.tune_rounded,
                size: 15,
                color: palette.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapGoalSearchSheet extends StatefulWidget {
  const _MapGoalSearchSheet({required this.controller});

  final NavigationController controller;

  @override
  State<_MapGoalSearchSheet> createState() => _MapGoalSearchSheetState();
}

class _MapGoalSearchSheetState extends State<_MapGoalSearchSheet> {
  final TextEditingController _queryController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  List<Waypoint> _filtered() {
    final q = _query.trim().toLowerCase();
    final all = widget.controller.waypoints;
    if (q.isEmpty) return all;
    return all
        .where(
          (wp) =>
              wp.name.toLowerCase().contains(q) ||
              wp.district.toLowerCase().contains(q) ||
              wp.categoryLabel.toLowerCase().contains(q),
        )
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final ctrl = widget.controller;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.78;

    return AnimatedBuilder(
      animation: ctrl,
      builder: (context, _) {
        final originLabel =
            ctrl.map.nodeById(ctrl.riderOriginNodeId)?.label ??
            'Alun-Alun Kota Serang';
        final results = _filtered();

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
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: palette.textMuted.withValues(alpha: 0.36),
                    borderRadius: BorderRadius.circular(RidingRadius.pill),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pencarian Tujuan (Goal State)',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                fontFamily: 'BricolageGrotesque',
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Start saat ini: $originLabel',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: palette.statusSuccess,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: palette.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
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
                  onChanged: (v) => setState(() => _query = v),
                  style: Theme.of(context).textTheme.bodyLarge,
                  decoration: InputDecoration(
                    hintText:
                        'Ketik nama tujuan: Pulo Ampel, Ciruas, Anyer, RSUD...',
                    hintStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: palette.textMuted,
                    ),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: palette.brandPrimary,
                    ),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _queryController.clear();
                              setState(() => _query = '');
                            },
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: palette.textMuted,
                            ),
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: results.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: Text(
                            'Tujuan "$_query" tidak ditemukan di Kota & Kab. Serang.',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: palette.textMuted),
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: results.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (ctx, i) {
                          final wp = results[i];
                          final isSelected =
                              ctrl.selectedWaypoint?.id == wp.id;
                          final isSaved = ctrl.isWaypointSaved(wp.id);
                          final distKm = ctrl.straightLineDistanceKm(wp);
                          return Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () {
                                Navigator.of(context).pop();
                                ctrl.selectWaypoint(wp, focusCamera: true);
                              },
                              borderRadius: BorderRadius.circular(16),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? palette.brandPrimary.withValues(
                                          alpha: palette.isDark ? 0.22 : 0.09,
                                        )
                                      : palette.cardBg,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isSelected
                                        ? palette.brandPrimary
                                        : palette.cardBorder.withValues(
                                            alpha: 0.7,
                                          ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        color: wp.accentColor.withValues(
                                          alpha: 0.14,
                                        ),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(
                                        wp.icon,
                                        size: 19,
                                        color: wp.accentColor,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            wp.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            wp.district,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: palette.textMuted,
                                                  fontSize: 11.5,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '~${distKm.toStringAsFixed(1)} km',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: palette.textSecondary,
                                          ),
                                    ),
                                    IconButton(
                                      tooltip: isSaved
                                          ? 'Hapus Simpanan'
                                          : 'Simpan Tujuan',
                                      onPressed: () {
                                        final saved = ctrl.toggleSaveWaypoint(
                                          wp,
                                        );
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
                                      icon: Icon(
                                        isSaved
                                            ? Icons.bookmark_rounded
                                            : Icons.bookmark_border_rounded,
                                        size: 19,
                                        color: isSaved
                                            ? palette.brandPrimary
                                            : palette.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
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
