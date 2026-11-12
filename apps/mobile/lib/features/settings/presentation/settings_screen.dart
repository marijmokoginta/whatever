import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/colors.dart';
import '../../../app/theme/typography.dart';
import '../../../core/design_system/app_button.dart';
import '../../../core/design_system/hairline_divider.dart';
import '../../../core/storage/credential_store.dart';
import '../../quote/application/quote_providers.dart';
import '../../quote/domain/translation_language.dart';

/// Settings is part of the neutral canvas, not a mood (CONTRACTS §13).
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  static const String _registerUrl = 'https://api-ninjas.com/register';
  static const String _azureDocsUrl =
      'https://learn.microsoft.com/azure/ai-services/translator/';

  final TextEditingController _ninjasController = TextEditingController();
  final TextEditingController _azureKeyController = TextEditingController();
  final TextEditingController _regionController = TextEditingController();

  bool _loading = true;
  bool _hasNinjasKey = false;
  bool _hasAzureKey = false;
  bool _hasRegion = false;
  bool _obscureNinjas = true;
  bool _obscureAzure = true;
  bool _savingNinjas = false;
  bool _savingAzure = false;
  bool _savingRegion = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ninjasController.dispose();
    _azureKeyController.dispose();
    _regionController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    var hasNinjas = false;
    var hasAzure = false;
    var hasRegion = false;
    try {
      final store = ref.read(credentialStoreProvider);
      final values = await Future.wait<String?>(<Future<String?>>[
        store.read(apiNinjasKeyStorageKey),
        store.read(azureTranslatorKeyStorageKey),
        store.read(azureTranslatorRegionStorageKey),
      ]);
      hasNinjas = values[0] != null;
      hasAzure = values[1] != null;
      hasRegion = values[2] != null;
    } on Object {
      hasNinjas = false;
      hasAzure = false;
      hasRegion = false;
    }
    if (!mounted) return;
    setState(() {
      _hasNinjasKey = hasNinjas;
      _hasAzureKey = hasAzure;
      _hasRegion = hasRegion;
      _loading = false;
    });
  }

  Future<void> _saveSecret({
    required String storageKey,
    required String value,
    required TextEditingController controller,
    required void Function(bool) markSaving,
    required void Function() markSaved,
    required String successMessage,
  }) async {
    markSaving(true);
    try {
      await ref.read(credentialStoreProvider).save(storageKey, value);
    } on Object {
      if (!mounted) return;
      markSaving(false);
      _showMessage('Could not save on this device.');
      return;
    }
    if (!mounted) return;
    controller.clear();
    markSaved();
    markSaving(false);
    _showMessage(successMessage);
  }

  Future<void> _clearSecret({
    required String storageKey,
    required TextEditingController controller,
    required void Function(bool) markSaving,
    required void Function() markCleared,
    required String successMessage,
  }) async {
    markSaving(true);
    try {
      await ref.read(credentialStoreProvider).clear(storageKey);
    } on Object {
      if (!mounted) return;
      markSaving(false);
      _showMessage('Could not remove it. Try again.');
      return;
    }
    if (!mounted) return;
    controller.clear();
    markCleared();
    markSaving(false);
    _showMessage(successMessage);
  }

  Future<void> _saveNinjasKey() {
    final value = _ninjasController.text.trim();
    if (value.isEmpty) return Future<void>.value();
    return _saveSecret(
      storageKey: apiNinjasKeyStorageKey,
      value: value,
      controller: _ninjasController,
      markSaving: (saving) => setState(() => _savingNinjas = saving),
      markSaved: () => setState(() => _hasNinjasKey = true),
      successMessage: 'API Ninjas key saved.',
    );
  }

  Future<void> _clearNinjasKey() => _clearSecret(
        storageKey: apiNinjasKeyStorageKey,
        controller: _ninjasController,
        markSaving: (saving) => setState(() => _savingNinjas = saving),
        markCleared: () => setState(() => _hasNinjasKey = false),
        successMessage: 'API Ninjas key removed.',
      );

  Future<void> _saveAzureKey() {
    final value = _azureKeyController.text.trim();
    if (value.isEmpty) return Future<void>.value();
    return _saveSecret(
      storageKey: azureTranslatorKeyStorageKey,
      value: value,
      controller: _azureKeyController,
      markSaving: (saving) => setState(() => _savingAzure = saving),
      markSaved: () => setState(() => _hasAzureKey = true),
      successMessage: 'Azure Translator key saved.',
    );
  }

  Future<void> _clearAzureKey() => _clearSecret(
        storageKey: azureTranslatorKeyStorageKey,
        controller: _azureKeyController,
        markSaving: (saving) => setState(() => _savingAzure = saving),
        markCleared: () => setState(() => _hasAzureKey = false),
        successMessage: 'Azure Translator key removed.',
      );

  Future<void> _saveRegion() {
    final value = _regionController.text.trim();
    if (value.isEmpty) return Future<void>.value();
    return _saveSecret(
      storageKey: azureTranslatorRegionStorageKey,
      value: value,
      controller: _regionController,
      markSaving: (saving) => setState(() => _savingRegion = saving),
      markSaved: () => setState(() => _hasRegion = true),
      successMessage: 'Azure region saved.',
    );
  }

  Future<void> _clearRegion() => _clearSecret(
        storageKey: azureTranslatorRegionStorageKey,
        controller: _regionController,
        markSaving: (saving) => setState(() => _savingRegion = saving),
        markCleared: () => setState(() => _hasRegion = false),
        successMessage: 'Azure region removed.',
      );

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copyLink(String url, String message) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    _showMessage(message);
  }

  Future<void> _pickLanguage() async {
    final palette = AppColors.neutral;
    final current = ref.read(targetLanguageProvider).value ??
        TranslationLanguage.defaultLanguage;
    final selected = await showModalBottomSheet<TranslationLanguage>(
      context: context,
      backgroundColor: palette.surface,
      showDragHandle: true,
      builder: (sheetContext) {
        final height = MediaQuery.sizeOf(sheetContext).height;
        return SafeArea(
          child: SizedBox(
            height: height * 0.7,
            child: ListView.builder(
              padding: const EdgeInsets.only(bottom: 12),
              itemCount: TranslationLanguage.values.length,
              itemBuilder: (context, index) {
                final language = TranslationLanguage.values[index];
                final active = language == current;
                return ListTile(
                  title: Text(
                    language.label,
                    style: AppType.sans(
                      size: 15,
                      weight: active ? 600 : 400,
                      color: palette.ink,
                    ),
                  ),
                  trailing: active
                      ? Icon(Icons.check_rounded,
                          size: 18, color: palette.accent)
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop(language),
                );
              },
            ),
          ),
        );
      },
    );

    if (selected == null || selected == current) return;
    try {
      await ref.read(targetLanguageProvider.notifier).select(selected);
    } on Object {
      if (!mounted) return;
      _showMessage('Could not save the language on this device.');
      return;
    }
    if (!mounted) return;
    _showMessage('Translation language saved.');
  }

  @override
  Widget build(BuildContext context) {
    const palette = AppColors.neutral;
    final language = ref.watch(targetLanguageProvider).value ??
        TranslationLanguage.defaultLanguage;

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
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
              const SizedBox(height: 24),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const _SectionLabel('APPLICATION'),
                      const SizedBox(height: 10),
                      _ValueRow(
                        label: 'Application language',
                        value: 'English',
                      ),
                      const SizedBox(height: 8),
                      const _HelperText(
                        'The app is not translated. Only quote content can be '
                        'translated.',
                      ),
                      const SizedBox(height: 32),
                      const _SectionLabel('QUOTE PREFERENCES'),
                      const SizedBox(height: 6),
                      _ValueRow(
                        label: 'Quote Translation Language',
                        value: language.label,
                        onTap: _pickLanguage,
                      ),
                      const SizedBox(height: 8),
                      const _HelperText(
                        'Choose the language used for translated quotes. This '
                        'does not change the application language.',
                      ),
                      const SizedBox(height: 32),
                      const _SectionLabel('API CONFIGURATION'),
                      const SizedBox(height: 18),
                      if (_loading)
                        const SizedBox(height: 120)
                      else ...<Widget>[
                        _secretField(
                          label: 'API Ninjas key',
                          controller: _ninjasController,
                          hasValue: _hasNinjasKey,
                          hint: 'Paste your API Ninjas key',
                          helper: 'Stored in the device keystore. Never logged, '
                              'never shipped in the app.',
                          obscure: _obscureNinjas,
                          onToggleObscure: () => setState(
                            () => _obscureNinjas = !_obscureNinjas,
                          ),
                          saving: _savingNinjas,
                          onSave: _saveNinjasKey,
                          onClear: _hasNinjasKey ? _clearNinjasKey : null,
                          saveLabel: 'Save key',
                        ),
                        const SizedBox(height: 26),
                        _secretField(
                          label: 'Azure Translator key',
                          controller: _azureKeyController,
                          hasValue: _hasAzureKey,
                          hint: 'Paste your Azure Translator key',
                          helper: 'Used only to translate quote content. '
                              'Stored in the device keystore.',
                          obscure: _obscureAzure,
                          onToggleObscure: () => setState(
                            () => _obscureAzure = !_obscureAzure,
                          ),
                          saving: _savingAzure,
                          onSave: _saveAzureKey,
                          onClear: _hasAzureKey ? _clearAzureKey : null,
                          saveLabel: 'Save key',
                        ),
                        const SizedBox(height: 26),
                        _secretField(
                          label: 'Azure region',
                          controller: _regionController,
                          hasValue: _hasRegion,
                          hint: 'e.g. southeastasia',
                          helper: 'Optional. Leave empty for a global resource.',
                          obscure: false,
                          saving: _savingRegion,
                          onSave: _saveRegion,
                          onClear: _hasRegion ? _clearRegion : null,
                          saveLabel: 'Save region',
                        ),
                        const SizedBox(height: 30),
                        HairlineDivider(color: palette.hairline),
                        const SizedBox(height: 12),
                        _LinkRow(
                          prefix: 'Get a key at ',
                          link: 'api-ninjas.com/register',
                          semanticsLabel: 'Copy API Ninjas registration link',
                          onTap: () => _copyLink(
                            _registerUrl,
                            'Register link copied.',
                          ),
                        ),
                        _LinkRow(
                          prefix: 'Docs at ',
                          link: 'Azure Translator',
                          semanticsLabel: 'Copy Azure Translator docs link',
                          onTap: () => _copyLink(
                            _azureDocsUrl,
                            'Azure Translator docs link copied.',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _secretField({
    required String label,
    required TextEditingController controller,
    required bool hasValue,
    required String hint,
    required String helper,
    required bool obscure,
    required bool saving,
    required Future<void> Function() onSave,
    required Future<void> Function()? onClear,
    required String saveLabel,
    VoidCallback? onToggleObscure,
  }) {
    const palette = AppColors.neutral;
    final canSave = controller.text.trim().isNotEmpty && !saving;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: AppType.sans(size: 14, weight: 600, color: palette.ink),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          obscureText: obscure,
          autocorrect: false,
          enableSuggestions: false,
          keyboardType:
              obscure ? TextInputType.visiblePassword : TextInputType.text,
          onChanged: (_) => setState(() {}),
          style: AppType.sans(size: 14, color: palette.ink),
          decoration: InputDecoration(
            hintText: hasValue ? 'Saved — type a new value to replace it.' : hint,
            suffixIcon: onToggleObscure == null
                ? null
                : IconButton(
                    onPressed: onToggleObscure,
                    tooltip: obscure ? 'Show key' : 'Hide key',
                    icon: Icon(
                      obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 18,
                    ),
                    color: palette.muted,
                  ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          helper,
          style: AppType.sans(size: 12, color: palette.muted),
        ),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            AppButton(
              label: saving ? 'Saving...' : saveLabel,
              onPressed: canSave ? onSave : null,
              palette: palette,
            ),
            if (onClear != null) ...<Widget>[
              const SizedBox(width: 10),
              AppButton(
                label: 'Clear',
                variant: AppButtonVariant.ghost,
                onPressed: saving ? null : onClear,
                palette: palette,
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppType.sans(
        size: 10,
        weight: 700,
        letterSpacing: 1.5,
        color: AppColors.neutral.muted,
      ),
    );
  }
}

class _HelperText extends StatelessWidget {
  const _HelperText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppType.sans(
        size: 12,
        height: 1.45,
        color: AppColors.neutral.muted,
      ),
    );
  }
}

class _ValueRow extends StatelessWidget {
  const _ValueRow({
    required this.label,
    required this.value,
    this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const palette = AppColors.neutral;
    return Semantics(
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  label,
                  style: AppType.sans(
                    size: 14,
                    weight: 600,
                    color: palette.ink,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  style: AppType.sans(size: 14, color: palette.muted),
                ),
              ),
              if (onTap != null) ...<Widget>[
                const SizedBox(width: 6),
                Icon(
                  Icons.expand_more_rounded,
                  size: 18,
                  color: palette.muted,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.prefix,
    required this.link,
    required this.semanticsLabel,
    required this.onTap,
  });

  final String prefix;
  final String link;
  final String semanticsLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const palette = AppColors.neutral;
    return Semantics(
      button: true,
      label: semanticsLabel,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: <Widget>[
              Text(
                prefix,
                style: AppType.sans(size: 13, color: palette.muted),
              ),
              Text(
                link,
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
    );
  }
}
