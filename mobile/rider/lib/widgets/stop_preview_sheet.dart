import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/delivery_route.dart';
import '../models/order_job.dart';
import '../services/auth_service.dart';
import '../services/rider_api.dart';

class StopPreviewSheet extends StatefulWidget {
  const StopPreviewSheet(
      {super.key, required this.stop, required this.onOpenOrder});

  final RouteStop stop;
  final VoidCallback onOpenOrder;

  @override
  State<StopPreviewSheet> createState() => _StopPreviewSheetState();
}

class _StopPreviewSheetState extends State<StopPreviewSheet> {
  OrderJob? _job;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.stop.orderId <= 0) {
      setState(() => _loading = false);
      return;
    }

    try {
      final job = await RiderApi(context.read<AuthService>().api)
          .job(widget.stop.orderId);
      if (mounted) {
        setState(() => _job = job);
      }
    } catch (_) {
      // The stop name and address are already on screen.
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final stop = widget.stop;
    final job = _job;
    final statusColor = stop.delivered
        ? const Color(0xFF047857)
        : stop.isNotDelivered
            ? const Color(0xFFB45309)
            : const Color(0xFFE41B23);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Stop #${stop.position} · ${stop.statusLabel}',
              style: TextStyle(color: statusColor, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(stop.customerName,
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(stop.address.isEmpty ? 'No address' : stop.address),
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: LinearProgressIndicator(),
              )
            else if (job != null) ...[
              const SizedBox(height: 12),
              Text(job.productLabel,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(job.paymentDetail),
              if (job.isClosed) ...[
                const SizedBox(height: 8),
                Text(
                  job.actionSummary,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: stop.orderId <= 0 ? null : widget.onOpenOrder,
              child: const Text('Open order'),
            ),
          ],
        ),
      ),
    );
  }
}
