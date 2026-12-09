import 'package:material_ui/material_ui.dart';

import '../controllers/navigation_controller.dart';
import '../core/theme/app_theme.dart';
import '../models/ride_state.dart';
import '../widgets/common/floating_glass_navbar.dart';
import '../widgets/common/glow_button.dart';
import '../widgets/common/top_toast.dart';

/// Halaman Riwayat Perjalanan & Rute Tersimpan dengan tata letak bersih bergaya
/// kartu ringkas berbatas garis putus-putus, bilah pencarian pil, dan filter status.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.controller,
  });

  final NavigationController controller;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  HistoryEntryStatus? _selectedStatus;
  bool _selectionMode = false;
  final Set<String> _selectedKeys = <String>{};

  String _entryKey(RideHistoryEntry entry) =>
      '${entry.idCode}_${entry.completedAt.microsecondsSinceEpoch}';

  void _toggleSelectionMode({RideHistoryEntry? initialEntry}) {
    setState(() {
      if (_selectionMode && initialEntry == null) {
        _selectionMode = false;
        _selectedKeys.clear();
      } else {
        _selectionMode = true;
        if (initialEntry != null) {
          _selectedKeys.add(_entryKey(initialEntry));
        }
      }
    });
  }

  void _toggleEntrySelected(RideHistoryEntry entry) {
    final key = _entryKey(entry);
    setState(() {
      if (_selectedKeys.contains(key)) {
        _selectedKeys.remove(key);
        if (_selectedKeys.isEmpty) {
          _selectionMode = false;
        }
      } else {
        _selectedKeys.add(key);
      }
    });
  }

  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime dt) {
    final m = _months[(dt.month - 1).clamp(0, 11)];
    return '$m ${dt.day}, ${dt.year}';
  }

  List<RideHistoryEntry> _filteredEntries(List<RideHistoryEntry> all) {
    final q = _query.trim().toLowerCase();
    return all.where((entry) {
      if (_selectedStatus != null && entry.status != _selectedStatus) {
        return false;
      }
      if (q.isEmpty) return true;
      return entry.destinationName.toLowerCase().contains(q) ||
          entry.subtitle.toLowerCase().contains(q) ||
          entry.idCode.toLowerCase().contains(q) ||
          entry.status.label.toLowerCase().contains(q);
    }).toList(growable: false);
  }

  Future<bool> _confirmDeleteSingleDialog(
    BuildContext context,
    RideHistoryEntry entry,
  ) async {
    final palette = context.palette;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: palette.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            'Hapus Riwayat?',
            style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
              fontFamily: 'BricolageGrotesque',
              fontWeight: FontWeight.w800,
            ),
          ),
          content: Text(
            'Apa Anda yakin ingin menghapus riwayat "${entry.destinationName}" ini?',
            style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
              color: palette.textSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(
                'Batal',
                style: TextStyle(color: palette.textMuted),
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
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Hapus'),
            ),
          ],
        );
      },
    );
    return confirmed == true;
  }

  Future<void> _confirmAndDeleteSingleEntry(
    BuildContext context,
    NavigationController ctrl,
    RideHistoryEntry entry,
  ) async {
    final confirmed = await _confirmDeleteSingleDialog(context, entry);
    if (!context.mounted || !confirmed) return;
    _performDeleteSingleEntry(context, ctrl, entry);
  }

  void _performDeleteSingleEntry(
    BuildContext context,
    NavigationController ctrl,
    RideHistoryEntry entry,
  ) {
    final removedIndex = ctrl.deleteHistoryEntry(entry);
    if (removedIndex < 0) return;
    _selectedKeys.remove(_entryKey(entry));
    TopToast.show(
      context,
      message: 'Berhasil terhapus: "${entry.destinationName}"',
      type: TopToastType.deleted,
      actionLabel: 'Urungkan',
      onAction: () {
        ctrl.restoreHistoryEntry(entry, index: removedIndex);
        if (context.mounted) {
          TopToast.show(
            context,
            message: 'Berhasil dikembalikan: "${entry.destinationName}"',
            type: TopToastType.success,
          );
        }
      },
    );
  }

  Future<void> _confirmAndDeleteSelected(
    BuildContext context,
    NavigationController ctrl,
    List<RideHistoryEntry> allEntries,
  ) async {
    final selectedEntries = allEntries
        .where((e) => _selectedKeys.contains(_entryKey(e)))
        .toList(growable: false);
    if (selectedEntries.isEmpty) return;

    final palette = context.palette;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: palette.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            'Hapus ${selectedEntries.length} Riwayat?',
            style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
              fontFamily: 'BricolageGrotesque',
              fontWeight: FontWeight.w800,
            ),
          ),
          content: Text(
            'Apa Anda yakin ingin menghapus ${selectedEntries.length} riwayat yang dipilih ini secara permanen?',
            style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
              color: palette.textSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(
                'Batal',
                style: TextStyle(color: palette.textMuted),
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
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text('Hapus (${selectedEntries.length})'),
            ),
          ],
        );
      },
    );

    if (!context.mounted || confirmed != true) return;

    final removed = ctrl.deleteHistoryEntries(selectedEntries);
    setState(() {
      _selectedKeys.clear();
      _selectionMode = false;
    });
    if (removed > 0) {
      TopToast.show(
        context,
        message: '$removed riwayat berhasil terhapus.',
        type: TopToastType.deleted,
      );
    }
  }

  Future<void> _showClearHistoryDialog(
    BuildContext context,
    NavigationController ctrl,
  ) async {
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
    final count = ctrl.clearHistory(keepSaved: keepSaved);
    if (count > 0) {
      setState(() {
        _selectedKeys.clear();
        _selectionMode = false;
      });
      TopToast.show(
        context,
        message: keepSaved
            ? '$count riwayat penjelajahan berhasil terhapus.'
            : '$count riwayat perjalanan berhasil terhapus.',
        type: TopToastType.deleted,
      );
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
            final allEntries = ctrl.history;
            final visibleEntries = _filteredEntries(allEntries);

            return LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final isCompact = width < 600;
                final maxW = width >= 920 ? 920.0 : width;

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
                          // Judul + Jumlah Rute + Tombol Hapus Riwayat
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 2,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      'Riwayat Perjalanan',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineMedium
                                          ?.copyWith(
                                            fontFamily: 'BricolageGrotesque',
                                            fontSize: isCompact ? 23 : 28,
                                            letterSpacing: -0.55,
                                          ),
                                    ),
                                    Text(
                                      '${allEntries.length} Rute',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            color: palette.textMuted,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              if (allEntries.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: _toggleSelectionMode,
                                    borderRadius: BorderRadius.circular(
                                      RidingRadius.pill,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 7,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _selectionMode
                                            ? palette.brandPrimary
                                            : palette.brandPrimary.withValues(
                                                alpha: palette.isDark
                                                    ? 0.20
                                                    : 0.10,
                                              ),
                                        borderRadius: BorderRadius.circular(
                                          RidingRadius.pill,
                                        ),
                                        border: Border.all(
                                          color: palette.brandPrimary
                                              .withValues(alpha: 0.36),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            _selectionMode
                                                ? Icons.close_rounded
                                                : Icons.checklist_rounded,
                                            size: 15,
                                            color: _selectionMode
                                                ? palette.onBrandPrimary
                                                : palette.brandPrimary,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            _selectionMode ? 'Batal' : 'Pilih',
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelLarge
                                                ?.copyWith(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                  color: _selectionMode
                                                      ? palette.onBrandPrimary
                                                      : palette.brandPrimary,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                if (!_selectionMode) ...[
                                  const SizedBox(width: 6),
                                  Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      onTap: () => _showClearHistoryDialog(
                                        context,
                                        ctrl,
                                      ),
                                      borderRadius: BorderRadius.circular(
                                        RidingRadius.pill,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 11,
                                          vertical: 7,
                                        ),
                                        decoration: BoxDecoration(
                                          color: palette.statusDanger
                                              .withValues(
                                                alpha: palette.isDark
                                                    ? 0.20
                                                    : 0.10,
                                              ),
                                          borderRadius: BorderRadius.circular(
                                            RidingRadius.pill,
                                          ),
                                          border: Border.all(
                                            color: palette.statusDanger
                                                .withValues(alpha: 0.34),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.delete_sweep_rounded,
                                              size: 16,
                                              color: palette.statusDanger,
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              'Hapus',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelLarge
                                                  ?.copyWith(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w700,
                                                    color: palette.statusDanger,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ],
                          ),
                          if (_selectionMode && visibleEntries.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: palette.cardBg,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: palette.brandPrimary.withValues(
                                    alpha: 0.38,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.check_circle_outline_rounded,
                                    size: 18,
                                    color: palette.brandPrimary,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '${_selectedKeys.length} riwayat dipilih',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      setState(() {
                                        final allVisibleSelected =
                                            visibleEntries.every(
                                              (e) => _selectedKeys.contains(
                                                _entryKey(e),
                                              ),
                                            );
                                        if (allVisibleSelected) {
                                          _selectedKeys.clear();
                                        } else {
                                          for (final e in visibleEntries) {
                                            _selectedKeys.add(_entryKey(e));
                                          }
                                        }
                                      });
                                    },
                                    child: Text(
                                      visibleEntries.every(
                                            (e) => _selectedKeys.contains(
                                              _entryKey(e),
                                            ),
                                          )
                                          ? 'Kosongkan'
                                          : 'Pilih Semua',
                                      style: TextStyle(
                                        color: palette.brandPrimary,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: palette.statusDanger,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    onPressed: _selectedKeys.isEmpty
                                        ? null
                                        : () => _confirmAndDeleteSelected(
                                            context,
                                            ctrl,
                                            allEntries,
                                          ),
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 16,
                                    ),
                                    label: Text(
                                      'Hapus (${_selectedKeys.length})',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          // Search Pill Bar
                          Container(
                            decoration: BoxDecoration(
                              color: palette.cardBg,
                              borderRadius: BorderRadius.circular(
                                RidingRadius.pill,
                              ),
                              border: Border.all(
                                color: palette.cardBorder.withValues(
                                  alpha: 0.7,
                                ),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: palette.isDark ? 0.20 : 0.035,
                                  ),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: TextField(
                              controller: _searchController,
                              onChanged: (v) => setState(() => _query = v),
                              style: Theme.of(context).textTheme.bodyLarge,
                              decoration: InputDecoration(
                                hintText:
                                    'Cari riwayat Goal State atau rute tersimpan...',
                                hintStyle: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(color: palette.textMuted),
                                prefixIcon: Icon(
                                  Icons.search_rounded,
                                  color: palette.textMuted,
                                ),
                                suffixIcon: _query.isNotEmpty
                                    ? IconButton(
                                        tooltip: 'Hapus Kata Kunci',
                                        onPressed: () {
                                          _searchController.clear();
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
                                  horizontal: 16,
                                  vertical: 14,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          // Horizontal Status Filter Pills
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _StatusFilterChip(
                                  label: 'Semua',
                                  selected: _selectedStatus == null,
                                  onTap: () =>
                                      setState(() => _selectedStatus = null),
                                ),
                                const SizedBox(width: 8),
                                _StatusFilterChip(
                                  label: 'Tersimpan',
                                  selected:
                                      _selectedStatus ==
                                      HistoryEntryStatus.tersimpan,
                                  onTap: () => setState(
                                    () => _selectedStatus =
                                        HistoryEntryStatus.tersimpan,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _StatusFilterChip(
                                  label: 'Selesai',
                                  selected:
                                      _selectedStatus ==
                                      HistoryEntryStatus.selesai,
                                  onTap: () => setState(
                                    () => _selectedStatus =
                                        HistoryEntryStatus.selesai,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _StatusFilterChip(
                                  label: 'Graf A*',
                                  selected:
                                      _selectedStatus ==
                                      HistoryEntryStatus.grafAStar,
                                  onTap: () => setState(
                                    () => _selectedStatus =
                                        HistoryEntryStatus.grafAStar,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (visibleEntries.isEmpty)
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
                                    allEntries.isEmpty
                                        ? 'Belum ada riwayat penjelajahan'
                                        : 'Belum ada riwayat pada filter ini',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    allEntries.isEmpty
                                        ? 'Selesaikan perjalanan di Peta A* atau simpan Goal State favorit. Data otomatis tersimpan meski aplikasi ditutup.'
                                        : 'Simpan Goal State favorit dari menu Cari atau selesaikan perjalanan di Peta A*.',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(color: palette.textMuted),
                                  ),
                                  const SizedBox(height: 14),
                                  Wrap(
                                    spacing: 10,
                                    runSpacing: 8,
                                    children: [
                                      if (allEntries.isNotEmpty)
                                        GlowActionButton(
                                          label: 'Tampilkan Semua',
                                          backgroundColor: palette.brandPrimary,
                                          foregroundColor:
                                              palette.onBrandPrimary,
                                          enableGlow: false,
                                          onPressed: () {
                                            _searchController.clear();
                                            setState(() {
                                              _query = '';
                                              _selectedStatus = null;
                                            });
                                          },
                                        )
                                      else
                                        GlowActionButton(
                                          label: 'Buka Peta A*',
                                          icon: Icons.explore_rounded,
                                          backgroundColor: palette.brandPrimary,
                                          foregroundColor:
                                              palette.onBrandPrimary,
                                          enableGlow: false,
                                          onPressed: () => ctrl.setTab(
                                            AppViewTab.mapDashboard,
                                          ),
                                        ),
                                      GlowActionButton(
                                        label: 'Cari Goal State',
                                        icon: Icons.search_rounded,
                                        backgroundColor: palette.cardAltBg,
                                        foregroundColor: palette.textPrimary,
                                        enableGlow: false,
                                        onPressed: () =>
                                            ctrl.setTab(AppViewTab.search),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            )
                          else
                            for (final entry in visibleEntries) ...[
                              Dismissible(
                                key: ValueKey(_entryKey(entry)),
                                direction: _selectionMode
                                    ? DismissDirection.none
                                    : DismissDirection.endToStart,
                                confirmDismiss: (_) =>
                                    _confirmDeleteSingleDialog(context, entry),
                                onDismissed: (_) => _performDeleteSingleEntry(
                                  context,
                                  ctrl,
                                  entry,
                                ),
                                background: Container(
                                  alignment: Alignment.centerRight,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                  ),
                                  decoration: BoxDecoration(
                                    color: palette.statusDanger,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.delete_outline_rounded,
                                        color: Colors.white,
                                        size: 20,
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        'Hapus',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                child: GestureDetector(
                                  onLongPress: () => _toggleSelectionMode(
                                    initialEntry: entry,
                                  ),
                                  child: _HistoryRouteCard(
                                    entry: entry,
                                    formattedDate: _formatDate(
                                      entry.completedAt,
                                    ),
                                    selectionMode: _selectionMode,
                                    isSelected: _selectedKeys.contains(
                                      _entryKey(entry),
                                    ),
                                    onTap: () {
                                      if (_selectionMode) {
                                        _toggleEntrySelected(entry);
                                      } else {
                                        ctrl.openHistoryEntryInMap(entry);
                                      }
                                    },
                                    onDelete: () =>
                                        _confirmAndDeleteSingleEntry(
                                          context,
                                          ctrl,
                                          entry,
                                        ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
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

class _StatusFilterChip extends StatelessWidget {
  const _StatusFilterChip({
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
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? palette.brandPrimary : palette.cardAltBg,
            borderRadius: BorderRadius.circular(RidingRadius.pill),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? palette.onBrandPrimary : palette.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _HistoryRouteCard extends StatelessWidget {
  const _HistoryRouteCard({
    required this.entry,
    required this.formattedDate,
    required this.onTap,
    required this.onDelete,
    this.selectionMode = false,
    this.isSelected = false,
  });

  final RideHistoryEntry entry;
  final String formattedDate;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final bool selectionMode;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    final (Color badgeColor, IconData leadIcon) = switch (entry.status) {
      HistoryEntryStatus.selesai => (
        palette.statusSuccess,
        Icons.route_rounded,
      ),
      HistoryEntryStatus.tersimpan => (
        palette.brandPrimary,
        Icons.bookmark_rounded,
      ),
      HistoryEntryStatus.grafAStar => (
        palette.statusWarning,
        Icons.hub_rounded,
      ),
    };

    final metricLabel = entry.isAStarGraph
        ? '${entry.estimatedMinutes.toStringAsFixed(0)} mnt'
        : '${entry.distanceKm.toStringAsFixed(1)} km';

    return HoverGlowContainer(
      glowColor: palette.royalBlue,
      backgroundColor: isSelected
          ? palette.brandPrimary.withValues(alpha: palette.isDark ? 0.16 : 0.06)
          : palette.cardBg,
      borderColor: isSelected
          ? palette.brandPrimary
          : palette.cardBorder.withValues(alpha: 0.7),
      borderRadius: const BorderRadius.all(Radius.circular(20)),
      enableGlow: false,
      baseShadows: [
        BoxShadow(
          color: Colors.black.withValues(alpha: palette.isDark ? 0.24 : 0.045),
          blurRadius: 16,
          offset: const Offset(0, 5),
        ),
      ],
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Baris Atas: Checkbox (saat mode pilih) + Ikon Bulat + Nama Tujuan & Subjudul + Angka Jarak/Waktu
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (selectionMode) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 9, right: 10),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? palette.brandPrimary
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isSelected
                            ? palette.brandPrimary
                            : palette.textMuted.withValues(alpha: 0.6),
                        width: 1.8,
                      ),
                    ),
                    child: isSelected
                        ? Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: palette.onBrandPrimary,
                          )
                        : null,
                  ),
                ),
              ],
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: palette.cardAltBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  leadIcon,
                  size: 19,
                  color: badgeColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.destinationName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      entry.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        color: palette.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    metricLabel,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontFamily: 'BricolageGrotesque',
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${entry.evaluatedBranches} simpang',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: 10.5,
                      color: palette.textMuted,
                    ),
                  ),
                ],
              ),
            ],
          ),
          // Pemisah Garis Putus-Putus Halus (seperti contoh referensi)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: CustomPaint(
              size: const Size(double.infinity, 1),
              painter: _DashedLinePainter(color: palette.cardBorder),
            ),
          ),
          // Baris Bawah: Kode Rute + Pil Status Berwarna + Tanggal
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.receipt_long_outlined,
                          size: 15,
                          color: palette.textMuted,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          entry.idCode,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(RidingRadius.pill),
                      ),
                      child: Text(
                        entry.status.label,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: badgeColor,
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      formattedDate,
                      maxLines: 1,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        color: palette.textMuted,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Tooltip(
                      message: 'Hapus Riwayat',
                      child: InkWell(
                        onTap: onDelete,
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            Icons.delete_outline_rounded,
                            size: 16,
                            color: palette.statusDanger.withValues(alpha: 0.85),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (entry.formulaSummary != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: palette.cardAltBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.functions_rounded,
                    size: 14,
                    color: palette.brandPrimary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      entry.formulaSummary!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 14,
                    color: palette.brandPrimary,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  const _DashedLinePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.1;
    const dashWidth = 4.0;
    const dashSpace = 4.0;
    double x = 0.0;
    while (x < size.width) {
      canvas.drawLine(Offset(x, 0), Offset(x + dashWidth, 0), paint);
      x += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter oldDelegate) =>
      oldDelegate.color != color;
}
