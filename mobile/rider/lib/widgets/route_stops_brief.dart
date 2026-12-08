import 'package:flutter/material.dart';

import '../models/delivery_route.dart';
import '../theme/app_theme.dart';

class RouteStopsBrief extends StatelessWidget {
  const RouteStopsBrief({super.key, required this.stops});

  final List<RouteStop> stops;

  @override
  Widget build(BuildContext context) {
    if (stops.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      children: [
        for (final stop in stops)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 18,
                  child: Text(
                    '${stop.position}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: _statusColor(stop),
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        stop.customerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                      if (stop.address.isNotEmpty)
                        Text(
                          stop.address,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11, color: AppTheme.gray),
                        ),
                      if (stop.fromPreviousDrop != null)
                        Text(
                          '${stop.fromPreviousDrop} from previous drop',
                          style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      stop.statusLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _statusColor(stop),
                      ),
                    ),
                    if (stop.paymentLabel.isNotEmpty)
                      Text(
                        stop.paymentLabel,
                        style:
                            const TextStyle(fontSize: 11, color: AppTheme.gray),
                      ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  Color _statusColor(RouteStop stop) {
    if (stop.delivered) {
      return AppTheme.success;
    }
    if (stop.isNotDelivered) {
      return AppTheme.danger;
    }
    return AppTheme.gray;
  }
}
