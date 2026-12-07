import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../core/models/link_in_bio_appearance.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import 'link_in_bio_draft_store.dart';
import 'link_in_bio_color_picker.dart';
import 'link_in_bio_localizations.dart';
import 'link_in_bio_preview.dart';
import 'link_in_bio_theme_picker.dart';
import 'link_in_bio_ui_motion.dart';
import 'link_in_bio_theme_access.dart';
export 'link_in_bio_theme_picker.dart';

const bioFontOptions = {
  'anuphan': 'Anuphan • ตัวอย่างภาษาไทย',
  'prompt': 'Prompt • ตัวอย่างภาษาไทย',
  'system': 'ระบบ • ตัวอย่างภาษาไทย'
};
bool validBioColor(String value) =>
    RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value);

class BioColorField extends StatefulWidget {
  const BioColorField(
      {super.key,
      required this.label,
      required this.value,
      required this.onChanged,
      this.allowEmpty = false});
  final String label;
  final String? value;
  final ValueChanged<String?> onChanged;
  final bool allowEmpty;
  @override
  State<BioColorField> createState() => _BioColorFieldState();
}

class _BioColorFieldState extends State<BioColorField> {
  late final _controller = TextEditingController(text: widget.value ?? '');
  @override
  void didUpdateWidget(covariant BioColorField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value &&
        _controller.text.toLowerCase() != widget.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller.text.toLowerCase() != widget.value) {
          _controller.text = widget.value ?? '';
          setState(() {});
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pickColor() async {
    final value = await selectBioColor(
        context,
        validBioColor(_controller.text)
            ? bioColor(_controller.text)
            : Colors.blue);
    if (!mounted || value == null) return;
    _controller.text = value;
    widget.onChanged(value);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => TextFormField(
      controller: _controller,
      maxLength: 7,
      autocorrect: false,
      decoration: InputDecoration(
          labelText: MediaQuery.textScalerOf(context).scale(14) > 18
              ? null : localizeLinkInBioMessage(context, widget.label),
          label: MediaQuery.textScalerOf(context).scale(14) > 18
              ? PostDeeBalancedWrap(child: Text(localizeLinkInBioMessage(context, widget.label), softWrap: true)) : null,
          hintText: '#123456',
          counterText: '',
          suffixIcon: BioUiPress(
              child: IconButton(
                  key: ValueKey(
                      '${(widget.key as ValueKey?)?.value ?? widget.label}-picker'),
                  tooltip: linkInBioText(context, 'เลือก${widget.label}',
                      'Choose ${localizeLinkInBioMessage(context, widget.label).toLowerCase()}'),
                  onPressed: _pickColor,
                  icon: const Icon(Icons.color_lens_outlined))),
          prefixIcon: Padding(
              padding: const EdgeInsets.all(13),
              child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey),
                      borderRadius: BorderRadius.circular(4),
                      color: validBioColor(_controller.text)
                          ? bioColor(_controller.text)
                          : Colors.transparent)))),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: (value) => (widget.allowEmpty && (value ?? '').isEmpty) ||
              validBioColor(value ?? '')
          ? null
          : linkInBioText(context, 'กรอกรหัสสี เช่น #1A2B3C', 'Enter a color code, e.g. #1A2B3C'),
      onChanged: (value) {
        setState(() {});
        if (widget.allowEmpty && value.isEmpty) {
          widget.onChanged(null);
        } else if (validBioColor(value)) {
          widget.onChanged(value.toLowerCase());
        }
      });
}

