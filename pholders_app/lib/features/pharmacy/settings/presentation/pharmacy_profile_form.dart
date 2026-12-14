import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../shared/utils/responsive_helper.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/widgets/settings_shell.dart';
import '../data/pharmacy_profile.dart';
import 'pharmacy_settings_frame.dart';

export 'pharmacy_settings_frame.dart' show openPharmacySetting;
import '../../../../shared/widgets/logo_loader.dart';

const Color _teal = Color(0xFF309CA3);
const Color _tealBorder = Color(0xFF6DD0D8);
const Color _textDark = Color(0xFF1F2937);
const Color _textMuted = Color(0xFF6B7280);
const Color _fieldBg = Color(0xFFE8F8F8);

/// One text box on a settings page, tied to a column of the pharmacy record.
class ProfileField {
  const ProfileField(
    this.column,
    this.label, {
    this.required = false,
    this.readOnly = false,
    this.hint,
    this.lines = 1,
  });

  final String column;
  final String label;
  final bool required;

  /// Shown but not sent: email and licence number change elsewhere.
  final bool readOnly;
  final String? hint;
  final int lines;
}

/// A titled group of fields.
class ProfileSection {
  const ProfileSection(this.title, this.fields);
  final String? title;
  final List<ProfileField> fields;
}

/// A file the pharmacy chose as its logo.
typedef PickedLogo = ({Uint8List bytes, String name});

/// Asks the pharmacy for an image file; null when they cancel.
typedef LogoPicker = Future<PickedLogo?> Function();

Future<PickedLogo?> _pickWithBrowser() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: logoTypes.keys.toList(),
    // The web has no path to read back from, so ask for the bytes.
    withData: true,
  );
  final file = result?.files.singleOrNull;
  final bytes = file?.bytes;
  if (file == null || bytes == null) return null;
  return (bytes: bytes, name: file.name);
}

/// A pharmacy settings page whose fields load from, and save to, the
/// pharmacy's record on the server.
class PharmacyProfileForm extends StatefulWidget {
  const PharmacyProfileForm({
    super.key,
    required this.title,
    required this.selectedItemId,
    this.sections = const [],
    this.includeHours = false,
    this.includeServices = false,
    this.includeLogo = false,
    this.repository,
    this.pickLogo,
  });

  final String title;
  final String selectedItemId;
  final List<ProfileSection> sections;

  /// Weekday, Saturday and Sunday opening hours, and open around the clock.
  final bool includeHours;

  /// Delivery, delivery radius, website and description.
  final bool includeServices;

  /// The pharmacy's logo, which patients see beside its name. It uploads
  /// as soon as it is chosen, apart from Save.
  final bool includeLogo;

  /// Injected by tests; the app uses the registered one.
  final PharmacyProfileRepository? repository;

  /// Injected by tests; the app opens the browser's file chooser.
  final LogoPicker? pickLogo;

  @override
  State<PharmacyProfileForm> createState() => _PharmacyProfileFormState();
}

class _PharmacyProfileFormState extends State<PharmacyProfileForm> {
  late final PharmacyProfileRepository _repo =
      widget.repository ?? sl<PharmacyProfileRepository>();
  final _form = GlobalKey<FormState>();

  final _controllers = <String, TextEditingController>{};
  final _weekdayHours = TextEditingController();
  final _saturdayHours = TextEditingController();
  final _sundayHours = TextEditingController();
  final _radius = TextEditingController();
  bool _open24 = false;
  bool _delivers = false;

  PharmacyProfile? _profile;
  bool _logoBusy = false;
  String? _logoProblem;
  bool _loading = true;
  bool _saving = false;
  String? _loadError;

  Iterable<ProfileField> get _fields =>
      widget.sections.expand((section) => section.fields);

  @override
  void initState() {
    super.initState();
    for (final field in _fields) {
      _controllers[field.column] = TextEditingController();
    }
    if (widget.includeServices) {
      _controllers['website'] = TextEditingController();
      _controllers['description'] = TextEditingController();
    }
    _load();
  }

