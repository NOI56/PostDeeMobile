import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/auth/auth_session.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/network/api_error_message.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_card.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';

typedef TemplateLoader = Future<List<TextTemplateResult>> Function();
typedef TemplateCreator = Future<TextTemplateResult> Function({
  required String title,
  required String body,
});

typedef TemplateDeleter = Future<void> Function(String templateId);

enum _TemplateExitAction { discard, save }

/// Localized UI text. Without PostDee localizations (older tests and
/// previews) the screen keeps its original Thai copy.
String _templateText(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);

class TemplatesScreen extends StatefulWidget {
  const TemplatesScreen({
    super.key,
    this.loadTemplates,
    this.createTemplate,
    this.deleteTemplate,
  });

  final TemplateLoader? loadTemplates;
  final TemplateCreator? createTemplate;
  final TemplateDeleter? deleteTemplate;

  @override
  State<TemplatesScreen> createState() => _TemplatesScreenState();
}

class _TemplatesScreenState extends State<TemplatesScreen> {
  final _sessions = PostDeeAuthSessionStore.instance;
  late final AuthSessionBinding _screenSession;
  late final PostDeeApiClient _apiClient;
  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();
  final List<TextTemplateResult> _templates = [];
  bool _isLoading = false;
  bool _isSaving = false;
  bool _hasLoaded = false;
  bool _allowPop = false;
  bool _isConfirmingExit = false;
  DialogRoute<_TemplateExitAction>? _exitDialogRoute;
  String? _errorMessage;

  String _text(String thai, String english) =>
      _templateText(context, thai, english);

  String get _languageCode => postDeeLanguageCode(context);

