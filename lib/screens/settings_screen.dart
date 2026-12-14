import 'package:material_ui/material_ui.dart';

import '../controllers/navigation_controller.dart';
import '../core/theme/app_theme.dart';
import '../models/ride_state.dart';
import '../widgets/common/animated_theme_toggle.dart';
import '../widgets/common/floating_glass_navbar.dart';
import '../widgets/common/glow_button.dart';
import '../widgets/common/top_toast.dart';
import '../widgets/dashboard/astar_explanation_sheet.dart';

/// Halaman Pengaturan (Settings) bergaya kartu terkelompok bersih (mengikuti
/// desain referensi After): kartu profil atas, kategori Akun & Rider,
/// Preferensi & Algoritma A*, serta Peta & Sistem.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.controller,
  });

  final NavigationController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entranceController;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..forward();
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  void _cycleSearchSpeed() {
    final values = SearchSpeed.values;
    final nextIdx =
        (values.indexOf(widget.controller.searchSpeed) + 1) % values.length;
    widget.controller.setSearchSpeed(values[nextIdx]);
  }

  void _cycleSimulationSpeed() {
    final values = SimulationSpeed.values;
    final nextIdx =
        (values.indexOf(widget.controller.simulationSpeed) + 1) % values.length;
    widget.controller.setSimulationSpeed(values[nextIdx]);
  }

  void _showRiderProfileSheet(BuildContext context) {
    final palette = context.palette;
    final rider = widget.controller.rider;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 18),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: palette.cardBg,
            borderRadius: BorderRadius.circular(RidingRadius.sheet),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Profil Pengendara',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Text(
                  '${rider.name} · ${rider.vehicleModel} (${rider.plateNumber})',
                  style: Theme.of(ctx).textTheme.bodyLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  'Rating ${rider.rating} · ${rider.completedTrips + widget.controller.completedRidesCount} perjalanan total · ${widget.controller.cumulativeDistanceKm.toStringAsFixed(2)} km sesi ini.',
                  style: Theme.of(ctx).textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                GlowActionButton(
                  label: 'Tutup',
                  backgroundColor: palette.brandPrimary,
                  foregroundColor: palette.onBrandPrimary,
                  enableGlow: false,
                  expandWidth: true,
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showFormulaInfoSheet(BuildContext context) {
    final palette = context.palette;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 18),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: palette.cardBg,
            borderRadius: BorderRadius.circular(RidingRadius.sheet),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Rumus Penyelesaian Algoritma A*',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: palette.cardAltBg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'f(n) = g(n) + h(n)',
                        style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                          color: palette.brandPrimary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '• Peta geografis asli khusus wilayah Kota Serang & Kabupaten Serang.\n'
                        '• g(n): akumulasi jarak Haversine (km) berbobot lalu lintas dari Start State ke simpul n.\n'
                        '• h(n): estimasi heuristik garis lurus Haversine (km) menuju Goal State aktif.\n'
                        '• Graf & jumlah halaman langkah berubah otomatis setiap kali Goal State berbeda dipilih.',
                        style: Theme.of(ctx).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                GlowActionButton(
                  label: 'Buka Graf Rute A*',
                  icon: Icons.hub_rounded,
                  backgroundColor: palette.brandPrimary,
                  foregroundColor: palette.onBrandPrimary,
                  enableGlow: false,
                  expandWidth: true,
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    widget.controller.openAStarUOGraph();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _confirmClearHistory(BuildContext context) async {
    final ctrl = widget.controller;
    if (ctrl.history.isEmpty) {
      TopToast.show(
        context,
        message: 'Riwayat penjelajahan sudah kosong.',
        type: TopToastType.info,
      );
      return;
    }

    final palette = context.palette;
    final hasNonSaved = ctrl.history.any(
      (e) => e.status != HistoryEntryStatus.tersimpan,
    );
    final hasSaved = ctrl.history.any(
      (e) => e.status == HistoryEntryStatus.tersimpan,
    );

    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: palette.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            'Hapus Riwayat Penjelajahan?',
            style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
              fontFamily: 'BricolageGrotesque',
              fontWeight: FontWeight.w800,
            ),
          ),
          content: Text(
            hasSaved && hasNonSaved
                ? 'Apa Anda yakin ingin menghapus riwayat ini? Pilih hapus penjelajahan saja agar rute tersimpan tetap aman, atau hapus semua secara permanen.'
                : 'Apa Anda yakin ingin menghapus seluruh riwayat ini secara permanen?',
            style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
              color: palette.textSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('cancel'),
              child: Text(
                'Batal',
                style: TextStyle(color: palette.textMuted),
              ),
            ),
            if (hasNonSaved && hasSaved)
              TextButton(
                onPressed: () => Navigator.of(ctx).pop('keep_saved'),
                child: Text(
                  'Hapus Penjelajahan',
                  style: TextStyle(
                    color: palette.brandPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: palette.statusDanger,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => Navigator.of(ctx).pop('all'),
              child: const Text('Hapus Semua'),
            ),
          ],
        );
      },
    );

    if (!context.mounted || choice == null || choice == 'cancel') return;

    final keepSaved = choice == 'keep_saved';
    final removed = ctrl.clearHistory(keepSaved: keepSaved);
    if (removed > 0) {
      TopToast.show(
        context,
        message: keepSaved
            ? '$removed riwayat penjelajahan berhasil terhapus.'
            : '$removed riwayat perjalanan berhasil terhapus.',
        type: TopToastType.deleted,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final ctrl = widget.controller;
    final rider = ctrl.rider;

    return Scaffold(
      backgroundColor: palette.canvasBg,
      body: SafeArea(
        bottom: false,
        child: AnimatedBuilder(
          animation: ctrl,
          builder: (context, _) {
            return LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final isCompact = width < 600;
                final maxW = width >= 920 ? 840.0 : width;

                return Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    width: maxW,
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        isCompact ? 16 : 24,
                        16,
                        isCompact ? 16 : 24,
                        FloatingGlassNavbar.reservedBottomSpace(context),
                      ),
                      child: FadeTransition(
                        opacity: _entranceController,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Clean Header Row (After Reference)
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Pengaturan',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineMedium
                                        ?.copyWith(
                                          fontFamily: 'BricolageGrotesque',
                                          fontSize: isCompact ? 24 : 28,
                                        ),
                                  ),
                                ),
                                AnimatedThemeToggleButton(
                                  isDarkMode: ctrl.isDarkMode,
                                  onToggle: ctrl.toggleThemeMode,
                                  size: 42,
                                  iconSize: 20,
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),

                            // Kartu Profil Putih Mengambang (After Reference)
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: palette.cardBg,
                                borderRadius: BorderRadius.circular(20),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(
                                      alpha: palette.isDark ? 0.24 : 0.04,
                                    ),
                                    blurRadius: 16,
                                    offset: const Offset(0, 5),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 54,
                                    height: 54,
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [
                                          Color(0xFF014BAA),
                                          Color(0xFF052659),
                                        ],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      ),
                                      shape: BoxShape.circle,
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      rider.initials,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            fontFamily: 'Syne',
                                            color: Colors.white,
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          rider.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                fontSize: 16.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${rider.vehicleModel} · ${rider.plateNumber}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                fontSize: 12.5,
                                                color: palette.textMuted,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: palette.cardAltBg,
                                      borderRadius: BorderRadius.circular(
                                        RidingRadius.pill,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.star_rounded,
                                          size: 14,
                                          color: palette.statusWarning,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          '${rider.rating}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelLarge
                                              ?.copyWith(
                                                fontSize: 12,
                                                color: palette.textPrimary,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // Grup 1: Akun & Rider
                            const SizedBox(height: 20),
                            const _SectionLabel(title: 'Akun & Rider'),
                            const SizedBox(height: 8),
                            _GroupedSettingsCard(
                              children: [
                                _SettingsActionRow(
                                  icon: Icons.person_outline_rounded,
                                  title: 'Kelola Profil Rider',
                                  trailingValue: '${ctrl.completedRidesCount} selesai',
                                  onTap: () => _showRiderProfileSheet(context),
                                ),
                                _SettingsActionRow(
                                  icon: Icons.bookmark_border_rounded,
                                  title: 'Riwayat & Rute Tersimpan',
                                  trailingValue: '${ctrl.history.length} rute',
                                  onTap: () =>
                                      ctrl.setTab(AppViewTab.history),
                                ),
                                _SettingsActionRow(
                                  icon: Icons.delete_sweep_outlined,
                                  title: 'Hapus Riwayat Penjelajahan',
                                  trailingValue: ctrl.history.isEmpty
                                      ? 'Kosong'
                                      : '${ctrl.history.length} data',
                                  onTap: () => _confirmClearHistory(context),
                                ),
                                _SettingsActionRow(
                                  icon: Icons.notifications_none_rounded,
                                  title: 'Notifikasi Lalu Lintas',
                                  trailingValue: ctrl.notificationsEnabled
                                      ? 'Aktif'
                                      : 'Mati',
                                  onTap: () => ctrl.setNotificationsEnabled(
                                    !ctrl.notificationsEnabled,
                                  ),
                                ),
                              ],
                            ),

                            // Grup 2: Preferensi & Algoritma A*
                            const SizedBox(height: 20),
                            const _SectionLabel(
                              title: 'Preferensi & Algoritma A*',
                            ),
                            const SizedBox(height: 8),
                            _GroupedSettingsCard(
                              children: [
                                _SettingsActionRow(
                                  icon: Icons.contrast_rounded,
                                  title: 'Tema Tampilan',
                                  trailingValue:
                                      ctrl.isDarkMode ? 'Gelap' : 'Terang',
                                  onTap: ctrl.toggleThemeMode,
                                ),
                                _SettingsActionRow(
                                  icon: Icons.slow_motion_video_rounded,
                                  title: 'Kecepatan Pencarian A*',
                                  trailingValue: ctrl.searchSpeed.label,
                                  onTap: _cycleSearchSpeed,
                                ),
                                _SettingsActionRow(
                                  icon: Icons.speed_rounded,
                                  title: 'Kecepatan Simulasi Rider',
                                  trailingValue: ctrl.simulationSpeed.label,
                                  onTap: _cycleSimulationSpeed,
                                ),
                                _SettingsActionRow(
                                  icon: Icons.functions_rounded,
                                  title: 'Panel Rumus & Langkah A*',
                                  trailingValue: ctrl.showFormulaPanel
                                      ? 'Tampil'
                                      : 'Sembunyi',
                                  onTap: ctrl.toggleFormulaPanel,
                                ),
                                _SettingsActionRow(
                                  icon: Icons.alt_route_rounded,
                                  title: 'Cabang Evaluasi A* di Peta',
                                  trailingValue: ctrl.showSearchOverlay
                                      ? 'Aktif'
                                      : 'Mati',
                                  onTap: ctrl.toggleSearchOverlay,
                                ),
                              ],
                            ),

                            // Grup 3: Peta & Sistem
                            const SizedBox(height: 20),
                            const _SectionLabel(title: 'Peta & Sistem'),
                            const SizedBox(height: 8),
                            _GroupedSettingsCard(
                              children: [
                                _SettingsSwitchRow(
                                  icon: Icons.u_turn_right_rounded,
                                  title: 'Mode 1 Arah (One-Way Routing)',
                                  subtitle: ctrl.isOneWayMode
                                      ? 'Aktif · Mengikuti aturan arah arus jalan satu arah.'
                                      : 'Nonaktif · Ruas jalan dievaluasi bebas dua arah.',
                                  value: ctrl.isOneWayMode,
                                  onChanged: ctrl.setOneWayMode,
                                ),
                                _SettingsSwitchRow(
                                  icon: Icons.two_wheeler_rounded,
                                  title: 'Aktifkan Jalan Tikus (Khusus Motor)',
                                  subtitle: ctrl.isJalanTikusMode
                                      ? 'Aktif · A* membuka gang tembus & jalur pintas permukiman khusus motor.'
                                      : 'Nonaktif · A* hanya memakai jalan raya utama/umum.',
                                  value: ctrl.isJalanTikusMode,
                                  onChanged: ctrl.setJalanTikusMode,
                                ),
                                _SettingsActionRow(
                                  icon: Icons.gps_fixed_rounded,
                                  title: 'Kamera Ikuti Rider',
                                  trailingValue: ctrl.isFollowingRider
                                      ? 'Otomatis'
                                      : 'Manual',
                                  onTap: () => ctrl.setFollowingRider(
                                    !ctrl.isFollowingRider,
                                  ),
                                ),
                                _SettingsActionRow(
                                  icon: Icons.layers_clear_rounded,
                                  title: 'Hambatan Jalan',
                                  trailingValue: ctrl.isNoObstaclesMode
                                      ? 'Mati (Bersih)'
                                      : 'Aktif',
                                  onTap: ctrl.toggleNoObstaclesMode,
                                ),
                                _SettingsActionRow(
                                  icon: Icons.traffic_rounded,
                                  title: 'Mode Edit Hambatan Jalan',
                                  trailingValue: ctrl.isEditObstaclesMode
                                      ? 'Aktif'
                                      : 'Mati',
                                  onTap: ctrl.toggleEditObstaclesMode,
                                ),
                                _SettingsActionRow(
                                  icon: Icons.restart_alt_rounded,
                                  title: 'Reset ke Alun-Alun Serang',
                                  onTap: () {
                                    ctrl.resetToHub();
                                    TopToast.show(
                                      context,
                                      message:
                                          'Posisi rider dikembalikan ke Alun-Alun Kota Serang.',
                                      type: TopToastType.info,
                                    );
                                  },
                                ),
                                _SettingsActionRow(
                                  icon: Icons.shuffle_rounded,
                                  title: 'Acak Lalu Lintas & Buka Peta',
                                  onTap: () {
                                    ctrl.regenerateMap();
                                    ctrl.setTab(AppViewTab.mapDashboard);
                                  },
                                ),
                                _SettingsActionRow(
                                  icon: Icons.menu_book_rounded,
                                  title: 'Penjelasan Algoritma A* & Goal State',
                                  trailingValue: 'Haversine',
                                  onTap: () => showAStarExplanationModal(
                                    context,
                                    ctrl,
                                  ),
                                ),
                                _SettingsActionRow(
                                  icon: Icons.info_outline_rounded,
                                  title: 'Ringkasan Rumus A* Dinamis',
                                  trailingValue: 'f = g + h',
                                  onTap: () => _showFormulaInfoSheet(context),
                                ),
                              ],
                            ),
                          ],
                        ),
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Text(
        title,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: palette.textMuted,
        ),
      ),
    );
  }
}

