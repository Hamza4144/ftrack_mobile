import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/order_job.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/rider_api.dart';
import '../theme/app_theme.dart';
import '../widgets/action_notice.dart';
import '../widgets/order_job_card.dart';
import 'job_detail_screen.dart';

class JobsScreen extends StatefulWidget {
  const JobsScreen({super.key});

  @override
  State<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends State<JobsScreen> {
  bool _loading = true;
  bool _loaded = false;
  String? _error;
  String? _notice;
  bool _noticeWarning = false;
  List<OrderJob> _jobs = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  int? get _nextJobId {
    for (final job in _jobs) {
      if (!job.isClosed) {
        return job.id;
      }
    }
    return null;
  }

  Future<void> _openJob(int orderId) async {
    final updated = await openJobDetail(context, orderId);
    if (!mounted) {
      return;
    }
    if (updated != null) {
      setState(() {
        _notice = updated.actionSummary;
        _noticeWarning = updated.isNotDelivered;
        _jobs = [
          for (final job in _jobs)
            if (job.id == updated.id) updated else job,
        ];
      });
    }
    if (mounted) {
      await _load();
    }
  }

  Future<void> _load() async {
    if (!_loaded) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final jobs = await RiderApi(context.read<AuthService>().api).jobs();
      setState(() {
        _jobs = jobs;
        _error = null;
        _loaded = true;
      });
    } on ApiException catch (error) {
      setState(() => _error = error.message);
    } catch (_) {
      setState(() => _error = 'Failed to load orders.');
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final openJobs = _jobs.where((job) => !job.isClosed).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Orders'),
        actions: [
          if (openJobs > 0)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                      color: AppTheme.successSoft,
                      borderRadius: BorderRadius.circular(999)),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    child: Text('ACTIVE',
                        style: TextStyle(
                            color: AppTheme.success,
                            fontSize: 11,
                            fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? ListView(children: const [
                SizedBox(height: 160),
                Center(child: CircularProgressIndicator())
              ])
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(_error!,
                          style: const TextStyle(color: Colors.red)),
                    ),
                  if (_notice != null)
                    ActionNotice(message: _notice!, warning: _noticeWarning),
                  if (_error == null && _jobs.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('No orders assigned.'),
                      ),
                    )
                  else
                    for (var i = 0; i < _jobs.length; i++)
                      OrderJobCard(
                        job: _jobs[i],
                        highlighted: _jobs[i].id == _nextJobId,
                        stopLabel: _jobs[i].isCashOnDelivery
                            ? (_jobs[i].id == _nextJobId
                                ? 'Next stop · COD'
                                : 'COD')
                            : (_jobs[i].id == _nextJobId
                                ? 'Next stop · Prepaid'
                                : 'Prepaid'),
                        onTap: () => _openJob(_jobs[i].id),
                      ),
                ],
              ),
      ),
    );
  }
}