  bool get _canUseScreen => mounted && _screenSession.isCurrent;
  bool get _hasUnsavedChanges =>
      _titleController.text.isNotEmpty || _bodyController.text.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _screenSession = _sessions.captureSession();
    _apiClient = PostDeeApiClient(sessionBinding: _screenSession);
    _sessions.addListener(_handleSessionChanged);
    unawaited(_loadTemplates());
  }

  @override
  void dispose() {
    _sessions.removeListener(_handleSessionChanged);
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  void _handleSessionChanged() {
    if (!mounted || _screenSession.isCurrent) return;
    final dialog = _exitDialogRoute;
    _exitDialogRoute = null;
    if (dialog != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (dialog.isActive) dialog.navigator?.removeRoute(dialog);
      });
    }
    setState(() {
      _templates.clear();
      _titleController.clear();
      _bodyController.clear();
      _isLoading = false;
      _isSaving = false;
      _hasLoaded = false;
      _errorMessage = _text('คุณสลับบัญชี PostDee แล้ว กรุณาเปิดหน้าเทมเพลตอีกครั้ง',
          'You switched PostDee accounts. Please reopen Templates.');
    });
  }

  Future<void> _confirmExit() async {
    if (!_canUseScreen || _isConfirmingExit || _isSaving) return;
    _isConfirmingExit = true;
    final route = DialogRoute<_TemplateExitAction>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: PostDeeBalancedWrap(child: Text(_text('ยังไม่ได้บันทึกเทมเพลต', 'Template not saved'))),
        content: PostDeeBalancedWrap(child: Text(_text('ต้องการบันทึกข้อความก่อนออกจากหน้านี้ไหม?',
            'Save this text before you leave?'))),
        scrollable: true,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: PostDeeBalancedWrap(child: Text(_text('แก้ต่อ', 'Keep editing'))),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(_TemplateExitAction.discard),
            child: PostDeeBalancedWrap(child: Text(_text('ออกโดยไม่บันทึก', 'Leave without saving'))),
          ),
          PostDeePressFeedback(child: FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(_TemplateExitAction.save),
            child: PostDeeBalancedWrap(child: Text(_text('บันทึกและออก', 'Save and leave'))),
          )),
        ],
      ),
    );
    _exitDialogRoute = route;
    try {
      final action =
          await Navigator.of(context, rootNavigator: true).push(route);
      if (!_canUseScreen) return;
      if (action == _TemplateExitAction.discard) {
        _leave();
      } else if (action == _TemplateExitAction.save) {
        final saved = await _saveTemplate();
        if (_canUseScreen && saved && !_hasUnsavedChanges) _leave();
      }
    } finally {
      if (identical(_exitDialogRoute, route)) _exitDialogRoute = null;
      _isConfirmingExit = false;
    }
  }

  void _leave() {
    if (!_canUseScreen) return;
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_canUseScreen) return;
      if (ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      } else {
        setState(() => _allowPop = false);
      }
    });
  }

  Future<void> _loadTemplates() async {
    if (!_canUseScreen || _isLoading || _isSaving) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final loader = widget.loadTemplates ?? _apiClient.listTemplates;
      final templates = await loader();

      if (!_canUseScreen) {
        return;
      }

      setState(() {
        _templates
          ..clear()
          ..addAll(templates);
        _hasLoaded = true;
      });
    } on ApiException catch (error) {
      if (!_canUseScreen) {
        return;
      }

      setState(() {
        _errorMessage = apiErrorMessage(error,
            languageCode: _languageCode,
            fallbackMessage: _text('โหลดเทมเพลตไม่สำเร็จ กรุณาลองใหม่',
                'Could not load templates. Please try again.'));
      });
    } catch (error) {
      if (!_canUseScreen) {
        return;
      }

      setState(() {
        _errorMessage = apiErrorMessage(error,
            languageCode: _languageCode,
            fallbackMessage: _text('โหลดเทมเพลตไม่สำเร็จ กรุณาลองใหม่',
                'Could not load templates. Please try again.'));
      });
    } finally {
      if (_canUseScreen) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<bool> _saveTemplate() async {
    if (!_canUseScreen || _isSaving) return false;
    if (_isLoading) {
      setState(() => _errorMessage = _text(
          'กำลังโหลดรายการ กรุณารอสักครู่ก่อนบันทึก',
          'Templates are still loading. Please wait before saving.'));
      return false;
    }
    final originalTitle = _titleController.text;
    final originalBody = _bodyController.text;
    final title = _titleController.text.trim();
    final body = _bodyController.text.trim();

    if (title.isEmpty || body.isEmpty) {
      setState(() {
        _errorMessage = _text('กรอกชื่อและเนื้อหาเทมเพลตก่อนบันทึก',
            'Enter a template name and text before saving.');
      });
      return false;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final creator = widget.createTemplate ?? _apiClient.createTemplate;
      final template = await creator(title: title, body: body);

      if (!_canUseScreen) {
        return false;
      }

      setState(() {
        _templates.insert(0, template);
        _hasLoaded = true;
        if (_titleController.text == originalTitle &&
            _bodyController.text == originalBody) {
          _titleController.clear();
          _bodyController.clear();
        }
      });
      return true;
    } on ApiException catch (error) {
      if (!_canUseScreen) {
        return false;
      }

      setState(() {
        _errorMessage = apiErrorMessage(error,
            languageCode: _languageCode,
            fallbackMessage: _text(
                'บันทึกเทมเพลตไม่สำเร็จ กรุณาลองใหม่',
                'Could not save the template. Please try again.'));
      });
    } catch (error) {
      if (!_canUseScreen) {
        return false;
      }

      setState(() {
        _errorMessage = apiErrorMessage(error,
            languageCode: _languageCode,
            fallbackMessage: _text(
                'บันทึกเทมเพลตไม่สำเร็จ กรุณาลองใหม่',
                'Could not save the template. Please try again.'));
      });
    } finally {
      if (_canUseScreen) {
        setState(() {
          _isSaving = false;
        });
      }
    }
    return false;
  }

  Future<void> _confirmAndDeleteTemplate(TextTemplateResult template) async {
    if (!_canUseScreen) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: PostDeeBalancedWrap(child: Text(_text('ลบเทมเพลตนี้?', 'Delete this template?'))),
        content: PostDeeBalancedWrap(child: Text(template.title)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: PostDeeBalancedWrap(child: Text(_text('ยกเลิก', 'Cancel'))),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            child: PostDeeBalancedWrap(child: Text(_text('ลบ', 'Delete'))),
          ),
        ],
      ),
    );

    if (confirmed != true || !_canUseScreen) return;

    try {
      final deleter = widget.deleteTemplate ?? _apiClient.deleteTemplate;
      await deleter(template.id);
      if (!_canUseScreen) return;
      setState(() {
        _templates.removeWhere((saved) => saved.id == template.id);
        _errorMessage = null;
      });
    } catch (error) {
      if (!_canUseScreen) return;
      setState(() {
        _errorMessage = apiErrorMessage(error,
            languageCode: _languageCode,
            fallbackMessage: _text('ลบเทมเพลตไม่สำเร็จ กรุณาลองใหม่',
                'Could not delete the template. Please try again.'));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _allowPop ||
          !_screenSession.isCurrent ||
          (!_hasUnsavedChanges && !_isSaving),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) unawaited(_confirmExit());
      },
      child: _buildTemplates(),
    );
  }

  Widget _buildTemplates() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        PostDeeBalancedWrap(child: Text(
          _text('เทมเพลต', 'Templates'),
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: AppTheme.textPrimary,
                fontWeight: FontWeight.w700,
              ),
        )),
        const SizedBox(height: 14),
        PostDeeCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: AppTheme.mint,
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                    ),
                    child: Icon(
                      Icons.text_snippet_outlined,
                      size: 19,
                      color: AppTheme.accentCyanInk,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: PostDeeBalancedWrap(child: Text(
                      _text('สร้างเทมเพลตใหม่', 'New template'),
                      style: TextStyle(
                        fontSize: AppTheme.fontBody,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    )),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _titleController,
                enabled: _canUseScreen,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: _text('ชื่อเทมเพลต', 'Template name'),
                  hintText:
                      _text('เช่น โปรโมชันส่งฟรี', 'e.g. Free shipping promo'),
                ),
              ),
              const SizedBox(height: AppTheme.spaceMd),
              TextField(
                controller: _bodyController,
                enabled: _canUseScreen,
                onChanged: (_) => setState(() {}),
                minLines: 3,
                maxLines: 5,
                decoration: InputDecoration(
                  labelText: _text('เนื้อหาเทมเพลต', 'Template text'),
                  hintText: _text('ข้อความที่อยากใช้ซ้ำในแคปชั่น',
                      'Text you reuse in captions'),
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: AppTheme.spaceMd),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: PostDeePressFeedback(child: FilledButton.icon(
                        onPressed: !_canUseScreen || _isSaving || _isLoading
                            ? null
                            : _saveTemplate,
                        icon: const Icon(Icons.save_outlined, size: 19),
                        label: PostDeeBalancedWrap(child: Text(_isSaving
                            ? _text('กำลังบันทึก...', 'Saving...')
                            : _text('บันทึกเทมเพลต', 'Save template'))),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.actionBackground,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor:
                              AppTheme.accent.withValues(alpha: 0.55),
                          disabledForegroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppTheme.radiusMd),
                          ),
                          textStyle: AppTheme.uiFont(
                            fontSize: AppTheme.fontLabel,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )),
                    ),
                  ),
                  const SizedBox(width: AppTheme.spaceMd),
                  Expanded(
                    child: PostDeePressFeedback(child: OutlinedButton.icon(
                      onPressed: !_canUseScreen || _isLoading || _isSaving
                          ? null
                          : _loadTemplates,
                      icon: const Icon(Icons.sync, size: 18),
                      label: PostDeeBalancedWrap(child: Text(_isLoading
                          ? _text('กำลังโหลดเทมเพลต...', 'Loading templates...')
                          : _text('รีเฟรชเทมเพลต', 'Refresh'))),
                    )),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppTheme.spaceLg),
        if (_errorMessage != null) ...[
          PostDeeNotice(
            message: ensureNoticeLanguage(
                localizeApiErrorMessage(_errorMessage!, _languageCode),
                _languageCode,
                'ทำรายการไม่สำเร็จ กรุณาลองใหม่',
                'Something went wrong. Please try again.'),
            color: Theme.of(context).colorScheme.error,
            icon: Icons.error_outline,
          ),
          const SizedBox(height: AppTheme.spaceMd),
        ],
        PostDeeBalancedWrap(child: Text(
          _text('เทมเพลตที่บันทึกไว้', 'Saved templates'),
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppTheme.textPrimary,
                fontWeight: FontWeight.w700,
              ),
        )),
        const SizedBox(height: AppTheme.spaceMd),
        if (_templates.isEmpty && _hasLoaded && !_isLoading)
          const _EmptyTemplateCard()
        else
          // One grouped card with dividers instead of a card per template.
          DecoratedBox(
            decoration: BoxDecoration(
              color: AppTheme.glass,
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              border: Border.all(color: AppTheme.border),
            ),
            child: Column(
              children: [
                for (var i = 0; i < _templates.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: AppTheme.borderSoft),
                  _SavedTemplateRow(
                    template: _templates[i],
                    onDelete: () => _confirmAndDeleteTemplate(_templates[i]),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _EmptyTemplateCard extends StatelessWidget {
  const _EmptyTemplateCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 26),
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppTheme.glassDeep,
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            ),
            child: Icon(
              Icons.text_snippet_outlined,
              size: 27,
              color: AppTheme.textMuted,
            ),
          ),
          const SizedBox(height: 12),
          PostDeeBalancedWrap(child: Text(
            _templateText(context, 'ยังไม่มีเทมเพลตที่บันทึกไว้',
                'No saved templates yet'),
            style: TextStyle(
              fontSize: AppTheme.fontBody,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          )),
          const SizedBox(height: 5),
          PostDeeBalancedWrap(child: Text(
            _templateText(
                context,
                'บันทึกข้อความที่ใช้บ่อยไว้ด้านบน\nแล้วหยิบมาใส่แคปชั่นตอนสร้างโพสต์',
                'Save text you use often above,\nthen add it when you create a post.'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppTheme.fontCaption,
              height: 1.5,
              color: AppTheme.textMuted,
            ),
          )),
        ],
      ),
    );
  }
}

class _SavedTemplateRow extends StatelessWidget {
  const _SavedTemplateRow({required this.template, required this.onDelete});

  final TextTemplateResult template;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.notes,
                size: 18,
                color: AppTheme.accentCyanInk,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: PostDeeBalancedWrap(child: Text(
                  template.title,
                  style: TextStyle(
                    fontSize: AppTheme.fontLabel,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                )),
              ),
              IconButton(
                key: ValueKey('template-delete-${template.id}'),
                onPressed: onDelete,
                tooltip: _templateText(context, 'ลบเทมเพลต', 'Delete template'),
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.delete_outline,
                  size: 20,
                  color: AppTheme.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          PostDeeBalancedWrap(child: Text(
            template.body,
            style: TextStyle(
              fontSize: AppTheme.fontCaption,
              height: 1.5,
              color: AppTheme.textSecondary,
            ),
          )),
        ],
      ),
    );
  }
}
