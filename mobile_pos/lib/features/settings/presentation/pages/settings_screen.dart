import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/core.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/localization/app_locale_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../auth/domain/entities/user.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../attendance/data/services/attendance_service.dart';
import '../../../attendance/presentation/providers/attendance_provider.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = true;
  bool _isSaving = false;

  // Shop details
  final _shopNameController = TextEditingController();
  final _latController = TextEditingController();
  final _lngController = TextEditingController();
  final _radiusController = TextEditingController();
  final _secretKeyController = TextEditingController();

  // Self-attendance toggles
  bool _allowManagerSelfAttendance = false;
  bool _allowStaffSelfAttendance = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final authState = ref.read(authProvider);
    final user = authState.user;
    final isOwnerOrManager = (user?.isOwner ?? false) ||
        (user?.isAdmin ?? false) ||
        (user?.isStrictManager ?? false);

    if (!isOwnerOrManager) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
      return;
    }

    try {
      final service = ref.read(attendanceServiceProvider);
      final settings = await service.getShopSettings();
      if (mounted) {
        setState(() {
          _shopNameController.text = settings['shopName'] ?? 'Default Shop';
          final coords = settings['coordinates'] as Map<String, dynamic>? ?? {};
          _latController.text = (coords['lat'] ?? 0).toString();
          _lngController.text = (coords['lng'] ?? 0).toString();
          _radiusController.text = (settings['radius'] ?? 50).toString();
          _secretKeyController.text = settings['secretKey'] ?? '';
          _allowManagerSelfAttendance =
              settings['allowManagerSelfAttendance'] ?? false;
          _allowStaffSelfAttendance =
              settings['allowStaffSelfAttendance'] ?? false;
        });
      }
    } catch (e) {
      debugPrint('Error loading shop settings: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _saveSettings() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSaving = true);
    try {
      final service = ref.read(attendanceServiceProvider);
      await service.updateShopSettings({
        'shopName': _shopNameController.text.trim(),
        'coordinates': {
          'lat': double.tryParse(_latController.text) ?? 0,
          'lng': double.tryParse(_lngController.text) ?? 0,
        },
        'radius': int.tryParse(_radiusController.text) ?? 50,
        'secretKey': _secretKeyController.text.trim(),
        'allowManagerSelfAttendance': _allowManagerSelfAttendance,
        'allowStaffSelfAttendance': _allowStaffSelfAttendance,
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.settingsSavedSuccess),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      final message = e is Failure ? e.message : e.toString();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.failedToSave(message)),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  void dispose() {
    _shopNameController.dispose();
    _latController.dispose();
    _lngController.dispose();
    _radiusController.dispose();
    _secretKeyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final l10n = context.l10n;
    final authState = ref.watch(authProvider);
    final user = authState.user;
    final isOwnerOrManager = (user?.isOwner ?? false) ||
        (user?.isAdmin ?? false) ||
        (user?.isStrictManager ?? false);
    final currentLocale = ref.watch(appLocaleProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(isOwnerOrManager ? l10n.shopSettings : context.tr('Settings')),
        actions: [
          if (isOwnerOrManager && !_isLoading)
            TextButton.icon(
              onPressed: _isSaving ? null : _saveSettings,
              icon: _isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.save_rounded),
              label: Text(l10n.save),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── 1. ACCOUNT PROFILE CARD (ALL USERS) ──
                    _buildAccountCard(user, theme, isDark),
                    const SizedBox(height: 24),

                    // ── 2. LANGUAGE PREFERENCES (ALL USERS) ──
                    _buildSectionHeader(
                      theme,
                      icon: Icons.language_rounded,
                      title: context.tr('Language Preferences'),
                      subtitle: context.tr('Choose your preferred application language'),
                    ),
                    const SizedBox(height: 12),
                    _buildLanguageCard(context, currentLocale, theme, isDark),
                    const SizedBox(height: 28),

                    // ── 3. SHOP & ATTENDANCE SETTINGS (MANAGERS / OWNERS ONLY) ──
                    if (isOwnerOrManager) ...[
                      _buildSectionHeader(
                        theme,
                        icon: Icons.store_rounded,
                        title: l10n.shopDetails,
                        subtitle: l10n.shopDetailsSubtitle,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _shopNameController,
                        decoration: _inputDecoration(
                            l10n.shopName, Icons.storefront_rounded),
                        validator: (v) =>
                            (v?.isEmpty ?? true) ? l10n.requiredField : null,
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _latController,
                              decoration: _inputDecoration(
                                  l10n.latitude, Icons.my_location_rounded),
                              keyboardType: const TextInputType.numberWithOptions(
                                  decimal: true),
                              validator: (v) => (v?.isEmpty ?? true)
                                  ? l10n.requiredField
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: _lngController,
                              decoration: _inputDecoration(
                                  l10n.longitude, Icons.my_location_rounded),
                              keyboardType: const TextInputType.numberWithOptions(
                                  decimal: true),
                              validator: (v) => (v?.isEmpty ?? true)
                                  ? l10n.requiredField
                                  : null,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _radiusController,
                        decoration: _inputDecoration(
                            l10n.attendanceRadius, Icons.radar_rounded),
                        keyboardType: TextInputType.number,
                        validator: (v) =>
                            (v?.isEmpty ?? true) ? l10n.requiredField : null,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _secretKeyController,
                        decoration: _inputDecoration(
                            l10n.qrSecretKey, Icons.vpn_key_rounded),
                        validator: (v) =>
                            (v?.isEmpty ?? true) ? l10n.requiredField : null,
                      ),
                      const SizedBox(height: 32),

                      // ── SELF-ATTENDANCE SECTION ──
                      _buildSectionHeader(
                        theme,
                        icon: Icons.fingerprint_rounded,
                        title: l10n.selfAttendanceSettings,
                        subtitle: l10n.selfAttendanceSubtitle,
                      ),
                      const SizedBox(height: 16),
                      _buildToggleCard(
                        theme: theme,
                        isDark: isDark,
                        icon: Icons.admin_panel_settings_rounded,
                        iconColor: Colors.deepPurple,
                        title: l10n.managerSelfAttendance,
                        subtitle: l10n.managerSelfAttendanceSubtitle,
                        value: _allowManagerSelfAttendance,
                        onChanged: (v) =>
                            setState(() => _allowManagerSelfAttendance = v),
                      ),
                      const SizedBox(height: 12),
                      _buildToggleCard(
                        theme: theme,
                        isDark: isDark,
                        icon: Icons.person_rounded,
                        iconColor: Colors.blue,
                        title: l10n.staffSelfAttendance,
                        subtitle: l10n.staffSelfAttendanceSubtitle,
                        value: _allowStaffSelfAttendance,
                        onChanged: (v) =>
                            setState(() => _allowStaffSelfAttendance = v),
                      ),
                      const SizedBox(height: 24),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.amber.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(12),
                          border:
                              Border.all(color: Colors.amber.withOpacity(0.3)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline_rounded,
                                color: Colors.amber.shade700, size: 20),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                l10n.selfAttendanceInfo,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: Colors.amber.shade800,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      // Staff Info Card
                      _buildStaffInfoCard(context, theme, isDark),
                    ],

                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildAccountCard(User? user, ThemeData theme, bool isDark) {
    final name = user?.displayName ?? user?.name ?? context.tr('Staff Member');
    final email = user?.email ?? '';
    final role = user?.roleLabel ?? (user?.rawRole ?? 'STAFF').toUpperCase();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurface : AppTheme.lightSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: isDark ? AppTheme.darkBorder : AppTheme.lightBorder),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: AppTheme.primary.withOpacity(0.12),
            child: Text(
              name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'U',
              style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primary),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style:
                      const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                if (email.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    email,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppTheme.primary.withOpacity(0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              role,
              style: const TextStyle(
                color: AppTheme.primary,
                fontWeight: FontWeight.bold,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageCard(
      BuildContext context, AppLocale currentLocale, ThemeData theme, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurface : AppTheme.lightSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: isDark ? AppTheme.darkBorder : AppTheme.lightBorder),
      ),
      child: Column(
        children: [
          RadioListTile<AppLocale>(
            value: AppLocale.english,
            groupValue: currentLocale,
            title: const Text('English (US)',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            secondary: const Text('🇺🇸', style: TextStyle(fontSize: 22)),
            onChanged: (val) {
              if (val != null) {
                ref.read(appLocaleProvider.notifier).setLocale(val);
              }
            },
          ),
          const Divider(height: 1),
          RadioListTile<AppLocale>(
            value: AppLocale.khmer,
            groupValue: currentLocale,
            title: const Text('ភាសាខ្មែរ (Khmer)',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            secondary: const Text('🇰🇭', style: TextStyle(fontSize: 22)),
            onChanged: (val) {
              if (val != null) {
                ref.read(appLocaleProvider.notifier).setLocale(val);
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildStaffInfoCard(
      BuildContext context, ThemeData theme, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.blue.withOpacity(0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.blue.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          const Icon(Icons.verified_user_rounded, color: Colors.blue, size: 24),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('Staff Account Connected'),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: Colors.blue),
                ),
                const SizedBox(height: 4),
                Text(
                  context.tr(
                      'Shop location and attendance parameters are managed by your Administrator.'),
                  style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white70 : Colors.black87),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(ThemeData theme,
      {required IconData icon,
      required String title,
      required String subtitle}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 22, color: AppTheme.primary),
            const SizedBox(width: 10),
            Text(
              title,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.only(left: 32),
          child: Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey),
          ),
        ),
      ],
    );
  }

  Widget _buildToggleCard({
    required ThemeData theme,
    required bool isDark,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurface : AppTheme.lightSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: value
              ? iconColor.withOpacity(0.4)
              : (isDark ? AppTheme.darkBorder : AppTheme.lightBorder),
        ),
        boxShadow: value
            ? [
                BoxShadow(
                    color: iconColor.withOpacity(0.08),
                    blurRadius: 8,
                    offset: const Offset(0, 2))
              ]
            : null,
      ),
      child: SwitchListTile(
        secondary: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: iconColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: iconColor, size: 22),
        ),
        title: Text(title,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
        value: value,
        onChanged: onChanged,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  InputDecoration _inputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );
  }
}
