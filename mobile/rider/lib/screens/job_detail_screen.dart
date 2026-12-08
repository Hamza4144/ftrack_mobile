import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_config.dart';
import '../models/order_job.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/external_links.dart';
import '../services/rider_api.dart';
import '../theme/app_theme.dart';
import '../widgets/action_notice.dart';
import 'cod_delivery_screen.dart';
import 'not_delivered_screen.dart';
import 'prepaid_delivery_screen.dart';

class JobDetailScreen extends StatefulWidget {
  const JobDetailScreen({super.key, required this.orderId});

  final int orderId;

  @override
  State<JobDetailScreen> createState() => _JobDetailScreenState();
}

class _JobDetailScreenState extends State<JobDetailScreen> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String? _notice;
  OrderJob? _job;

  @override
  void initState() {
    super.initState();
    _load(initial: true);
  }

  Future<void> _load({bool initial = false}) async {
    if (initial) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final job =
          await RiderApi(context.read<AuthService>().api).job(widget.orderId);
      if (!mounted) {
        return;
      }
      setState(() {
        _job = job;
        _error = null;
      });
    } on ApiException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Failed to load this order.');
      }
    } finally {
      if (mounted && initial) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _accept() async {
    setState(() => _busy = true);
    try {
      final result = await RiderApi(context.read<AuthService>().api)
          .accept(widget.orderId);
      if (!mounted) {
        return;
      }
      setState(() {
        _job = result.order;
        _notice = result.message;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result.message)));
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _openFlow(Widget screen) async {
    final updated = await Navigator.of(context).push<OrderJob>(
      MaterialPageRoute(builder: (_) => screen),
    );
    if (updated == null || !mounted) {
      return;
    }
    setState(() {
      _job = updated;
      _notice = updated.actionSummary;
    });
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(updated.actionSummary)));
    await _load();
  }

  void _leave() {
    Navigator.of(context).pop(_job);
  }

  @override
  Widget build(BuildContext context) {
    final job = _job;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          return;
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _leave();
          }
        });
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(job?.referenceId ?? 'Order #${widget.orderId}'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: _leave,
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : job == null
                ? _MissingOrder(
                    message: _error ?? 'Order not found',
                    onRetry: () => _load(initial: true))
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_notice != null)
                        ActionNotice(
                          message: _notice!,
                          warning: job.isNotDelivered,
                        ),
                      _CustomerCard(job: job),
                      const SizedBox(height: 12),
                      _PaymentCard(job: job),
                      if (job.items.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _ItemsCard(job: job),
                      ],
                      if (job.isNotDelivered) ...[
                        const SizedBox(height: 12),
                        _NotDeliveredCard(job: job),
                      ],
                      const SizedBox(height: 16),
                      if (_busy) const LinearProgressIndicator(),
                      if (!job.isAccepted && !job.isClosed) ...[
                        const SizedBox(height: 8),
                        FilledButton(
                            onPressed: _busy ? null : _accept,
                            child: const Text('Accept job')),
                        const SizedBox(height: 8),
                      ],
                      if (job.isDelivered)
                        _DeliveredCard(job: job)
                      else if (!job.isClosed) ...[
                        FilledButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _openFlow(
                                    job.isCashOnDelivery
                                        ? CodDeliveryScreen(job: job)
                                        : PrepaidDeliveryScreen(job: job),
                                  ),
                          icon: const Icon(Icons.arrow_forward, size: 18),
                          label: Text(job.isCashOnDelivery
                              ? 'Proceed to Delivery (Cash & Sign)'
                              : 'Proceed to Prepaid Delivery'),
                        ),
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.dangerSoft,
                              foregroundColor: AppTheme.danger),
                          onPressed: _busy
                              ? null
                              : () => _openFlow(NotDeliveredScreen(job: job)),
                          icon:
                              const Icon(Icons.warning_amber_rounded, size: 18),
                          label: const Text('Mark Not Delivered'),
                        ),
                      ],
                    ],
                  ),
      ),
    );
  }
}

Future<OrderJob?> openJobDetail(BuildContext context, int orderId) async {
  if (orderId <= 0) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('This order is not available.')),
    );
    return null;
  }

  return Navigator.of(context).push<OrderJob>(
    MaterialPageRoute(builder: (_) => JobDetailScreen(orderId: orderId)),
  );
}

