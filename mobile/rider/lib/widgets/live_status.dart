import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/rider_api.dart';

class LiveStatusChip extends StatelessWidget {
  const LiveStatusChip({super.key});

  @override
  Widget build(BuildContext context) {
    final online = context.watch<AuthService>().rider?.isOnline == true;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: online ? const Color(0xFF047857) : Colors.white24,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          online ? 'GPS live' : 'GPS paused',
          style: const TextStyle(
              color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
        ),
      ),
    );
  }
}

Future<void> setRiderAvailability(
  BuildContext context, {
  required bool online,
  required Future<void> Function() onChanged,
}) async {
  final auth = context.read<AuthService>();
  final previous = auth.rider;
  if (previous == null) {
    return;
  }

  final status = online ? 'Online' : 'Offline';
  auth.updateRider(
      previous.copyWith(isOnline: online, onlineOfflineStatus: status));

  try {
    final rider = await RiderApi(auth.api).toggleOnline(status);
    auth.updateRider(rider);
    await onChanged();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(
                online ? 'Live location is on.' : 'Live location is paused.')),
      );
    }
  } on ApiException catch (error) {
    auth.updateRider(previous);
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  } catch (_) {
    auth.updateRider(previous);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update location sharing.')),
      );
    }
  }
}
