import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/rider_api.dart';
import '../theme/app_theme.dart';
import '../widgets/live_status.dart';
import '../widgets/photo_uploader.dart';
import '../widgets/rider_avatar.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.onOnlineChanged});

  final Future<void> Function() onOnlineChanged;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _cell = TextEditingController();
  final _currentPassword = TextEditingController();
  final _password = TextEditingController();
  final _passwordConfirm = TextEditingController();
  final _passwordForm = GlobalKey<FormState>();
  bool _saving = false;
  bool _savingPassword = false;
  bool _uploadingAvatar = false;

  @override
  void initState() {
    super.initState();
    final rider = context.read<AuthService>().rider;
    _name.text = rider?.name ?? '';
    _email.text = rider?.email ?? '';
    _cell.text = rider?.cellNo ?? '';
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _cell.dispose();
    _currentPassword.dispose();
    _password.dispose();
    _passwordConfirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty || _email.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Name and email are required.')),
      );
      return;
    }

    setState(() => _saving = true);
    final auth = context.read<AuthService>();
    try {
      final rider = await RiderApi(auth.api).updateProfile(
        name: _name.text.trim(),
        email: _email.text.trim(),
        cellNo: _cell.text.trim(),
      );
      auth.updateRider(rider);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Profile updated')));
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _updatePassword() async {
    if (_passwordForm.currentState?.validate() != true) {
      return;
    }

    setState(() => _savingPassword = true);
    final auth = context.read<AuthService>();
    final rider = auth.rider;
    try {
      final updated = await RiderApi(auth.api).updateProfile(
        name:
            _name.text.trim().isEmpty ? (rider?.name ?? '') : _name.text.trim(),
        email: _email.text.trim().isEmpty
            ? (rider?.email ?? '')
            : _email.text.trim(),
        cellNo: _cell.text.trim(),
        password: _password.text,
        passwordConfirmation: _passwordConfirm.text,
        currentPassword: _currentPassword.text,
      );
      auth.updateRider(updated);
      _currentPassword.clear();
      _password.clear();
      _passwordConfirm.clear();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Password updated')));
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) {
        setState(() => _savingPassword = false);
      }
    }
  }

  Future<void> _pickAvatar() async {
    final source = await chooseImageSource(context);
    if (source == null || !mounted) {
      return;
    }

    final auth = context.read<AuthService>();
    final previous = auth.avatarPreview;
    setState(() => _uploadingAvatar = true);
    try {
      final file = await ImagePicker()
          .pickImage(source: source, imageQuality: 80, maxWidth: 800);
      if (file == null || !mounted) {
        return;
      }
      final bytes = await File(file.path).readAsBytes();
      auth.setAvatarPreview(bytes);
      final rider = auth.rider;
      final updated = await RiderApi(auth.api).updateProfile(
        name: rider?.name ?? _name.text.trim(),
        email: rider?.email ?? _email.text.trim(),
        cellNo: rider?.cellNo ?? _cell.text.trim(),
        photoBase64: 'data:image/jpeg;base64,${base64Encode(bytes)}',
      );
      auth.updateRider(updated);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Profile photo updated')));
      }
    } on ApiException catch (error) {
      auth.setAvatarPreview(previous);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      auth.setAvatarPreview(previous);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not update the profile photo.')));
      }
    } finally {
      if (mounted) {
        setState(() => _uploadingAvatar = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final rider = auth.rider;
    final online = rider?.isOnline == true;

    return Scaffold(
      appBar: AppBar(title: const Text('Driver Profile & Security')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const RiderAvatar(radius: 35),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: _uploadingAvatar ? null : _pickAvatar,
                    icon: _uploadingAvatar
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.photo_camera_outlined, size: 14),
                    label: const Text('Upload Photo',
                        style: TextStyle(
                            fontSize: 11, fontWeight: FontWeight.w600)),
                  ),
                  Text(rider?.name ?? 'Rider',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800)),
                  Text('Rider ID: #FIT-${rider?.id ?? '—'}',
                      style:
                          const TextStyle(fontSize: 11, color: AppTheme.gray)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor:
                      online ? AppTheme.successSoft : const Color(0xFFF1F5F9),
                  child: Icon(
                      online ? Icons.near_me : Icons.location_off_outlined,
                      color:
                          online ? AppTheme.success : const Color(0xFF94A3B8)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          online
                              ? 'Live Location: ONLINE'
                              : 'Live Location: OFFLINE',
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700)),
                      Text(
                        online
                            ? 'Sharing GPS with dispatcher'
                            : 'GPS location sharing paused',
                        style: TextStyle(
                            fontSize: 10,
                            color: online
                                ? AppTheme.success
                                : const Color(0xFF94A3B8)),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: online,
                  activeThumbColor: Colors.white,
                  activeTrackColor: AppTheme.success,
                  onChanged: (value) => setRiderAvailability(context,
                      online: value, onChanged: widget.onOnlineChanged),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('Account', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Name')),
          const SizedBox(height: 12),
          TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email')),
          const SizedBox(height: 12),
          TextField(
              controller: _cell,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone')),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save profile'),
          ),
          const SizedBox(height: 20),
          Text('Password', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Form(
            key: _passwordForm,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _currentPassword,
                  obscureText: true,
                  decoration:
                      const InputDecoration(labelText: 'Current password'),
                  validator: (value) {
                    if ((value ?? '').isEmpty) {
                      return 'Enter your current password.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'New password'),
                  validator: (value) {
                    if ((value ?? '').length < 6) {
                      return 'Use at least 6 characters.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _passwordConfirm,
                  obscureText: true,
                  decoration:
                      const InputDecoration(labelText: 'Confirm new password'),
                  validator: (value) {
                    if (value != _password.text) {
                      return 'New password and confirmation do not match.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFE5E7EB),
                      foregroundColor: AppTheme.ink),
                  onPressed: _savingPassword ? null : _updatePassword,
                  child:
                      Text(_savingPassword ? 'Updating…' : 'Update Password'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => auth.logout(),
            icon: const Icon(Icons.power_settings_new),
            label: const Text('Log Out'),
          ),
        ],
      ),
    );
  }
}
