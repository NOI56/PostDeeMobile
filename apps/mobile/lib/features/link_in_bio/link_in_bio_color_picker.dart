import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import 'link_in_bio_localizations.dart';

/// Carries ownership into dialogs opened from a Link in Bio editor.
class BioOwnedModalScope extends InheritedWidget {
  const BioOwnedModalScope({super.key, required this.onOpened, required super.child});
  final void Function(ModalRoute<dynamic> route) onOpened;
  static BioOwnedModalScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<BioOwnedModalScope>();
  @override
  bool updateShouldNotify(BioOwnedModalScope oldWidget) => onOpened != oldWidget.onOpened;
}

String bioColorHex(Color color) =>
    '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}';

Future<String?> selectBioColor(BuildContext context, Color initial) async {
  final ownership = BioOwnedModalScope.maybeOf(context);
  final color = await showDialog<Color>(
      context: context, builder: (dialogContext) {
        final route = ModalRoute.of(dialogContext);
        if (route != null) ownership?.onOpened(route);
        return _BioColorPicker(initial: initial);
      });
  return color == null ? null : bioColorHex(color);
}

class _BioColorPicker extends StatefulWidget {
  const _BioColorPicker({required this.initial});
  final Color initial;
  @override
  State<_BioColorPicker> createState() => _BioColorPickerState();
}

class _BioColorPickerState extends State<_BioColorPicker> {
  late HSVColor _value = HSVColor.fromColor(widget.initial);
  Widget _slider(String key, String label, double value, double maximum,
          ValueChanged<double> onChanged) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PostDeeBalancedWrap(child: Text(label)),
        Slider(
            key: ValueKey(key),
            min: 0,
            max: maximum,
            value: value,
            onChanged: onChanged,
            activeColor: _value.toColor())
      ]);
  @override
  Widget build(BuildContext context) => AlertDialog(
          title: PostDeeBalancedWrap(child: Text(linkInBioText(context, 'เลือกสี', 'Choose a color'))),
          content: SizedBox(
              width: 320,
              child: SingleChildScrollView(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Container(
                        height: 52,
                        width: double.infinity,
                        decoration: BoxDecoration(
                            color: _value.toColor(),
                            border: Border.all(color: Colors.grey),
                            borderRadius: BorderRadius.circular(AppTheme.radiusSm))),
                    const SizedBox(height: 8),
                    PostDeeBalancedWrap(child: Text(bioColorHex(_value.toColor()))),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final hex in const [
                        'ffffff',
                        '111827',
                        '305d36',
                        'e85d24',
                        '8b5fbf',
                        '34d399',
                        'ef4444',
                        'f59e0b',
                        '3b82f6',
                        'ec4899',
                        '06b6d4',
                        '687065'
                      ])
                        Semantics(
                            label: linkInBioText(context, 'สี #$hex', 'Color #$hex'),
                            button: true,
                            child: PostDeePressFeedback(child: InkWell(
                                key: ValueKey('link-in-bio-color-swatch-$hex'),
                                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                                onTap: () => setState(() => _value =
                                    HSVColor.fromColor(
                                        Color(int.parse('ff$hex', radix: 16)))),
                                child: Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                        color: Color(
                                            int.parse('ff$hex', radix: 16)),
                                        border: Border.all(color: Colors.grey),
                                        borderRadius:
                                            BorderRadius.circular(AppTheme.radiusSm))))))
                    ]),
                    const SizedBox(height: 18),
                    _slider(
                        'link-in-bio-color-hue',
                        linkInBioText(context, 'เฉดสี', 'Hue'),
                        _value.hue,
                        360,
                        (value) =>
                            setState(() => _value = _value.withHue(value))),
                    _slider(
                        'link-in-bio-color-saturation',
                        linkInBioText(context, 'ความสดของสี', 'Saturation'),
                        _value.saturation,
                        1,
                        (value) => setState(
                            () => _value = _value.withSaturation(value))),
                    _slider(
                        'link-in-bio-color-brightness',
                        linkInBioText(context, 'ความสว่าง', 'Brightness'),
                        _value.value,
                        1,
                        (value) =>
                            setState(() => _value = _value.withValue(value))),
                  ]))),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: PostDeeBalancedWrap(child: Text(linkInBioText(context, 'ยกเลิก', 'Cancel')))),
            PostDeePressFeedback(child: FilledButton(
                key: const ValueKey('link-in-bio-color-confirm'),
                onPressed: () => Navigator.pop(context, _value.toColor()),
                child: PostDeeBalancedWrap(child: Text(linkInBioText(context, 'ใช้สีนี้', 'Use this color')))))
          ]);
}
