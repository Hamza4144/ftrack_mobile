import 'package:flutter/material.dart';

import '../models/order_job.dart';
import '../theme/app_theme.dart';

class OrderJobCard extends StatelessWidget {
  const OrderJobCard(
      {super.key,
      required this.job,
      required this.onTap,
      this.highlighted = false,
      this.stopLabel,
      this.legLabel});

  final OrderJob job;
  final VoidCallback onTap;
  final bool highlighted;
  final String? stopLabel;
  final String? legLabel;

  @override
  Widget build(BuildContext context) {
    final cash = job.isCashOnDelivery;
    final badge = stopLabel ?? (cash ? 'COD' : 'Prepaid');

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: highlighted ? const Color(0xFFFFFDFD) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
              color: highlighted ? AppTheme.brand : AppTheme.line,
              width: highlighted ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if ((legLabel ?? '').isNotEmpty) ...[
                  Text(
                    legLabel!,
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink),
                  ),
                  const SizedBox(height: 8),
                ],
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: cash ? AppTheme.brandSoft : AppTheme.successSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    child: Text(
                      badge.toUpperCase(),
                      style: TextStyle(
                        color: cash ? AppTheme.brand : AppTheme.success,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(job.customerName ?? 'Customer',
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(
                  job.address ?? 'No address',
                  style: const TextStyle(fontSize: 12, color: AppTheme.gray),
                ),
                const SizedBox(height: 8),
                Text(
                  '${job.productLabel} · ${job.paymentDetail}',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: cash ? AppTheme.brand : AppTheme.success),
                ),
                if (job.isClosed) ...[
                  const SizedBox(height: 8),
                  Text(
                    job.isNotDelivered ? 'Not delivered' : 'Delivered',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: job.isNotDelivered
                          ? AppTheme.danger
                          : AppTheme.success,
                    ),
                  ),
                  if ((job.failureReason ?? '').trim().isNotEmpty)
                    Text(
                      job.failureReason!,
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFFB45309)),
                    ),
                  if ((job.comment ?? '').trim().isNotEmpty)
                    Text(
                      job.comment!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: AppTheme.ink),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