class BioFontField extends StatelessWidget {
  const BioFontField(
      {super.key,
      required this.label,
      required this.value,
      required this.onChanged,
      this.allowDefault = false});
  final String label;
  final String? value;
  final ValueChanged<String?> onChanged;
  final bool allowDefault;
  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
      key: ValueKey('$label:$value'),
      initialValue: value ?? (allowDefault ? '' : 'anuphan'),
      isExpanded: true,
      isDense: MediaQuery.textScalerOf(context).scale(14) <= 18,
      itemHeight: MediaQuery.textScalerOf(context).scale(14) > 18 ? null : kMinInteractiveDimension,
      decoration: InputDecoration(
          labelText: MediaQuery.textScalerOf(context).scale(14) > 18
              ? null : localizeLinkInBioMessage(context, label),
          label: MediaQuery.textScalerOf(context).scale(14) > 18
              ? PostDeeBalancedWrap(child: Text(localizeLinkInBioMessage(context, label), softWrap: true)) : null),
      items: [
        if (allowDefault)
          DropdownMenuItem(value: '', child: Text(linkInBioText(context,
              'ใช้ฟอนต์ของธีม', 'Use theme font'))),
        for (final option in bioFontOptions.entries)
          DropdownMenuItem(
              value: option.key,
              child: Text(linkInBioText(context, option.value, switch (option.key) {
                'anuphan' => 'Anuphan • Sample text',
                'prompt' => 'Prompt • Sample text',
                _ => 'System • Sample text',
              }),
                  overflow: MediaQuery.textScalerOf(context).scale(14) > 18 ? TextOverflow.visible : TextOverflow.ellipsis,
                  style:
                      TextStyle(fontFamily: bioFont(option.key), fontSize: AppTheme.fontLabel)))
      ],
      onChanged: (value) => onChanged(value == '' ? null : value));
}

typedef BioImageUpload = Future<String?> Function(String slot);

class LinkInBioAppearanceEditor extends StatefulWidget {
  const LinkInBioAppearanceEditor(
      {super.key,
      required this.appearance,
      required this.storeName,
      required this.slug,
      required this.links,
      required this.images,
      required this.uploadImage,
      this.imageRevision,
      this.hasPremiumThemeAccess = false,
      this.premiumThemeAccess,
      this.beforeApply,
      this.showThemePicker = true});
  final LinkInBioAppearance appearance;
  final String storeName;
  final String slug;
  final List<LinkInBioCustomLink> links;
  final Map<String, Uint8List> images;
  final BioImageUpload uploadImage;
  final ValueListenable<int>? imageRevision;
  final bool showThemePicker;
  final bool hasPremiumThemeAccess;
  final ValueListenable<bool>? premiumThemeAccess;
  final Future<bool> Function(LinkInBioAppearance)? beforeApply;
  @override
  State<LinkInBioAppearanceEditor> createState() =>
      _LinkInBioAppearanceEditorState();
}

