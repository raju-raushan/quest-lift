import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

class ShimmerSkeleton extends StatelessWidget {
  final double width;
  final double height;
  final double borderRadius;

  const ShimmerSkeleton({
    super.key,
    required this.width,
    required this.height,
    this.borderRadius = 8,
  });

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: Colors.white.withValues(alpha: 0.05),
      highlightColor: Colors.white.withValues(alpha: 0.1),
      period: const Duration(milliseconds: 1500),
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(borderRadius),
        ),
      ),
    );
  }
}

class SecurityProtocolSkeleton extends StatelessWidget {
  const SecurityProtocolSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(22.0),
      decoration: BoxDecoration(
        color: const Color(0xFF161622).withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        children: [
          const ShimmerSkeleton(width: 50, height: 50, borderRadius: 14),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                ShimmerSkeleton(width: 120, height: 14, borderRadius: 4),
                SizedBox(height: 8),
                ShimmerSkeleton(width: 80, height: 10, borderRadius: 2),
              ],
            ),
          ),
          const ShimmerSkeleton(width: 24, height: 24, borderRadius: 12),
        ],
      ),
    );
  }
}

class DashboardSkeleton extends StatelessWidget {
  const DashboardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Header Skeleton
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                ShimmerSkeleton(width: 150, height: 20, borderRadius: 4),
                SizedBox(height: 8),
                ShimmerSkeleton(width: 100, height: 14, borderRadius: 4),
              ],
            ),
            const ShimmerSkeleton(width: 40, height: 40, borderRadius: 20),
          ],
        ),
        const SizedBox(height: 40),
        // Stats Card Skeleton
        Container(
          height: 120,
          decoration: BoxDecoration(
            color: const Color(0xFF161622).withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: List.generate(3, (index) => Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                ShimmerSkeleton(width: 30, height: 30, borderRadius: 15),
                SizedBox(height: 8),
                ShimmerSkeleton(width: 40, height: 12, borderRadius: 2),
              ],
            )),
          ),
        ),
        const SizedBox(height: 32),
        // Sections
        ...List.generate(3, (index) => const SecurityProtocolSkeleton()),
      ],
    );
  }
}
