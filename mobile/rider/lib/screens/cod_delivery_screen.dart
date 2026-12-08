import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/order_job.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/delivery_actions.dart';
import '../widgets/photo_uploader.dart';
import '../widgets/signature_pad.dart';

class CodDeliveryScreen extends StatefulWidget {
  const CodDeliveryScreen({super.key, required this.job});

  final OrderJob job;

  @override
  State<CodDeliveryScreen> createState() => _CodDeliveryScreenState();
}

class _CodDeliveryScreenState extends State<CodDeliveryScreen> {
  final _paid = TextEditingController();
  final _note = TextEditingController();
  final _signatureKey = GlobalKey<SignaturePadState>();
  final List<ProofPhoto> _photos = [];
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _paid.text = widget.job.grandTotal.toStringAsFixed(2);
    _note.text = widget.job.comment ?? '';
  }

  @override
  void dispose() {
    _paid.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = double.tryParse(_paid.text.trim());
    final pad = _signatureKey.currentState;
    if (amount == null || amount < 0) {
      setState(() => _error = 'Enter the cash amount collected.');
      return;
    }
    if (pad == null || !pad.hasInk) {
      setState(() => _error = 'Ask the customer to sign before submitting.');
      return;
    }
    if (_photos.isEmpty) {
      setState(() => _error = 'Add at least one delivery photo.');
      return;
    }

    final signature = await pad.toBase64();
    if (!mounted) {
      return;
    }
    if (signature == null) {
      setState(() => _error = 'Ask the customer to sign before submitting.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final order = await DeliveryActions.submit(
        api: context.read<AuthService>().api,
        orderId: widget.job.id,
        status: 'delivered',
        comment: _note.text.trim(),
        receivedAmount: amount,
        sendReceivedAmount: true,
        signatureBase64: signature,
        photosBase64: _photos
            .map((photo) =>
                'data:image/jpeg;base64,${base64Encode(photo.bytes)}')
            .toList(),
      );
      if (mounted) {
        Navigator.of(context).pop(order);
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not save this delivery.');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final job = widget.job;

    return Scaffold(
      appBar: AppBar(title: const Text('COD Delivery & Cash Entry')),
      body: job.isDelivered
          ? const Center(child: Text('This order is already delivered.'))
          : Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    children: [
                      if (_error != null) _ErrorBanner(message: _error!),
                      _SummaryCard(
                        title: job.customerName ?? 'Customer',
                        lines: [
                          job.productLabel,
                          job.address ?? 'No address',
                          'Cash due ${formatMoney(job.grandTotal)}',
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _paid,
                        enabled: !_busy,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Enter Cash Collected',
                          prefixText: '£ ',
                        ),
                      ),
                      const SizedBox(height: 16),
                      PhotoUploader(
                        photos: _photos,
                        enabled: !_busy,
                        label: 'Delivered Product Photos',
                        emptyHint:
                            'Photograph the delivered items. At least one photo is required.',
                        onChanged: (photos) {
                          setState(() {
                            _photos
                              ..clear()
                              ..addAll(photos);
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _note,
                        enabled: !_busy,
                        minLines: 2,
                        maxLines: 4,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Delivery Notes',
                          alignLabelWithHint: true,
                        ),
                      ),
                    ],
                  ),
                ),
                Material(
                  elevation: 8,
                  color: Colors.white,
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Customer signature',
                                  style:
                                      Theme.of(context).textTheme.titleMedium,
                                ),
                              ),
                              TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => _signatureKey.currentState?.clear(),
                                child: const Text('Clear Pad'),
                              ),
                            ],
                          ),
                          SignaturePad(key: _signatureKey, height: 150),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: _busy ? null : _submit,
                            child: _busy
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: Colors.white),
                                  )
                                : const Text(
                                    'Submit COD Proof & Mark Delivered'),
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

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.title, required this.lines});

  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            for (final line in lines)
              if (line.trim().isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(line)),
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFDE8E9),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(message,
          style: const TextStyle(
              color: Color(0xFFA3141A), fontWeight: FontWeight.w600)),
    );
  }
}