class _LinkInBioAppearanceEditorState extends State<LinkInBioAppearanceEditor> {
  final _form = GlobalKey<FormState>();
  final _scroll = ScrollController();
  // Store info edits the logo and description, and the theme sets section
  // colors and fonts, so this sheet keeps only what has no other home. Saved
  // values for the controls it no longer shows pass through unchanged.
  final _disclosures = {
    for (final id in ['advanced', 'images', 'buttons', 'featured', 'effects'])
      id: ExpansibleController(),
  };
  late LinkInBioAppearance _value = widget.appearance;
  late final _featuredLabel = TextEditingController(text: _value.featuredLabel);
  bool _uploading = false;
  bool _applying = false;
  bool get _hasAccess => widget.premiumThemeAccess?.value ?? widget.hasPremiumThemeAccess;
  bool get _styleLocked => !_hasAccess && bioRequiresThemeMembership(_value);
  LinkInBioAppearance get _effectiveAppearance => bioEffectiveThemeAppearance(
      _value, hasMembership: _hasAccess);
  String? _error;
  @override
  void dispose() {
    _featuredLabel.dispose();
    _scroll.dispose();
    for (final controller in _disclosures.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _change(LinkInBioAppearance value) {
    if (_styleLocked && !bioSameThemeStyle(_value, value)) return;
    setState(() => _value = value);
  }

  Widget _preview() {
    Widget preview() => LinkInBioPreview(
        storeName: widget.storeName,
        slug: widget.slug,
        links: widget.links,
        appearance: _effectiveAppearance,
        images: widget.images);
    final revision = widget.imageRevision;
    final content = revision == null
        ? preview()
        : ValueListenableBuilder<int>(
            valueListenable: revision, builder: (_, value, child) => preview());
    return BioPreviewViewport(
        key: const ValueKey('link-in-bio-decoration-preview'),
        height: widget.showThemePicker ? 200 : 120,
        appearance: _effectiveAppearance,
        child: content);
  }

  Future<void> _upload(String slot) async {
    if (_uploading) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final key = await widget.uploadImage(slot);
      if (!mounted || key == null) return;
      _change(switch (slot) {
        'cover' => _value.copyWith(coverKey: key),
        _ => _value.copyWith(
            background:
                _value.background.copyWith(imageKey: key, mode: 'image')),
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = error is FormatException
            ? error.message
            : 'อัปโหลดรูปไม่สำเร็จ กรุณาลองใหม่ รูปเดิมยังอยู่');
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Widget _section(String id, String title, List<Widget> children) =>
      ExpansionTile(
          key: ValueKey('link-in-bio-disclosure-$id'),
          enabled: !_styleLocked || !const {'effects', 'buttons'}.contains(id),
          controller: _disclosures[id],
          maintainState: true,
          tilePadding: const EdgeInsets.symmetric(horizontal: 4),
          childrenPadding: const EdgeInsets.fromLTRB(4, 4, 4, 16),
          shape: const Border(),
          collapsedShape: const Border(),
          title: PostDeeBalancedWrap(child: Text(title,
              key: ValueKey('link-in-bio-decoration-$id'),
              style:
                  const TextStyle(fontSize: AppTheme.fontBody, fontWeight: FontWeight.w600))),
          children: [
            IgnorePointer(
              ignoring: _styleLocked && const {'effects', 'buttons'}.contains(id),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children))
          ]);

  Widget _media(String slot, String label, String? key, VoidCallback remove) {
    final englishLabel = slot == 'cover' ? 'cover image' : 'background image';
    return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Wrap(spacing: 8, children: [
            BioUiPress(
                enabled: !_uploading,
                child: OutlinedButton(
                    key: ValueKey('link-in-bio-image-$slot'),
                    onPressed: _uploading ? null : () => _upload(slot),
                    child:
                        PostDeeBalancedWrap(child: Text(linkInBioText(context,
                            key == null ? 'เพิ่ม$label' : 'เปลี่ยน$label',
                            '${key == null ? 'Add' : 'Change'} $englishLabel'))))),
            if (key != null)
              BioUiPress(
                  enabled: !_uploading,
                  child: TextButton(
                      onPressed: _uploading ? null : remove,
                      child: PostDeeBalancedWrap(child: Text(linkInBioText(context, 'ลบ$label', 'Remove $englishLabel')))))
          ]));
  }

  Widget _effects() => _section(
      'effects',
      linkInBioText(context, 'ลูกเล่น', 'Effects'),
      [
        SwitchListTile.adaptive(
            key: const ValueKey('link-in-bio-effect-background'),
            contentPadding: EdgeInsets.zero,
            title: PostDeeBalancedWrap(child: Text(linkInBioText(context, 'พื้นหลังเคลื่อนไหว', 'Animated background'))),
            value: _value.effects.background,
            onChanged: (value) => _change(_value.copyWith(
                effects: _value.effects.copyWith(background: value)))),
        SwitchListTile.adaptive(
            key: const ValueKey('link-in-bio-effect-entrance'),
            contentPadding: EdgeInsets.zero,
            title: PostDeeBalancedWrap(child: Text(linkInBioText(context, 'ลิงก์ค่อย ๆ ปรากฏ', 'Fade in links'))),
            value: _value.effects.entrance,
            onChanged: (value) => _change(_value.copyWith(
                effects: _value.effects.copyWith(entrance: value)))),
        SwitchListTile.adaptive(
            key: const ValueKey('link-in-bio-effect-featured'),
            contentPadding: EdgeInsets.zero,
            title: PostDeeBalancedWrap(child: Text(linkInBioText(context, 'ปุ่มโปรโมชันเด่นขยับเบา ๆ', 'Gently animate the featured promotion'))),
            value: _value.effects.featured,
            onChanged: (value) => _change(_value.copyWith(
                effects: _value.effects.copyWith(featured: value)))),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
            key: ValueKey(
                'link-in-bio-effect-stickers-${_value.effects.stickers}'),
            initialValue: _value.effects.stickers,
            isExpanded: true,
            decoration: InputDecoration(labelText: linkInBioText(context, 'สติกเกอร์ลอย', 'Floating stickers')),
            items: [
              DropdownMenuItem(value: 'none', child: Text(linkInBioText(context, 'ไม่มี', 'None'))),
              DropdownMenuItem(value: 'hearts', child: Text(linkInBioText(context, 'หัวใจ', 'Hearts'))),
              DropdownMenuItem(value: 'flowers', child: Text(linkInBioText(context, 'ดอกไม้', 'Flowers'))),
              DropdownMenuItem(value: 'sparkles', child: Text(linkInBioText(context, 'ประกาย', 'Sparkles'))),
            ],
            onChanged: (value) => _change(_value.copyWith(
                effects: _value.effects.copyWith(stickers: value!)))),
        const SizedBox(height: 12),
        PostDeeBalancedWrap(child: Text(linkInBioText(context, 'ดูผลได้ในตัวอย่างด้านบน',
            'See each effect in the preview above.'),
            style: const TextStyle(fontSize: AppTheme.fontCaption))),
      ]);

  List<Widget> _advancedGroups() => [
        _section(
            'images',
            linkInBioText(context, 'ภาพและพื้นหลัง', 'Images and background'),
            [
              _media('cover', 'ภาพปก', _value.coverKey,
                  () => _change(_value.copyWith(coverKey: null))),
              _media(
                  'background',
                  'ภาพพื้นหลัง',
                  _value.background.imageKey,
                  () => _change(_value.copyWith(
                      background: _value.background
                          .copyWith(imageKey: null, mode:
                              _value.background.mode == 'image' ? 'solid' : _value.background.mode)))),
              const SizedBox(height: 8),
              if (!_styleLocked) ...[
              DropdownButtonFormField<String>(
                  key: ValueKey(
                      'link-in-bio-background-mode-${_value.background.mode}'),
                  initialValue: _value.background.mode,
                  isExpanded: true,
                  decoration:
                      InputDecoration(labelText: linkInBioText(context, 'รูปแบบพื้นหลัง', 'Background style')),
                  items: [
                    DropdownMenuItem(value: 'solid', child: Text(linkInBioText(context, 'สีเดียว', 'Solid color'))),
                    DropdownMenuItem(value: 'gradient', child: Text(linkInBioText(context, 'ไล่สี', 'Gradient'))),
                    DropdownMenuItem(
                        value: 'image', child: Text(linkInBioText(context, 'รูปภาพ', 'Image')))
                  ],
                  onChanged: (mode) => _change(_value.copyWith(
                      background: _value.background.copyWith(mode: mode!)))),
              const SizedBox(height: 10),
              BioColorField(
                  key: const ValueKey('link-in-bio-background-color'),
                  label: linkInBioText(context, 'สีพื้นหลัง', 'Background color'),
                  value: _value.background.color,
                  onChanged: (color) => _change(_value.copyWith(
                      background: _value.background.copyWith(color: color!)))),
              if (_value.background.mode == 'gradient') ...[
                const SizedBox(height: 10),
                BioColorField(
                    key: const ValueKey('link-in-bio-gradient-color'),
                    label: linkInBioText(context, 'สีที่สอง', 'Gradient end color'),
                    value: _value.background.gradientColor,
                    onChanged: (color) => _change(_value.copyWith(
                        background: _value.background
                            .copyWith(gradientColor: color!)))),
              ],
              if (_value.background.mode == 'image') ...[
                const SizedBox(height: 10),
                if (_value.background.imageKey == null)
                  PostDeeBalancedWrap(child: Text(linkInBioText(context, 'เพิ่มภาพพื้นหลังก่อนเผยแพร่', 'Add a background image before publishing'))),
                PostDeeBalancedWrap(child: Text(linkInBioText(context, 'ความมืดของพื้นหลัง ${_value.background.overlay}%',
                    'Background dimming ${_value.background.overlay}%'))),
                Slider(
                    min: 0,
                    max: 80,
                    divisions: 80,
                    value: _value.background.overlay.toDouble(),
                    onChanged: (value) => _change(_value.copyWith(
                        background: _value.background
                            .copyWith(overlay: value.round()))))
              ],
              ],
            ]),
        _section(
            'buttons',
            linkInBioText(context, 'สีและรูปทรงปุ่ม', 'Button colors and shape'),
            [
              BioColorField(
                  key: const ValueKey('link-in-bio-surface-color'),
                  label: linkInBioText(context, 'สีพื้นที่เนื้อหา', 'Content area color'),
                  value: _value.surfaceColor,
                  onChanged: (color) =>
                      _change(_value.copyWith(surfaceColor: color!))),
              const SizedBox(height: 10),
              BioColorField(
                  key: const ValueKey('link-in-bio-button-color'),
                  label: linkInBioText(context, 'สีพื้นปุ่ม', 'Button background color'),
                  value: _value.buttonColor,
                  onChanged: (color) =>
                      _change(_value.copyWith(buttonColor: color!))),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                  key: ValueKey('link-in-bio-radius-${_value.buttonRadius}'),
                  initialValue: _value.buttonRadius,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: linkInBioText(context, 'รูปทรงปุ่ม', 'Button shape')),
                  items: [
                    DropdownMenuItem(value: 'rounded', child: Text(linkInBioText(context, 'มุมมน', 'Rounded'))),
                    DropdownMenuItem(value: 'pill', child: Text(linkInBioText(context, 'โค้งเต็ม', 'Pill'))),
                    DropdownMenuItem(
                        value: 'square', child: Text(linkInBioText(context, 'มุมเหลี่ยม', 'Square corners'))),
                  ],
                  onChanged: (value) =>
                      _change(_value.copyWith(buttonRadius: value!))),
            ]),
        _section(
            'featured',
            linkInBioText(context, 'โปรโมชันเด่น', 'Featured promotion'),
            [
              TextFormField(
                  key: const ValueKey('link-in-bio-featured-label'),
                  controller: _featuredLabel,
                  maxLength: 40,
                  decoration:
                      InputDecoration(
                          labelText: MediaQuery.textScalerOf(context).scale(14) > 18
                              ? null : linkInBioText(context, 'หัวข้อโปรโมชันเด่น', 'Featured promotion heading'),
                          label: MediaQuery.textScalerOf(context).scale(14) > 18
                              ? PostDeeBalancedWrap(child: Text(linkInBioText(context, 'หัวข้อโปรโมชันเด่น', 'Featured promotion heading'), softWrap: true)) : null),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (value) => (value ?? '').length > 40
                      ? linkInBioText(context, 'หัวข้อโปรโมชันยาวเกิน 40 ตัวอักษร', 'Promotion heading: 40 characters max.')
                      : null,
                  onChanged: (value) {
                    if (value.length <= 40) {
                      _change(_value.copyWith(featuredLabel: value));
                    }
                  }),
              PostDeeBalancedWrap(child: Text(linkInBioText(context, 'ตั้งโปรโมชันเด่นได้จากเมนูของแต่ละลิงก์', "Set the featured promotion from a link's menu"))),
            ]),
      ];

  Future<void> _apply() async {
    if (_uploading || _applying) return;
    final invalid = _form.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      for (final field in invalid) {
        field.context.visitAncestorElements((element) {
          final ancestor = element.widget;
          if (ancestor is ExpansionTile) ancestor.controller?.expand();
          return true;
        });
      }
      return;
    }
    setState(() => _applying = true);
    try {
      final allowed = await widget.beforeApply?.call(_value) ??
          (!_styleLocked || bioSameThemeStyle(widget.appearance, _value));
      if (!mounted || !allowed) return;
      if (_styleLocked && !bioSameThemeStyle(widget.appearance, _value)) return;
      Navigator.pop(context, _value);
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      BioUiMotionScope(child: widget.premiumThemeAccess == null
          ? Builder(builder: _buildEditor)
          : ValueListenableBuilder<bool>(valueListenable: widget.premiumThemeAccess!,
              builder: (context, value, child) => _buildEditor(context)));

  Widget _buildEditor(BuildContext context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
          child: SizedBox(
              height: (MediaQuery.sizeOf(context).height -
                      MediaQuery.viewInsetsOf(context).bottom)
                  .clamp(0.0, MediaQuery.sizeOf(context).height * .9)
                  .toDouble(),
              // Transparent so the standard sheet surface shows through.
              child: Material(
                  type: MaterialType.transparency,
                  child: Column(children: [
                    // Keeps its own row: the close button is disabled during
                    // uploads. Spacing and title match PostDeeSheetHeader.
                    Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
                        child: Row(children: [
                          Expanded(
                              child: PostDeeBalancedWrap(child: Text(
                                  widget.showThemePicker
                                      ? linkInBioText(context, 'ตกแต่งหน้าเว็บ', 'Customize website')
                                      : linkInBioText(context, 'ตกแต่งเพิ่มเติม', 'More customization'),
                                  style: AppTheme.sectionTitle))),
                          BioUiPress(
                              enabled: !_uploading,
                              child: IconButton(
                                  tooltip: linkInBioText(context, 'ปิด', 'Close'),
                                  onPressed: _uploading
                                      ? null
                                      : () => Navigator.pop(context),
                                  icon: const Icon(Icons.close)))
                        ])),
                    Expanded(
                        child: Form(
                            key: _form,
                            child: SingleChildScrollView(
                                key: const ValueKey(
                                    'link-in-bio-decoration-scroll'),
                                controller: _scroll,
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _preview(),
                                      if (_styleLocked)
                                        PostDeeBalancedWrap(child: Text(linkInBioText(context,
                                            'ธีมเดิมยังเก็บไว้ให้ สมัครแพ็กเกจเพื่อกลับมาใช้ ตอนนี้ยังแก้ข้อความและรูปได้',
                                            'Your theme is kept. Subscribe to a paid plan to use it again. You can still edit text and images.'),
                                            key: const ValueKey('link-in-bio-premium-style-locked'))),
                                      const SizedBox(height: 16),
                                      if (widget.showThemePicker) ...[
                                        PostDeeBalancedWrap(child: Text(linkInBioText(context, 'เลือกธีม', 'Choose a theme'),
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w700))),
                                        const SizedBox(height: 10),
                                        BioThemePicker(
                                            hasPremiumThemeAccess: _hasAccess,
                                            premiumThemeAccess: widget.premiumThemeAccess,
                                            beforeApply: widget.beforeApply,
                                            appearance: _value,
                                            storeName: widget.storeName,
                                            slug: widget.slug,
                                            links: widget.links,
                                            images: widget.images,
                                            imageRevision: widget.imageRevision,
                                            enabled: !_uploading,
                                            onChanged: _change),
                                        const SizedBox(height: 8),
                                        PostDeeBalancedWrap(child: Text(linkInBioText(context,
                                            'เปลี่ยนธีมจะตั้งสีและฟอนต์ใหม่ ข้อความ รูป และลิงก์เดิมยังอยู่',
                                            'Changing the theme resets colors and fonts. Your text, images and links are kept.'),
                                            style: const TextStyle(fontSize: AppTheme.fontCaption))),
                                        const SizedBox(height: 8),
                                        _effects(),
                                        _section('advanced', linkInBioText(context, 'ตกแต่งเพิ่มเติม', 'More customization'),
                                            _advancedGroups()),
                                      ] else ...[
                                        _effects(),
                                        ..._advancedGroups(),
                                      ],
                                    ])))),
                    if (_uploading)
                      const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 16),
                          child: LinearProgressIndicator()),
                    if (_error != null)
                      Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: PostDeeBalancedWrap(child: Text(localizeLinkInBioMessage(context, _error!),
                              style: TextStyle(
                                  color: Theme.of(context).colorScheme.error)))),
                    Padding(
                        padding: const EdgeInsets.all(16),
                        child: SizedBox(
                            width: double.infinity,
                            child: BioUiPress(
                                enabled: !_uploading,
                                child: FilledButton(
                                    key: const ValueKey(
                                        'link-in-bio-decoration-done'),
                                    onPressed: _uploading || _applying ? null : _apply,
                                    child:
                                        PostDeeBalancedWrap(child: Text(linkInBioText(context, 'ใช้กับฉบับร่าง', 'Apply to draft'))))))),
                  ])))));
}
