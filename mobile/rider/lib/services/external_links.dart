import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/order_job.dart';

Future<void> launchRiderUri(
    BuildContext context, Uri uri, String failureMessage) async {
  try {
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(failureMessage)));
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(failureMessage)));
    }
  }
}

String? dialablePhone(String? raw) {
  if (raw == null) {
    return null;
  }
  final cleaned = raw.replaceAll(RegExp(r'[^\d+]'), '');
  if (cleaned.isEmpty) {
    return null;
  }
  return cleaned;
}

String navigationQuery(OrderJob job) {
  final lat = double.tryParse(job.lat ?? '');
  final lng = double.tryParse(job.lng ?? '');
  if (lat != null && lng != null) {
    return '$lat,$lng';
  }

  return [job.address, job.postCode]
      .where((part) => part != null && part.trim().isNotEmpty)
      .join(', ');
}

Future<void> callShop(BuildContext context, OrderJob job) async {
  final phone = dialablePhone(job.restaurantCell);
  if (phone == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('This shop has no phone number.')),
    );
    return;
  }
  await launchRiderUri(context, Uri(scheme: 'tel', path: phone),
      'Could not open the phone app.');
}

Future<void> callCustomer(BuildContext context, OrderJob job) async {
  final phone = dialablePhone(job.cellNo);
  if (phone == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('This order has no phone number.')),
    );
    return;
  }
  await launchRiderUri(context, Uri(scheme: 'tel', path: phone),
      'Could not open the phone app.');
}

Future<void> textCustomer(BuildContext context, OrderJob job) async {
  final phone = dialablePhone(job.cellNo);
  if (phone == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('This order has no phone number.')),
    );
    return;
  }
  await launchRiderUri(context, Uri(scheme: 'sms', path: phone),
      'Could not open the messages app.');
}

Future<void> openGoogleMaps(BuildContext context, OrderJob job) async {
  final query = navigationQuery(job);
  if (query.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content: Text('This order has no address to navigate to.')),
    );
    return;
  }
  await launchRiderUri(
    context,
    Uri.https(
        'www.google.com', '/maps/dir/', {'api': '1', 'destination': query}),
    'Could not open Google Maps.',
  );
}

Future<void> openWaze(BuildContext context, OrderJob job) async {
  final lat = double.tryParse(job.lat ?? '');
  final lng = double.tryParse(job.lng ?? '');
  final Uri uri;
  if (lat != null && lng != null) {
    uri = Uri.https('waze.com', '/ul', {'ll': '$lat,$lng', 'navigate': 'yes'});
  } else {
    final query = navigationQuery(job);
    if (query.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('This order has no address to navigate to.')),
      );
      return;
    }
    uri = Uri.https('waze.com', '/ul', {'q': query, 'navigate': 'yes'});
  }
  await launchRiderUri(context, uri, 'Could not open Waze.');
}