class _GroupedSettingsCard extends StatelessWidget {
  const _GroupedSettingsCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: palette.isDark ? 0.24 : 0.04,
            ),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (int i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(
                height: 1,
                thickness: 1,
                indent: 52,
                endIndent: 16,
                color: palette.cardBorder.withValues(
                  alpha: palette.isDark ? 0.55 : 0.72,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _SettingsActionRow extends StatelessWidget {
  const _SettingsActionRow({
    required this.icon,
    required this.title,
    required this.onTap,
    this.trailingValue,
  });

  final IconData icon;
  final String title;
  final String? trailingValue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: palette.textSecondary,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      fontSize: 14.2,
                      fontWeight: FontWeight.w600,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
                if (trailingValue != null) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 0,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 118),
                      child: Text(
                        trailingValue!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: palette.textMuted,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                Icon(
                  Icons.arrow_forward_rounded,
                  size: 16,
                  color: palette.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsSwitchRow extends StatelessWidget {
  const _SettingsSwitchRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: value
                      ? palette.brandPrimary.withValues(alpha: 0.14)
                      : palette.cardAltBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
                  size: 19,
                  color: value ? palette.brandPrimary : palette.textSecondary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        height: 1.35,
                        color: palette.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Switch.adaptive(
                value: value,
                activeThumbColor: palette.onBrandPrimary,
                activeTrackColor: palette.brandPrimary,
                onChanged: onChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
