import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/colors.dart';
import '../../../app/theme/typography.dart';
import '../../../core/design_system/app_button.dart';
import '../../../core/design_system/hairline_divider.dart';
import '../../quote/application/quote_providers.dart';

/// Settings is part of the neutral canvas, not a mood.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  static const String _registerUrl = 'api-ninjas.com/register';

  final TextEditingController _keyController = TextEditingController();
  bool _loading = true;
  bool _hasKey = false;
  bool _obscure = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final store = ref.read(apiKeyStoreProvider);
    var hasKey = false;
    try {
      hasKey = await store.read() != null;
    } on Object {
      hasKey = false;
    }
    if (!mounted) return;
    setState(() {
      _hasKey = hasKey;
      _loading = false;
    });
  }

  Future<void> _save() async {
    final candidate = _keyController.text.trim();
    if (candidate.isEmpty) return;
    setState(() => _saving = true);
    var saved = false;
    try {
      await ref.read(apiKeyStoreProvider).save(candidate);
      saved = true;
    } on Object {
      saved = false;
    }
    if (!mounted) return;
    if (!saved) {
      setState(() => _saving = false);
      _showMessage('Could not save the key on this device.');
      return;
    }
    _keyController.clear();
    setState(() {
      _saving = false;
      _hasKey = true;
      _obscure = true;
    });
    _showMessage('API key saved on this device.');
  }

  Future<void> _clear() async {
    setState(() => _saving = true);
    var cleared = false;
    try {
      await ref.read(apiKeyStoreProvider).clear();
      cleared = true;
    } on Object {
      cleared = false;
    }
    if (!mounted) return;
    if (!cleared) {
      setState(() => _saving = false);
      _showMessage('Could not remove the key. Try again.');
      return;
    }
    _keyController.clear();
    setState(() {
      _saving = false;
      _hasKey = false;
    });
    _showMessage('API key removed.');
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copyRegisterLink() async {
    await Clipboard.setData(const ClipboardData(text: 'https://$_registerUrl'));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Register link copied.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    const palette = AppColors.neutral;
    final canSave = _keyController.text.trim().isNotEmpty && !_saving;

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: 'Back',
                    icon: const Icon(Icons.arrow_back_rounded, size: 20),
                    color: palette.ink,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Settings',
                    style: AppType.serif(
                      size: 24,
                      weight: 600,
                      height: 1.1,
                      letterSpacing: -0.4,
                      color: palette.ink,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 32),
              Text(
                'API KEY',
                style: AppType.sans(
                  size: 10,
                  weight: 700,
                  letterSpacing: 1.5,
                  color: palette.muted,
                ),
              ),
              const SizedBox(height: 10),
              if (_loading)
                const SizedBox(height: 56)
              else
                TextField(
                  controller: _keyController,
                  obscureText: _obscure,
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: TextInputType.visiblePassword,
                  onChanged: (_) => setState(() {}),
                  style: AppType.sans(size: 14, color: palette.ink),
                  decoration: InputDecoration(
                    hintText: _hasKey
                        ? 'A key is saved. Type a new one to replace it.'
                        : 'Paste your API Ninjas key',
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _obscure = !_obscure),
                      tooltip: _obscure ? 'Show key' : 'Hide key',
                      icon: Icon(
                        _obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 18,
                      ),
                      color: palette.muted,
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              Text(
                'Stored in the device keystore. Never logged, never shipped in the app.',
                style: AppType.sans(size: 12, color: palette.muted),
              ),
              const SizedBox(height: 20),
              Row(
                children: <Widget>[
                  AppButton(
                    label: _saving ? 'Saving...' : 'Save key',
                    onPressed: canSave ? _save : null,
                    palette: palette,
                  ),
                  if (_hasKey) ...<Widget>[
                    const SizedBox(width: 10),
                    AppButton(
                      label: 'Clear',
                      variant: AppButtonVariant.ghost,
                      onPressed: _saving ? null : _clear,
                      palette: palette,
                    ),
                  ],
                ],
              ),
              const Spacer(),
              HairlineDivider(color: palette.hairline),
              const SizedBox(height: 14),
              Semantics(
                button: true,
                label: 'Copy registration link',
                child: InkWell(
                  onTap: _copyRegisterLink,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      children: <Widget>[
                        Text(
                          'Get a key at ',
                          style: AppType.sans(size: 13, color: palette.muted),
                        ),
                        Text(
                          _registerUrl,
                          style: AppType.sans(
                            size: 13,
                            weight: 600,
                            color: palette.accent,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.content_copy_rounded,
                          size: 13,
                          color: palette.accent,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
