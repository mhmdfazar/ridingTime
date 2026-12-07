import 'package:material_ui/material_ui.dart';

import '../../controllers/navigation_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../models/ride_state.dart';

/// Pelacak vertikal 4-langkah status rute perjalanan rider (terinspirasi referensi tracking).
class RouteStatusStepper extends StatelessWidget {
  const RouteStatusStepper({
    super.key,
    required this.controller,
  });

  final NavigationController controller;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final phase = controller.phase;
        final result = controller.activeResult;
        final hasTarget = controller.selectedWaypoint != null;
        final hasValidRoute = result != null && result.found;

        final int currentStep;
        if (!hasTarget) {
          currentStep = 0;
        } else if (phase == RidePhase.searchingPath || !hasValidRoute) {
          currentStep = 1;
        } else if (phase == RidePhase.routeReady) {
          currentStep = 2;
        } else if (phase == RidePhase.riding || phase == RidePhase.paused) {
          currentStep = 3;
        } else if (phase == RidePhase.arrived) {
          currentStep = 4;
        } else {
          currentStep = 1;
        }

        final steps = [
          _StatusStepData(
            title: 'Goal State Dipilih',
            subtitle: hasTarget
                ? controller.selectedWaypoint!.name
                : 'Ketuk lokasi Goal State di peta',
            isDone: currentStep >= 1,
            isActive: currentStep == 0,
          ),
          _StatusStepData(
            title: 'Rute A* Optimal Dihitung',
            subtitle: hasValidRoute
                ? '${result.metrics.evaluatedBranches} simpang dicek · ${result.metrics.searchDurationMs.toStringAsFixed(2)} ms'
                : phase == RidePhase.searchingPath
                ? 'Menelusuri jalur bebas hambatan...'
                : 'Menunggu perhitungan jalur',
            isDone: currentStep >= 2,
            isActive: currentStep == 1,
          ),
          _StatusStepData(
            title: 'Pengendara Dalam Perjalanan',
            subtitle: phase == RidePhase.paused
                ? 'Simulasi dijeda sementara'
                : phase == RidePhase.riding
                ? 'Melaju menyusuri polyline A*'
                : currentStep >= 4
                ? 'Rute berhasil dilewati'
                : 'Tekan Mulai Perjalanan untuk bergerak',
            isDone: currentStep >= 4,
            isActive: currentStep == 3,
          ),
          _StatusStepData(
            title: 'Tiba di Goal State',
            subtitle: currentStep >= 4
                ? 'Pengendara sampai di Goal State ${controller.selectedWaypoint?.name ?? ""}'
                : 'Menunggu kedatangan pengendara',
            isDone: currentStep >= 4,
            isActive: false,
          ),
        ];

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: palette.cardBg,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: palette.isDark ? 0.24 : 0.045,
                ),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Status Rute',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontFamily: 'BricolageGrotesque',
                        fontSize: 14.5,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Langkah ${currentStep.clamp(1, 4)} dari 4',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: palette.textMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (int i = 0; i < steps.length; i++)
                _StepRow(
                  data: steps[i],
                  isLast: i == steps.length - 1,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _StatusStepData {
  const _StatusStepData({
    required this.title,
    required this.subtitle,
    required this.isDone,
    required this.isActive,
  });

  final String title;
  final String subtitle;
  final bool isDone;
  final bool isActive;
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.data,
    required this.isLast,
  });

  final _StatusStepData data;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final Color circleColor = data.isDone
        ? palette.statusSuccess
        : data.isActive
        ? palette.brandPrimary
        : palette.cardAltBg;
    final Color borderColor = data.isDone
        ? palette.statusSuccess
        : data.isActive
        ? palette.brandPrimary
        : palette.cardBorder;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: circleColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: borderColor, width: 1.5),
                ),
                child: data.isDone
                    ? const Icon(
                        Icons.check_rounded,
                        size: 14,
                        color: Colors.white,
                      )
                    : data.isActive
                    ? const Icon(
                        Icons.bolt_rounded,
                        size: 13,
                        color: Colors.white,
                      )
                    : null,
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 3),
                    color: data.isDone
                        ? palette.statusSuccess.withValues(alpha: 0.45)
                        : palette.cardBorder,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    data.title,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: (data.isDone || data.isActive)
                          ? FontWeight.w700
                          : FontWeight.w600,
                      color: (data.isDone || data.isActive)
                          ? palette.textPrimary
                          : palette.textMuted,
                    ),
                  ),
                  const SizedBox(height: 1.5),
                  Text(
                    data.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
