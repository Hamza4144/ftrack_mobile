import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/order_job.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/delivery_actions.dart';
import '../widgets/photo_uploader.dart';

const failureReasonLabels = <String, String>{
  'Customer Unavailable': 'Customer Unavailable / House Locked',
  'Refused Delivery': 'Customer Refused Delivery',
  'Phone Off': 'Customer Unreachable (Phone Off)',
  'COD Issue': 'Payment / COD Issue',
  'Incorrect Address': 'Incorrect Address / Inaccessible Road',
};

class NotDeliveredScreen extends StatefulWidget {
  const NotDeliveredScreen({super.key, required this.job});

  final OrderJob job;

  @override
  State<NotDeliveredScreen> createState() => _NotDeliveredScreenState();
}

class _NotDeliveredScreenState extends State<NotDeliveredScreen> {
  final _notes = TextEditingController();
  final List<ProofPhoto> _photos = [];
  String? _reason;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reason = _reason;
    if (reason == null) {
      setState(() => _error = 'Choose why this delivery failed.');
      return;
    }
    if (_notes.text.trim().isEmpty) {
      setState(() => _error = 'Add a note for the dispatcher.');
      return;
    }
    if (_photos.isEmpty) {
      setState(() => _error = 'Add a photo of the gate, street, or item.');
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
        status: 'not_delivered',
        failureReason: reason,
        comment: _notes.text.trim(),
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
        setState(() => _error = 'Could not save this failure report.');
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
      appBar: AppBar(
          title: const Text('Mark Not Delivered',
              style: TextStyle(color: Color(0xFFDC2626)))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(job.customerName ?? 'Customer',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(job.address ?? 'No address',
              style: const TextStyle(color: Colors.black54)),
          const SizedBox(height: 16),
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
                      color: Color(0xFFA3141A), fontWeight: FontWeight.w600)),
            ),
          InputDecorator(
            decoration: const InputDecoration(labelText: 'Failure reason'),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isExpanded: true,
                value: _reason,
                hint: const Text('Select a reason'),
                items: [
                  for (final entry in failureReasonLabels.entries)
                    DropdownMenuItem(
                        value: entry.key, child: Text(entry.value)),
                ],
                onChanged:
                    _busy ? null : (value) => setState(() => _reason = value),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notes,
            enabled: !_busy,
            minLines: 4,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Detailed comments',
              alignLabelWithHint: true,
              hintText: 'Notes for dispatch',
            ),
          ),
          const SizedBox(height: 16),
          PhotoUploader(
            photos: _photos,
            enabled: !_busy,
            label: 'Proof photos',
            emptyHint: 'Photograph the gate, street, or damaged item.',
            onChanged: (photos) {
              setState(() {
                _photos
                  ..clear()
                  ..addAll(photos);
              });
            },
          ),
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626)),
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Submit Failure Report'),
          ),
        ],
      ),
    );
  }
}
