import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'employee_session_guard.dart';
import 'employee_profile_crop.dart';
import 'employee_feedback.dart';
import 'employee_glass.dart';
import 'employee_motion.dart';
import 'live_employee_app.dart';
import 'premium_design.dart';

typedef ProfileSave = Future<Map<String, dynamic>> Function(
  String name,
  String gender,
  String phoneNumber,
  Uint8List? photo,
  String? filename,
);
typedef PasswordSave = Future<void> Function(
  String current,
  String password,
  String confirmation,
);

String employeeInitials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return 'E';
  return String.fromCharCodes([
    parts.first.runes.first,
    if (parts.length > 1) parts.last.runes.first,
  ]).toUpperCase();
}

/// Same signed-in user's avatar; no network image global cache, no arbitrary
/// URL, no credentials in URLs. Profile picker preview never uploads until save.
class EmployeeAvatar extends StatelessWidget {
  const EmployeeAvatar({
    super.key,
    required this.user,
    this.api,
    this.size = 42,
    this.preview,
  });
  final Map<String, dynamic> user;
  final ApiClient? api;
  final double size;
  final Uint8List? preview;
  @override
  Widget build(BuildContext context) {
    final name = user['name']?.toString() ?? 'Employee';
    Widget face(Uint8List? bytes) => ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: ColoredBox(
          color: EmployeeGlass.ice,
          child: bytes == null || bytes.isEmpty
              ? Center(
                  child: Text(
                    employeeInitials(name),
                    style: TextStyle(
                      color: EmployeeGlass.ink,
                      fontSize: size * .31,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                )
              : Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  cacheWidth: 512,
                  errorBuilder: (_, __, ___) => Center(
                    child: Text(
                      employeeInitials(name),
                      style: TextStyle(
                        color: EmployeeGlass.ink,
                        fontSize: size * .31,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
    if (preview != null) return face(preview);
    if (api == null || user['avatar_url'] == null) return face(null);
    return FutureBuilder<Uint8List?>(
      key: ValueKey('${user['id']}:${user['avatar_url']}:${user['avatar']}'),
      future: api!.profileAvatar(user),
      builder: (_, snap) => face(snap.data),
    );
  }
}

class EmployeeProfileEditScreen extends StatefulWidget {
  const EmployeeProfileEditScreen({
    super.key,
    required this.api,
    required this.profile,
    required this.onSave,
  });
  final ApiClient api;
  final Map<String, dynamic> profile;
  final ProfileSave onSave;
  @override
  State<EmployeeProfileEditScreen> createState() =>
      _EmployeeProfileEditScreenState();
}

class _EmployeeProfileEditScreenState extends State<EmployeeProfileEditScreen> {
  static const limit = employeeProfilePhotoLimit;
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(
    text: widget.profile['name']?.toString() ?? '',
  );
  late final phone = TextEditingController(
    text: widget.profile['phone_number']?.toString() ?? '',
  );
  late String? gender =
      const {'male', 'female', 'other'}.contains(widget.profile['gender'])
      ? widget.profile['gender'] as String
      : null;
  Uint8List? photo;
  String? filename;
  bool picking = false;
  bool busy = false;
  int attempt = 0;
  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    photo = null;
    super.dispose();
  }

  Future<void> pickPhoto() async {
    if (busy || picking) return;
    setState(() => picking = true);
    try {
      final picked = await EmployeeSystemDialogGuard.run(
        () => FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
        ),
      );
      if (!mounted || picked == null) return;
      final ext = picked.name.split('.').last.toLowerCase();
      final size = await picked.length();
      if (!const ['jpg', 'jpeg', 'png', 'webp'].contains(ext) ||
          size == null ||
          size <= 0 ||
          size > employeeProfilePhotoInputLimit ||
          picked.path == null) {
        throw const FormatException(
          'Choose a JPG, PNG or WebP image up to 32 MB to crop and compress.',
        );
      }
      final file = File(picked.path!);
      final bytes = await file.readAsBytes();
      final decoded = await decodeEmployeeProfilePhoto(bytes);
      try {
        if (!mounted) return;
        final route = MaterialPageRoute<Uint8List>(
          builder: (_) => EmployeePhotoCropScreen(image: decoded),
        );
        final cropped = await Navigator.push<Uint8List>(context, route);
        // Let the crop route complete its reverse animation before releasing
        // the decoded image that its painter still references.
        await route.completed;
        if (cropped == null || !mounted) return;
        if (cropped.isEmpty || cropped.length > limit) {
          throw const FormatException('Unable to compress the crop to 5 MB.');
        }
        setState(() {
          photo = cropped;
          filename = 'profile.png';
        });
      } finally {
        decoded.dispose();
      }
    } catch (e) {
      if (mounted) await EmployeeFeedback.failure(context, e);
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> save() async {
    if (busy || picking) return;
    if (form.currentState?.validate() != true) {
      setState(() => attempt++);
      await EmployeeFeedback.failure(
        context,
        'Enter your name, gender and valid phone number.',
      );
      return;
    }
    if (!await EmployeeFeedback.confirm(
          context,
          'Save changes to your own profile?',
        ) ||
        !mounted)
      return;
    setState(() => busy = true);
    try {
      final updated = await widget.onSave(
        name.text.trim(),
        gender!,
        phone.text.trim(),
        photo,
        filename,
      );
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      EmployeeFeedback.success(context, 'Profile updated');
      Navigator.pop(context, updated);
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        await EmployeeFeedback.failure(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Edit my profile')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        BmSoftCard(
          child: Column(
            children: [
              EmployeeAvatar(
                api: widget.api,
                user: widget.profile,
                size: 88,
                preview: photo,
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: busy || picking ? null : pickPhoto,
                icon: const Icon(Icons.add_a_photo_outlined),
                label: const Text('Choose profile photo'),
              ),
              if (photo != null)
                TextButton(
                  onPressed: busy
                      ? null
                      : () => setState(() {
                          photo = null;
                          filename = null;
                        }),
                  child: const Text('Keep current photo'),
                ),
              const Text(
                'JPG, PNG or WebP · crop and auto-compress to 5 MB',
                style: TextStyle(color: EmployeeGlass.muted, fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        BmSoftCard(
          child: ValidationShake(
            attempt: attempt,
            child: Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Personal information',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 19,
                      color: EmployeeGlass.ink,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: name,
                    enabled: !busy,
                    maxLength: 255,
                    textCapitalization: TextCapitalization.words,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    decoration: const InputDecoration(
                      labelText: 'Full name',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    validator: (v) =>
                        v == null ||
                            v.trim().isEmpty ||
                            v.trim().length > 255 ||
                            RegExp(r'[<>\x00-\x1f\x7f]').hasMatch(v)
                        ? 'Enter your full name'
                        : null,
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: gender,
                    decoration: const InputDecoration(
                      labelText: 'Gender',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'male', child: Text('Male')),
                      DropdownMenuItem(value: 'female', child: Text('Female')),
                      DropdownMenuItem(value: 'other', child: Text('Other')),
                    ],
                    onChanged: busy
                        ? null
                        : (value) => setState(() => gender = value),
                    validator: (value) =>
                        value == null ? 'Select gender' : null,
                  ),
                  const SizedBox(height: 15),
                  TextFormField(
                    controller: phone,
                    enabled: !busy,
                    keyboardType: TextInputType.phone,
                    maxLength: 30,
                    decoration: const InputDecoration(
                      labelText: 'Phone number',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    validator: (value) {
                      final text = value?.trim() ?? '';
                      return text.isEmpty ||
                              text.length > 30 ||
                              !RegExp(r'^[0-9+\-() ]+$').hasMatch(text)
                          ? 'Enter a valid phone number'
                          : null;
                    },
                  ),
                  const SizedBox(height: 6),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.lock_outline,
                      color: EmployeeGlass.muted,
                    ),
                    title: Text('${widget.profile['email'] ?? '—'}'),
                    subtitle: const Text('Account email is read only'),
                  ),
                  const SizedBox(height: 12),
                  if (busy || picking)
                    const Center(child: EmployeeMotionLoader())
                  else
                    BmPrimaryButton(
                      label: 'Save changes',
                      icon: Icons.save_outlined,
                      onPressed: save,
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

class EmployeePasswordScreen extends StatefulWidget {
  const EmployeePasswordScreen({super.key, required this.onSave});
  final PasswordSave onSave;
  @override
  State<EmployeePasswordScreen> createState() => _EmployeePasswordScreenState();
}

class _EmployeePasswordScreenState extends State<EmployeePasswordScreen> {
  final form = GlobalKey<FormState>();
  final current = TextEditingController(),
      password = TextEditingController(),
      confirmation = TextEditingController();
  bool busy = false,
      showCurrent = false,
      showPassword = false,
      showConfirmation = false;
  int attempt = 0;
  @override
  void dispose() {
    for (final controller in [current, password, confirmation]) {
      controller.clear();
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (busy) return;
    if (form.currentState?.validate() != true) {
      setState(() => attempt++);
      await EmployeeFeedback.failure(
        context,
        'Check your current and new passwords.',
      );
      return;
    }
    if (!await EmployeeFeedback.confirm(
          context,
          'Change your password? Other mobile sessions will be signed out. This account’s saved fingerprint password will be cleared.',
        ) ||
        !mounted)
      return;
    setState(() => busy = true);
    try {
      await widget.onSave(current.text, password.text, confirmation.text);
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      current.clear();
      password.clear();
      confirmation.clear();
      EmployeeFeedback.success(
        context,
        'Password changed. Sign in with the new password next time.',
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        await EmployeeFeedback.failure(context, e);
      }
    }
  }

  Widget secret(
    String label,
    TextEditingController c,
    bool show,
    VoidCallback toggle,
    String? Function(String?) validator,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      controller: c,
      enabled: !busy,
      obscureText: !show,
      enableSuggestions: false,
      autocorrect: false,
      autofillHints: label == 'Current password'
          ? const [AutofillHints.password]
          : const [AutofillHints.newPassword],
      autovalidateMode: AutovalidateMode.onUserInteraction,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: const Icon(Icons.lock_outline),
        suffixIcon: IconButton(
          tooltip: show ? 'Hide $label' : 'Show $label',
          onPressed: busy ? null : toggle,
          icon: Icon(show ? Icons.visibility_off : Icons.visibility),
        ),
      ),
      validator: validator,
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Change password')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const BmSoftCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.shield_outlined,
                color: EmployeeGlass.cobalt,
                size: 28,
              ),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Verify your current password. Changing it clears this account’s saved fingerprint sign-in; re-enable it using the new password at your next login. Your current session stays signed in.',
                  style: TextStyle(color: EmployeeGlass.ink),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        BmSoftCard(
          child: ValidationShake(
            attempt: attempt,
            child: Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  secret(
                    'Current password',
                    current,
                    showCurrent,
                    () => setState(() => showCurrent = !showCurrent),
                    (v) => v == null || v.isEmpty
                        ? 'Current password is required'
                        : null,
                  ),
                  secret(
                    'New password',
                    password,
                    showPassword,
                    () => setState(() => showPassword = !showPassword),
                    (v) => v == null || v.length < 8
                        ? 'Use at least 8 characters'
                        : v == current.text
                        ? 'Choose a different password'
                        : null,
                  ),
                  secret(
                    'Confirm new password',
                    confirmation,
                    showConfirmation,
                    () => setState(() => showConfirmation = !showConfirmation),
                    (v) => v != password.text || v == null || v.isEmpty
                        ? 'Passwords must match'
                        : null,
                  ),
                  if (busy)
                    const Center(child: EmployeeMotionLoader())
                  else
                    BmPrimaryButton(
                      label: 'Change password',
                      icon: Icons.lock_reset_outlined,
                      onPressed: save,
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
