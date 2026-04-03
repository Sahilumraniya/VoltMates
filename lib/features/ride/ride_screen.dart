import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../services/ble_service.dart';
import 'providers/ride_provider.dart';

class RideScreen extends ConsumerWidget {
  const RideScreen({super.key});

  String _formatDuration(Duration d) {
    String twoDigits(int n) => n.toString().padLeft(2, "0");
    return "${twoDigits(d.inHours)}:${twoDigits(d.inMinutes.remainder(60))}:${twoDigits(d.inSeconds.remainder(60))}";
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ride = ref.watch(rideProvider);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: Text('Active Ride', style: GoogleFonts.inter(color: Theme.of(context).colorScheme.onSurface, fontSize: 18, fontWeight: FontWeight.w700)),
        leading: BackButton(color: Theme.of(context).colorScheme.onSurface),
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 24.0),
        child: Column(
          children: [
            const SizedBox(height: 10),
            if (!ride.isRiding)
              _buildInactiveState(context)
            else
              _buildActiveState(ride, context, ref),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildInactiveState(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 80),
      padding: const EdgeInsets.all(40),
      width: double.infinity,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(32),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 30, offset: const Offset(0, 10))],
      ),
      child: Column(
        children: [
          Icon(Icons.radar_rounded, size: 80, color: AppColors.primary.withValues(alpha: 0.1)),
          const SizedBox(height: 24),
          Text('Searching for EV...', style: GoogleFonts.inter(color: Theme.of(context).colorScheme.onSurface, fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Text('Pair with your vehicle to initialize the live data telemetry stream.', 
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6), fontSize: 14, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _buildActiveState(RideState ride, BuildContext context, WidgetRef ref) {
    return Column(
      children: [
        _buildSpeedCircle(ride.currentSpeedKmh, context),
        const SizedBox(height: 32),
        Row(
          children: [
            Expanded(child: _buildMetricTile('Trip Dist.', ride.distanceKm.toStringAsFixed(2), 'KM', Icons.map_outlined, context)),
            const SizedBox(width: 16),
            Expanded(child: _buildMetricTile('Duration', _formatDuration(ride.duration), '', Icons.timer_outlined, context)),
          ],
        ),
        const SizedBox(height: 24),
        _buildSystemLog(ride.evRawData, context),
        const SizedBox(height: 32),
        _buildActionButtons(ref),
      ],
    );
  }

  Widget _buildSpeedCircle(double speed, BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(40),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.1), blurRadius: 40, offset: const Offset(0, 20))],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: 220,
            height: 220,
            child: CustomPaint(
              painter: SpeedGaugePainter(
                percent: (speed / 100).clamp(0, 1),
                color: AppColors.primary,
                backgroundColor: Theme.of(context).scaffoldBackgroundColor,
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('CURRENT', style: GoogleFonts.inter(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.4), fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 2)),
              const SizedBox(height: 4),
              Text(speed.toInt().toString(), style: GoogleFonts.inter(fontSize: 80, fontWeight: FontWeight.w900, color: Theme.of(context).colorScheme.onSurface, height: 1.1)),
              Text('KM/H', style: GoogleFonts.inter(fontSize: 16, color: AppColors.primary, fontWeight: FontWeight.w800, letterSpacing: 2)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricTile(String label, String value, String unit, IconData icon, BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.primary, size: 24),
          const SizedBox(height: 16),
          Text(label, style: GoogleFonts.inter(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6), fontSize: 12, fontWeight: FontWeight.w500)),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(value, style: GoogleFonts.inter(color: Theme.of(context).colorScheme.onSurface, fontSize: 24, fontWeight: FontWeight.w700)),
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 4),
                Text(unit, style: GoogleFonts.inter(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6), fontSize: 12, fontWeight: FontWeight.w500)),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSystemLog(String rawData, BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('VEHICLE_LOG_STREAM', style: GoogleFonts.inter(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.4), fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor, borderRadius: BorderRadius.circular(12)),
            child: Text(rawData, style: GoogleFonts.jetBrainsMono(color: AppColors.primary.withValues(alpha: 0.7), fontSize: 12, fontWeight: FontWeight.w500)),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons(WidgetRef ref) {
    return Column(
      children: [
        ElevatedButton.icon(
          onPressed: () => ref.read(rideProvider.notifier).toggleNavigation(18.5204, 73.8567),
          icon: const Icon(Icons.near_me_rounded),
          label: const Text('Initialize Navigation'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => ref.read(bleServiceProvider).sendAlertData([0x0A, 0xFF, 0x01]),
          icon: const Icon(Icons.radar_rounded),
          label: const Text('Send System Ping'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 56),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            side: const BorderSide(color: AppColors.primary),
            foregroundColor: AppColors.primary,
          ),
        ),
      ],
    );
  }
}

class SpeedGaugePainter extends CustomPainter {
  final double percent;
  final Color color;
  final Color backgroundColor;

  SpeedGaugePainter({required this.percent, required this.color, required this.backgroundColor});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    const startAngle = math.pi * 0.75;
    const totalAngle = math.pi * 1.5;

    // Track
    final bgPaint = Paint()
      ..color = color.withValues(alpha: 0.1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), startAngle, totalAngle, false, bgPaint);

    // Progress
    final progressPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      totalAngle * percent,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