  @override
  void dispose() {
    for (final c in [
      ..._controllers.values,
      _weekdayHours,
      _saturdayHours,
      _sundayHours,
      _radius,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final profile = await _repo.fetch();
      if (!mounted) return;
      _fill(profile);
      setState(() => _loading = false);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = _messageFor(error, 'Your details could not be loaded.');
      });
    }
  }

  void _fill(PharmacyProfile profile) {
    _profile = profile;
    for (final entry in _controllers.entries) {
      entry.value.text = profile.text(entry.key);
    }
    final hours = profile.operatingHours;
    _weekdayHours.text = hoursToText(hours['monday']);
    _saturdayHours.text = hoursToText(hours['saturday']);
    _sundayHours.text = hoursToText(hours['sunday']);
    _open24 = profile.flag('is_24_hours');
    _delivers = profile.flag('delivery_available');
    final radius = double.tryParse(profile.text('delivery_radius'));
    _radius.text = radius == null
        ? ''
        : (radius == radius.roundToDouble()
            ? radius.toStringAsFixed(0)
            : radius.toString());
  }

  Map<String, dynamic> _changes() {
    String? blankToNull(String text) =>
        text.trim().isEmpty ? null : text.trim();

    final changes = <String, dynamic>{};
    for (final field in _fields) {
      if (field.readOnly) continue;
      final text = _controllers[field.column]!.text;
      // Any of these, even unchanged, makes the backend place the pharmacy
      // on the map again, and warn that it is only roughly placed.
      if (_locationColumns.contains(field.column) &&
          text.trim() == _profile!.text(field.column).trim()) {
        continue;
      }
      changes[field.column] = field.required ? text.trim() : blankToNull(text);
    }
    if (widget.includeHours) {
      final weekday = hoursFromText(_weekdayHours.text)!;
      changes['is_24_hours'] = _open24;
      changes['operating_hours'] = {
        for (final day in weekdays) day: weekday,
        'saturday': hoursFromText(_saturdayHours.text)!,
        'sunday': hoursFromText(_sundayHours.text)!,
      };
    }
    if (widget.includeServices) {
      changes['delivery_available'] = _delivers;
      changes['delivery_radius'] =
          _delivers ? double.tryParse(_radius.text.trim()) : null;
      changes['website'] = blankToNull(_controllers['website']!.text);
      changes['description'] = blankToNull(_controllers['description']!.text);
    }
    return changes;
  }

  static const _locationColumns = {'address', 'city', 'province'};

  Future<void> _save() async {
    if (_saving || _profile == null) return;
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final (:profile, :location) = await _repo.save(_changes());
      if (!mounted) return;
      setState(() {
        _fill(profile);
        _saving = false;
      });
      // Whether the pharmacy is exactly on the map decides whether nearby
      // patients find it.
      final notice = location.notice('pharmacy');
      if (notice == null) {
        AppFeedback.success(context, 'Your pharmacy profile is saved');
      } else {
        AppFeedback.info(context, 'Your pharmacy profile is saved. $notice');
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppFeedback.error(
          context, _messageFor(error, 'Your changes were not saved.'),
          title: 'Profile not saved');
    }
  }

  // ─── Layout ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return PharmacySettingsLayout(
      selectedItemId: widget.selectedItemId,
      child: Form(
        key: _form,
        child: pharmacySettingsCard(
          context,
          title: widget.title,
          trailing: _profile == null ? null : _saveButton(compact: true),
          children: _content(),
        ),
      ),
    );
  }

  List<Widget> _content() {
    if (_loading) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 48),
          child: Center(child: LogoLoader()),
        ),
      ];
    }
    final loadError = _loadError;
    if (loadError != null) {
      return [
        const SizedBox(height: 14),
        Text(loadError, style: const TextStyle(color: _textMuted)),
        TextButton(onPressed: _load, child: const Text('Try again')),
      ];
    }
    return [
      if (widget.includeLogo) _logo(),
      for (final section in widget.sections) ...[
        if (section.title != null) _sectionTitle(section.title!),
        for (final field in section.fields) _textField(field),
        const SizedBox(height: 12),
      ],
      if (widget.includeHours) ..._hours(),
      if (widget.includeServices) ..._services(),
      const SizedBox(height: 8),
      Align(alignment: Alignment.centerRight, child: _saveButton()),
    ];
  }

  // ─── Logo ──────────────────────────────────────────────────────────────────

  Future<void> _chooseLogo() async {
    final picked = await (widget.pickLogo ?? _pickWithBrowser)();
    if (picked == null || !mounted) return;
    final dot = picked.name.lastIndexOf('.');
    final type = dot < 0
        ? null
        : logoTypes[picked.name.substring(dot + 1).toLowerCase()];
    if (type == null) {
      setState(() => _logoProblem = 'Choose a JPEG, PNG or WEBP image.');
      return;
    }
    if (picked.bytes.lengthInBytes > maxLogoBytes) {
      final mb = (picked.bytes.lengthInBytes / (1024 * 1024))
          .toStringAsFixed(1);
      setState(() => _logoProblem = 'That image is ${mb}MB. The limit is 5MB.');
      return;
    }
    setState(() {
      _logoBusy = true;
      _logoProblem = null;
    });
    try {
      var url = await _repo.uploadLogo(
        bytes: picked.bytes,
        filename: picked.name,
        contentType: type,
      );
      // The server did not say where it put it: ask for the record again.
      url ??= (await _repo.fetch()).text('profile_image');
      if (!mounted) return;
      setState(() {
        _profile = _profile?.withLogo(url);
        _logoBusy = false;
      });
      AppFeedback.success(context, 'Your logo is updated');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _logoBusy = false;
        _logoProblem = _messageFor(error, 'Your logo was not uploaded.');
      });
    }
  }

  Future<void> _removeLogo() async {
    setState(() {
      _logoBusy = true;
      _logoProblem = null;
    });
    try {
      await _repo.removeLogo();
      if (!mounted) return;
      setState(() {
        _profile = _profile?.withLogo(null);
        _logoBusy = false;
      });
      AppFeedback.success(context, 'Your logo is removed');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _logoBusy = false;
        _logoProblem = _messageFor(error, 'Your logo was not removed.');
      });
    }
  }

  Widget _logo() {
    final url = _profile?.logoUrl;
    const placeholder = Center(
      child: Icon(Icons.storefront_outlined, size: 36, color: _teal),
    );
    final preview = Container(
      key: const ValueKey('pharmacy-logo'),
      width: 88,
      height: 88,
      decoration: BoxDecoration(
        color: _fieldBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _tealBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: url == null
          ? placeholder
          : Image.network(
              url,
              key: ValueKey(url),
              fit: BoxFit.cover,
              errorBuilder: (context, _, __) => placeholder,
            ),
    );
    final buttons = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _smallButton(
          key: 'pharmacy-logo-upload',
          label: _logoBusy
              ? 'Working…'
              : (url == null ? 'Upload logo' : 'Change logo'),
          filled: true,
          onTap: _logoBusy ? null : _chooseLogo,
        ),
        if (url != null)
          _smallButton(
            key: 'pharmacy-logo-remove',
            label: 'Remove',
            filled: false,
            onTap: _logoBusy ? null : _removeLogo,
          ),
      ],
    );
    final problem = _logoProblem;
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          preview,
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SettingsSectionTitle('Logo'),
                const SizedBox(height: 4),
                const Text(
                  'Patients see it beside your name. JPEG, PNG or WEBP, up '
                  'to 5MB. It is saved as soon as you choose it.',
                  style: TextStyle(fontSize: 12, color: _textMuted),
                ),
                const SizedBox(height: 10),
                buttons,
                if (problem != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    problem,
                    key: const ValueKey('pharmacy-logo-problem'),
                    style:
                        const TextStyle(fontSize: 12, color: Color(0xFFCC1111)),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _smallButton({
    required String key,
    required String label,
    required bool filled,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: filled ? _teal : Colors.white,
      shape: StadiumBorder(
        side: filled ? BorderSide.none : const BorderSide(color: _tealBorder),
      ),
      child: InkWell(
        key: ValueKey(key),
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: filled ? Colors.white : _teal,
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _hours() {
    String? check(String? text) => hoursFromText(text ?? '') == null
        ? 'Use 24-hour times like 08:00-18:00, or Closed'
        : null;
    return [
      _sectionTitle('Operating Hours'),
      _switchRow(
        'Open 24 hours',
        _open24,
        (v) => setState(() => _open24 = v),
        key: 'open24',
      ),
      _row('Monday to Friday', _input(_weekdayHours, 'hours-weekday',
          hint: '08:00-18:00', validator: check)),
      _row('Saturday', _input(_saturdayHours, 'hours-saturday',
          hint: '09:00-13:00 or Closed', validator: check)),
      _row('Sunday', _input(_sundayHours, 'hours-sunday',
          hint: 'Closed', validator: check)),
      const SizedBox(height: 12),
    ];
  }

  List<Widget> _services() {
    return [
      _sectionTitle('Services'),
      _switchRow(
        'Delivers to patients',
        _delivers,
        (v) => setState(() => _delivers = v),
        key: 'delivers',
      ),
      if (_delivers)
        _row(
          'Delivery radius (km)',
          _input(_radius, 'radius', hint: '5', validator: (text) {
            final value = double.tryParse((text ?? '').trim());
            return value == null || value <= 0 ? 'Enter a distance in km' : null;
          }),
        ),
      _row('Website', _input(_controllers['website']!, 'website')),
      _row(
        'About the pharmacy',
        _input(_controllers['description']!, 'description', lines: 3),
      ),
      const SizedBox(height: 12),
    ];
  }

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: SettingsSectionTitle(text),
      );

  Widget _textField(ProfileField field) {
    return _row(
      field.required ? '${field.label} *' : field.label,
      _input(
        _controllers[field.column]!,
        field.column,
        hint: field.hint,
        lines: field.lines,
        readOnly: field.readOnly,
        validator: field.required
            ? (text) => (text ?? '').trim().isEmpty
                ? '${field.label} is needed'
                : null
            : null,
      ),
    );
  }

  /// Whether this is a phone, where each label sits over its field.
  bool get _compact => ResponsiveHelper.isMobile(context);

  Widget _row(String label, Widget input) => _compact
      ? Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(label,
                  style: const TextStyle(fontSize: 13, color: _textMuted)),
              const SizedBox(height: 6),
              input,
            ],
          ),
        )
      : Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 150,
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 13, color: _textMuted),
                ),
              ),
            ),
            Expanded(child: input),
          ],
        ),
      );

  Widget _input(
    TextEditingController controller,
    String key, {
    String? hint,
    int lines = 1,
    bool readOnly = false,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      key: ValueKey('pharmacy-field-$key'),
      controller: controller,
      readOnly: readOnly,
      maxLines: lines,
      validator: validator,
      style: TextStyle(
        fontSize: 13,
        color: readOnly ? _textMuted : _textDark,
      ),
      decoration: InputDecoration(
        hintText: hint,
        helperText: readOnly ? 'Contact support to change this' : null,
        filled: true,
        fillColor: _fieldBg,
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  Widget _switchRow(
    String label,
    bool value,
    ValueChanged<bool> onChanged, {
    required String key,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        SizedBox(
          width: _compact ? 130 : 150,
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: _textMuted),
          ),
        ),
        Switch(
          key: ValueKey('pharmacy-switch-$key'),
          value: value,
          activeThumbColor: _teal,
          onChanged: onChanged,
        ),
      ]),
    );
  }

  Widget _saveButton({bool compact = false}) {
    final label = _saving ? 'Saving…' : (compact ? 'Save' : 'Save Changes');
    return Material(
      color: compact ? _tealBorder : _teal,
      shape: const StadiumBorder(),
      child: InkWell(
        key: ValueKey(compact ? 'pharmacy-save-top' : 'pharmacy-save'),
        customBorder: const StadiumBorder(),
        onTap: _saving ? null : _save,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 20 : 24,
            vertical: compact ? 8 : 10,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: compact ? 12 : 13,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

String _messageFor(Object error, String fallback) {
  if (error is ApiException && error.message.trim().isNotEmpty) {
    return error.message;
  }
  return fallback;
}