class _MissingOrder extends StatelessWidget {
  const _MissingOrder({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}

class _CustomerCard extends StatelessWidget {
  const _CustomerCard({required this.job});

  final OrderJob job;

  @override
  Widget build(BuildContext context) {
    final address = [job.address, job.postCode]
        .where((part) => part != null && part.trim().isNotEmpty)
        .join(', ');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('CUSTOMER DETAILS',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.gray)),
            const SizedBox(height: 4),
            Text(job.customerName ?? 'Customer',
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(address.isEmpty ? 'No address' : address,
                style: const TextStyle(fontSize: 12, color: AppTheme.gray)),
            if ((job.instruction ?? '').isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Notes: ${job.instruction}',
                  style: const TextStyle(fontSize: 12)),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                _ActionTile(
                    icon: Icons.phone,
                    label: 'Call',
                    onTap: () => callCustomer(context, job)),
                _ActionTile(
                    icon: Icons.sms_outlined,
                    label: 'SMS',
                    onTap: () => textCustomer(context, job)),
                _ActionTile(
                    icon: Icons.map_outlined,
                    label: 'Google Map',
                    onTap: () => openGoogleMaps(context, job)),
                _ActionTile(
                    icon: Icons.navigation_outlined,
                    label: 'Waze',
                    onTap: () => openWaze(context, job)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _ActionTile(
                    icon: Icons.storefront_outlined,
                    label: 'Call shop',
                    onTap: () => callShop(context, job)),
                const Spacer(),
                const Spacer(),
                const Spacer(),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PaymentCard extends StatelessWidget {
  const _PaymentCard({required this.job});

  final OrderJob job;

  @override
  Widget build(BuildContext context) {
    final cash = job.isCashOnDelivery;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cash ? const Color(0xFFFFF5F5) : AppTheme.successSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: cash ? const Color(0xFFFEB2B2) : const Color(0xFF86EFAC)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            cash ? 'PAYMENT REQUIREMENT' : 'ONLINE PAYMENT VERIFIED',
            style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: cash ? AppTheme.brand : AppTheme.success),
          ),
          const SizedBox(height: 4),
          Text(
            cash ? 'Cash on Delivery (COD)' : 'Prepaid online',
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: cash ? AppTheme.brand : const Color(0xFF166534)),
          ),
          const SizedBox(height: 2),
          Text(
            cash
                ? 'Collect outstanding: ${formatMoney(job.grandTotal)}'
                : '${formatMoney(job.grandTotal)} settled. No cash collection required.',
            style: TextStyle(
                fontSize: 12,
                color: cash ? AppTheme.gray : const Color(0xFF15803D)),
          ),
        ],
      ),
    );
  }
}

class _ItemsCard extends StatelessWidget {
  const _ItemsCard({required this.job});

  final OrderJob job;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            for (final item in job.items)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.name ?? 'Item',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          Text(
                            '${item.detail ?? 'Item'} · qty ${item.quantity ?? 1}',
                            style: const TextStyle(color: Colors.black54),
                          ),
                        ],
                      ),
                    ),
                    Text(formatMoney(item.lineTotal),
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            const Divider(),
            Row(
              children: [
                const Expanded(
                    child: Text('Order total',
                        style: TextStyle(fontWeight: FontWeight.w800))),
                Text(
                  formatMoney(job.grandTotal),
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile(
      {required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: const BorderSide(color: AppTheme.line),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  Icon(icon, size: 16, color: AppTheme.brand),
                  const SizedBox(height: 4),
                  Text(label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 10, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NotDeliveredCard extends StatelessWidget {
  const _NotDeliveredCard({required this.job});

  final OrderJob job;

  @override
  Widget build(BuildContext context) {
    final reason = (job.failureReason ?? '').trim();

    return Card(
      color: const Color(0xFFFFF7ED),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              reason.isEmpty ? 'Not delivered' : 'Not delivered · $reason',
              style: const TextStyle(
                  color: Color(0xFFB45309), fontWeight: FontWeight.w800),
            ),
            if ((job.comment ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(job.comment!),
            ],
            for (final name in job.proofImages)
              _ProofImage(
                label: 'Failure photo',
                folder: 'uploads/personal',
                filename: name,
              ),
          ],
        ),
      ),
    );
  }
}

class _DeliveredCard extends StatelessWidget {
  const _DeliveredCard({required this.job});

  final OrderJob job;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Delivered', style: Theme.of(context).textTheme.titleMedium),
            if (job.receivedAmount != null) ...[
              const SizedBox(height: 8),
              Text('Cash collected ${formatMoney(job.receivedAmount!)}'),
            ],
            if ((job.comment ?? '').isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(job.comment!),
            ],
            if ((job.signatureImage ?? '').isNotEmpty)
              _ProofImage(
                  label: 'Signature',
                  folder: 'uploads/signatures',
                  filename: job.signatureImage!),
            for (final name in job.proofImages)
              _ProofImage(
                  label: 'Delivery photo',
                  folder: 'uploads/personal',
                  filename: name),
          ],
        ),
      ),
    );
  }
}

class _ProofImage extends StatelessWidget {
  const _ProofImage(
      {required this.label, required this.folder, required this.filename});

  final String label;
  final String folder;
  final String filename;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              '${AppConfig.apiBaseUrl}/$folder/$filename',
              height: 180,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Saved image could not be loaded.'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
