import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/order_job.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/delivery_actions.dart';
import '../widgets/photo_uploader.dart';
import '../widgets/signature_pad.dart';

class PrepaidDeliveryScreen extends StatefulWidget {
  const PrepaidDeliveryScreen({super.key, required this.job});

  final OrderJob job;

  @override
  State<PrepaidDeliveryScreen> createState() => _PrepaidDeliveryScreenState();
}

class _PrepaidDeliveryScreenState extends State<PrepaidDeliveryScreen> {
  final _comment = TextEditingController();
  final _signatureKey = GlobalKey<SignaturePadState>();
  final List<ProofPhoto> _photos = [];
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _comment.text = widget.job.comment ?? '';
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final pad = _signatureKey.currentState;
    if (pad == null || !pad.hasInk) {
      setState(() => _error = 'Ask the customer to sign before submitting.');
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
        comment: _comment.text.trim(),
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
      appBar: AppBar(title: const Text('Prepaid Delivery Flow')),
      body: job.isDelivered
          ? const Center(child: Text('This order is already delivered.'))
          : Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    children: [
                      if (_error != null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFDE8E9),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(_error!,
                              style: const TextStyle(
                                  color: Color(0xFFA3141A),
                                  fontWeight: FontWeight.w600)),
                        ),
                      Card(
                        color: const Color(0xFFECFDF5),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Paid online',
                                style: TextStyle(
                                    color: Color(0xFF047857),
                                    fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 6),
                              Text(job.customerName ?? 'Customer',
                                  style:
                                      Theme.of(context).textTheme.titleLarge),
                              const SizedBox(height: 6),
                              Text(job.productLabel),
                              const SizedBox(height: 4),
                              const Text(
                                  'No cash collection. The online payment is already settled.'),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _comment,
                        enabled: !_busy,
                        minLines: 3,
                        maxLines: 5,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Delivery comments',
                          alignLabelWithHint: true,
                          hintText:
                              'Where the order was left, or who received it',
                        ),
                      ),
                      const SizedBox(height: 16),
                      PhotoUploader(
                        photos: _photos,
                        enabled: !_busy,
                        label: 'Proof photos (optional)',
                        onChanged: (photos) {
                          setState(() {
                            _photos
                              ..clear()
                              ..addAll(photos);
                          });
                        },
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
                                child: Text('Customer signature',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium),
                              ),
                              TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => _signatureKey.currentState?.clear(),
                                child: const Text('Clear'),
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
                                : const Text('Confirm Prepaid Delivery'),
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
