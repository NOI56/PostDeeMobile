import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth/auth_session.dart';
import '../../core/layout/postdee_layout.dart';
import '../../core/models/link_in_bio_appearance.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../billing/paywall_screen.dart';
import '../shared/postdee_copy_feedback.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_screen_header.dart';
import '../shared/postdee_sheet.dart';
import '../shared/postdee_success_mark.dart';
import '../shared/postdee_toast.dart';
import '../web/web_page_header.dart';
import 'link_in_bio_appearance_editor.dart';
import 'link_in_bio_color_picker.dart' show BioOwnedModalScope;
import 'link_in_bio_draft_store.dart';
import 'link_in_bio_image_picker.dart';
import 'link_in_bio_link_defaults.dart';
import 'link_in_bio_logo_crop.dart';
import 'link_in_bio_localizations.dart';
import 'link_in_bio_platform_logo.dart';
import 'link_in_bio_platform_picker.dart';
import 'link_in_bio_preview.dart';
import 'link_in_bio_publication_status.dart';
import 'link_in_bio_ui_motion.dart';
import 'link_in_bio_validation.dart';
import 'link_in_bio_theme_access.dart';

part 'link_in_bio_page_versions.dart';
part 'link_in_bio_web_layout.dart';

typedef LinkInBioProfileLoader = Future<LinkInBioProfileResult?> Function();
typedef LinkInBioProfilePublisher = Future<LinkInBioProfileResult> Function({
  required String storeName,
  required String slug,
  required List<LinkInBioLinkResult> links,
  LinkInBioAppearance? appearance,
});
typedef LinkInBioProfileUnpublisher = Future<LinkInBioProfileResult> Function();
typedef LinkInBioLinkOpener = Future<bool> Function(Uri url);
typedef LinkInBioLinkCopier = Future<void> Function(String url);
typedef LinkInBioImagePicker = Future<Uint8List?> Function();
typedef LinkInBioImageUploader = Future<String> Function({
  required String slot,
  required Uint8List bytes,
});
typedef LinkInBioImageLoader = Future<Uint8List> Function(String key);
typedef LinkInBioDraftImageProtector = Future<void> Function({
  required String draftId,
  required Set<String> keys,
  required String mode,
});

class LinkInBioScreen extends StatefulWidget {
  const LinkInBioScreen({
    super.key,
    this.draftStore,
    this.onBack,
    this.embeddedInTab = false,
    this.isActive = true,
    this.loadProfile,
    this.loadSubscription,
    this.openMembershipPlans,
    this.publishProfile,
    this.unpublishProfile,
    this.openLink,
    this.copyLink,
    this.pickImage,
    this.uploadImage,
    this.loadImage,
    this.protectDraftImages,
    this.sessionStore,
    this.apiClient,
    this.webLayout = false,
  });

  final LinkInBioDraftStore? draftStore;
  final VoidCallback? onBack;
  final bool embeddedInTab;
  final bool isActive;
  final LinkInBioProfileLoader? loadProfile;
  final Future<SubscriptionStatusResult> Function()? loadSubscription;
  final Future<void> Function()? openMembershipPlans;
  final LinkInBioProfilePublisher? publishProfile;
  final LinkInBioProfileUnpublisher? unpublishProfile;
  final LinkInBioLinkOpener? openLink;
  final LinkInBioLinkCopier? copyLink;
  final LinkInBioImagePicker? pickImage;
  final LinkInBioImageUploader? uploadImage;
  final LinkInBioImageLoader? loadImage;
  final LinkInBioDraftImageProtector? protectDraftImages;
  final PostDeeAuthSessionStore? sessionStore;

  /// Replaces the account's own client; the closures above win over it.
  final PostDeeApiClient? apiClient;

  /// The wide website's two-pane page (editor tabs beside a live phone
  /// preview, see `link_in_bio_web_layout.dart`) instead of the phone's
  /// sections. The state, drafts, rules and messages are the same; false,
  /// the default, is the phone screen.
  final bool webLayout;

  @override
  State<LinkInBioScreen> createState() => _LinkInBioScreenState();
}

class _LinkInBioScreenState extends State<LinkInBioScreen>
    with WidgetsBindingObserver {
  late final PostDeeApiClient _apiClient;
  late final PostDeeAuthSessionStore _sessionStore;
  late final AuthSessionBinding _screenSession;
  final _ownedModals = <ModalRoute<dynamic>>{};
  bool _modalOpening = false;
  final _scrollController = ScrollController();
  late final LinkInBioDraftStore _draftStore;
  late final String? _ownerUserId;
  late final TextEditingController _storeNameController;
  late final TextEditingController _slugController;
  late final TextEditingController _descriptionController;
  final _urlSettings = ExpansibleController();
  final _infoForm = GlobalKey<FormState>();
  // Links are the entry view. Store details, theme and review are independent
  // sections so returning users can manage a link without walking a wizard.
  int _step = 1;
  bool _urlExpanded = true;
  Set<String> _enabledLinkIds = {};
  List<LinkInBioCustomLink> _customLinks = [];
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _deleteUndoToast;
  int _deleteUndoGeneration = 0;
  LinkInBioAppearance _appearance = const LinkInBioAppearance();
  final Map<String, Uint8List> _images = {};
  final _imageRevision = ValueNotifier<int>(0);
  final Set<String> _loadingImages = {};
  LinkInBioProfileResult? _profile;
  // The account's page the copy in the editor was made from, and whether the
  // seller still has to choose between the two (link_in_bio_page_versions).
  LinkInBioDraftBase? _draftBase;
  bool _copyChoiceNeeded = false;
  bool _hasLoadedDraft = false;
  bool _hasLocalDraft = false;
  bool _hasLoadedStoreContent = false;
  bool _hasConfirmedProfile = false;
  bool _profileLoadFailed = false;
  bool _isLoading = false;
  bool _isBusy = false;
  // A background re-check on a tab revisit, which never holds the editor.
  bool _quietRefreshing = false;
  // Bumped by every profile load, publish and unpublish, so a profile answer
  // that a newer request already replaced cannot be applied late.
  int _profileReadGeneration = 0;
  SubscriptionStatusResult? _subscription;
  Future<SubscriptionStatusResult?>? _subscriptionRequest;
  bool _subscriptionLoading = false;
  bool _subscriptionFailed = false;
  int _subscriptionReadGeneration = 0;
  final _themeMembership = ValueNotifier<bool>(false);
  bool _addingLink = false;
  bool _publicationUncertain = false;
  int _editVersion = 0;
  Future<void> _draftSaveQueue = Future.value();
  Future<String>? _draftReferenceId;
  final Set<String> _protectedImageKeys = {};
  bool _draftPinsNeedCleanup = false;
  String? _savedDraftSignature;
  int _pendingDraftSaves = 0;
  bool _draftSaveFailed = false;
  String? _errorMessage;
  String? _noticeMessage;

  /// Whether [_noticeMessage] reports a confirmed publish, which leads the
  /// line with the success mark. Every other notice stays plain text.
  bool _noticeSuccess = false;
  Timer? _noticeTimer;
  bool _linkCopied = false;
  Timer? _linkCopiedTimer;

  bool get _ownerMatchesSession =>
      _screenSession.isCurrent && _sessionStore.session.isSignedIn &&
      _ownerUserId != null && _sessionStore.session.stableUserId == _ownerUserId;
  bool get _ownerStillCurrent => mounted && _ownerMatchesSession;
  bool get _canEdit => _ownerStillCurrent && !_isBusy;
  LinkInBioAppearance get _effectiveAppearance => bioEffectiveThemeAppearance(
      _appearance, hasMembership: _themeMembership.value);
  List<LinkInBioCustomLink> get _activeLinks =>
      _customLinks.where((link) => _enabledLinkIds.contains(link.id)).toList();
  LinkInBioDraft get _draft => LinkInBioDraft(
        storeName: _storeNameController.text.trim(),
        slug: _slugController.text.trim(),
        autoUpdateFromScheduledPosts: false,
        enabledLinkIds: {..._enabledLinkIds},
        customLinks: List.of(_customLinks),
        appearance: _appearance,
        basedOn: _draftBase,
      );
  String get _draftStatusText => _pendingDraftSaves > 0
      ? 'กำลังบันทึกร่างในเครื่อง...'
      : _draftSaveFailed
          ? 'บันทึกร่างไม่สำเร็จ'
          : _savedDraftSignature == _draftSignature(_draft)
              ? 'บันทึกร่างในเครื่องแล้ว'
              : 'ฉบับร่างยังไม่ได้บันทึก';
  String _draftSignature(LinkInBioDraft draft) => jsonEncode({
        'storeName': draft.storeName,
        'slug': draft.slug,
        'enabledLinkIds': draft.enabledLinkIds.toList()..sort(),
        'links': draft.customLinks.map((link) => link.toJson()).toList(),
        'appearance': draft.appearance.toJson(),
      });
  Set<String> _imageKeys(LinkInBioDraft draft) => {
        draft.appearance.logoKey,
        draft.appearance.coverKey,
        draft.appearance.background.imageKey,
      }.whereType<String>().toSet();

  String _draftErrorMessage(Object error, {required String fallbackMessage}) {
    if (error is ApiException &&
        error.code != 'LINK_IN_BIO_IMAGE_NOT_FOUND' &&
        (error.statusCode == 404 || error.statusCode == 405)) {
      return 'ยังบันทึกรูปของฉบับร่างไม่ได้ กรุณาลองใหม่ภายหลัง';
    }
    return linkInBioErrorMessage(error, fallbackMessage: fallbackMessage,
        maxProfileLinks: _subscription?.maxProfileLinks);
  }

  Future<String> _referenceId() async {
    final pending =
        _draftReferenceId ??= linkInBioDraftReferenceIdForUser(_ownerUserId!);
    try {
      return await pending;
    } catch (_) {
      if (identical(_draftReferenceId, pending)) _draftReferenceId = null;
      rethrow;
    }
  }

  Future<String> _nextReferenceToken() async =>
      '${await _referenceId()}_${await nextLinkInBioDraftRevisionForUser(_ownerUserId!)}';

  Future<void> _protectImages(Set<String> keys,
      {String? referenceToken}) async {
    if (!_ownerMatchesSession) throw StateError('Draft owner changed');
    _protectedImageKeys
      ..clear()
      ..addAll(await loadLinkInBioProtectedImageKeysForUser(_ownerUserId!));
    if (_protectedImageKeys.any((key) => !keys.contains(key))) {
      _draftPinsNeedCleanup = true;
    }
    if (keys.every(_protectedImageKeys.contains)) return;
    final draftId = referenceToken ?? await _nextReferenceToken();
    if (!_ownerMatchesSession) throw StateError('Draft owner changed');
    await (widget.protectDraftImages ?? _apiClient.protectLinkInBioDraftImages)(
        draftId: draftId, keys: keys, mode: 'add');
    if (!_ownerMatchesSession) throw StateError('Draft owner changed');
    _protectedImageKeys.addAll(keys);
    _draftPinsNeedCleanup = true;
    try {
      await saveLinkInBioProtectedImageKeysForUser(
          _ownerUserId, _protectedImageKeys);
    } catch (_) {/* Server protection is already confirmed. */}
  }

  /// A [quiet] save is the screen's own, so its failure says nothing: the
  /// next edit saves again.
  Future<bool> _persistDraft(LinkInBioDraft draft, int version,
      {bool quiet = false}) {
    final result = Completer<bool>();
    _pendingDraftSaves++;
    _draftSaveQueue = _draftSaveQueue.then(
        (_) => withLinkInBioDraftMutationForUser(_ownerUserId ?? '', () async {
              var saved = false;
              try {
                if (!_ownerMatchesSession) return;
                final keys = _imageKeys(draft);
                final referenceToken = await _nextReferenceToken();
                // Protection precedes disk persistence. Keep old pins if either step
                // fails, so the last saved local draft always remains recoverable.
                await _protectImages(keys, referenceToken: referenceToken);
                if (!_ownerMatchesSession) return;
                await _draftStore.saveDraft(draft);
                if (!_ownerMatchesSession) return;
                saved = true;
                _hasLocalDraft = true;
                _savedDraftSignature = _draftSignature(draft);
                if (version == _editVersion) _draftSaveFailed = false;
                if (_draftPinsNeedCleanup) {
                  try {
                    // Remove obsolete local confirmations before releasing server pins.
                    // Other managers on this device must read the current confirmation.
                    await saveLinkInBioProtectedImageKeysForUser(
                        _ownerUserId!, keys);
                    if (!_ownerMatchesSession) return;
                    await (widget.protectDraftImages ??
                            _apiClient.protectLinkInBioDraftImages)(
                        draftId: referenceToken, keys: keys, mode: 'replace');
                    if (_ownerMatchesSession) {
                      _protectedImageKeys
                        ..clear()
                        ..addAll(keys);
                      _draftPinsNeedCleanup = false;
                      await saveLinkInBioProtectedImageKeysForUser(
                          _ownerUserId, keys);
                    }
                  } catch (_) {
                    /* Extra pins are safe; retry on the next save. */
                  }
                }
              } catch (error) {
                if (!quiet && _ownerStillCurrent && version == _editVersion) {
                  _draftSaveFailed = true;
                  _errorMessage = _draftErrorMessage(error,
                      fallbackMessage: 'บันทึกร่างไม่สำเร็จ กรุณาลองใหม่');
                }
              } finally {
                _pendingDraftSaves--;
                if (_ownerStillCurrent) setState(() {});
                result.complete(saved);
              }
            }));
    return result.future;
  }

  void _markEdited() {
    _editVersion++;
    _errorMessage = null;
    _draftSaveFailed = false;
    unawaited(_persistDraft(_draft, _editVersion));
  }

  bool get _hasUnpublishedChanges {
    final profile = _profile;
    if (profile == null || !profile.isPublished || _copyChoiceNeeded) {
      return false;
    }
    return _storeNameController.text.trim() != profile.storeName ||
        _slugController.text.trim() != profile.slug ||
        jsonEncode(_activeLinks.map((link) => link.toJson()).toList()) !=
            jsonEncode(profile.links.map((link) => link.toJson()).toList()) ||
        jsonEncode(_appearance.toJson()) !=
            jsonEncode(profile.appearance.toJson());
  }

  @override
  void initState() {
    super.initState();
    _sessionStore = widget.sessionStore ?? PostDeeAuthSessionStore.instance;
    _screenSession = _sessionStore.captureSession();
    _ownerUserId = _sessionStore.session.stableUserId;
    _apiClient =
        widget.apiClient ?? PostDeeApiClient(sessionBinding: _screenSession);
    _sessionStore.addListener(_handleSessionChanged);
    WidgetsBinding.instance.addObserver(this);
    _draftStore = widget.draftStore ??
        SharedPreferencesLinkInBioDraftStore(ownerUserId: _ownerUserId, sessionBinding: _screenSession);
    _storeNameController =
        TextEditingController(text: LinkInBioDraft.defaults().storeName);
    _slugController = TextEditingController();
    _descriptionController = TextEditingController();
    if (widget.isActive) _loadProfile();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _synchronizeFreshStoreName();
  }

  void _synchronizeFreshStoreName() {
    if (!_ownerMatchesSession || !_hasLoadedDraft || !_hasConfirmedProfile ||
        _hasLoadedStoreContent || _hasLocalDraft || _profile != null ||
        _editVersion != 0 || _savedDraftSignature != null ||
        _pendingDraftSaves > 0 || _draftSaveFailed) {
      return;
    }
    final name = linkInBioText(
        context, LinkInBioDraft.defaults().storeName, 'Your store');
    if (_storeNameController.text != name) {
      _storeNameController.text = name;
    }
  }

  @override
  void didUpdateWidget(covariant LinkInBioScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive) _loadProfile(quiet: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.isActive && _ownerStillCurrent) {
      unawaited(_refreshSubscription(force: true));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _themeMembership.dispose();
    _sessionStore.removeListener(_handleSessionChanged);
    _closeOwnedModals();
    _closeDeleteUndo();
    _storeNameController.dispose();
    _slugController.dispose();
    _descriptionController.dispose();
    _urlSettings.dispose();
    _scrollController.dispose();
    _images.clear();
    _imageRevision.dispose();
    _loadingImages.clear();
    _noticeTimer?.cancel();
    _linkCopiedTimer?.cancel();
    super.dispose();
  }

  Widget _ownedModal(BuildContext context, Widget child) {
    final route = ModalRoute.of(context);
    if (route != null) _recordModal(route);
    return BioOwnedModalScope(onOpened: _recordModal, child: child);
  }

  void _recordModal(ModalRoute<dynamic> route) {
    _ownedModals.add(route);
    if (!mounted || !_screenSession.isCurrent) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route.isActive) route.navigator?.removeRoute(route);
        _ownedModals.remove(route);
      });
    }
  }

  Future<T?> _showOwnedModal<T>(Future<T?> Function() open) async {
    if (!_canEdit || _modalOpening || _ownedModals.any((route) => route.isActive)) return null;
    _modalOpening = true;
    try {
      return await open();
    } finally {
      _modalOpening = false;
      _ownedModals.removeWhere((route) => !route.isActive);
    }
  }

  void _closeOwnedModals() {
    final routes = _ownedModals.toList().reversed.toList();
    _ownedModals.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final route in routes) {
        if (route.isActive) route.navigator?.removeRoute(route);
      }
    });
  }

  void _handleSessionChanged() {
    if (_screenSession.isCurrent || !mounted) return;
    _subscriptionReadGeneration++;
    _themeMembership.value = false;
    _closeOwnedModals();
    _closeDeleteUndo();
    _noticeTimer?.cancel();
    setState(() {
      _storeNameController.text = LinkInBioDraft.defaults().storeName;
      _slugController.clear();
      _urlExpanded = true;
      _descriptionController.clear();
      _customLinks = [];
      _enabledLinkIds = {};
      _appearance = const LinkInBioAppearance();
      _images.clear();
      _profile = null;
      _draftBase = null;
      _copyChoiceNeeded = false;
      _hasLocalDraft = false;
      _isLoading = false;
      _isBusy = false;
      _subscription = null;
      _subscriptionLoading = false;
      _subscriptionFailed = false;
      _addingLink = false;
      _noticeMessage = null;
      _noticeSuccess = false;
      _errorMessage = 'คุณสลับบัญชี PostDee แล้ว กรุณาเปิดลิงก์ร้านอีกครั้ง';
    });
  }

  void _applyDraft(LinkInBioDraft draft) {
    _hasLoadedStoreContent = true;
    _storeNameController.text = draft.storeName;
    _slugController.text = draft.slug;
    _urlExpanded = !isValidLinkInBioSlug(draft.slug);
    _customLinks = List.of(draft.customLinks);
    _enabledLinkIds = {...draft.enabledLinkIds};
    _appearance = draft.appearance;
    _descriptionController.text = _appearance.description;
    if (_editVersion == 0 && isValidLinkInBioSlug(draft.slug)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_ownerStillCurrent &&
            _step == 0 &&
            isValidLinkInBioSlug(_slugController.text.trim())) {
          _urlSettings.collapse();
        }
      });
    }
    unawaited(_loadDraftImages());
  }

  Future<void> _loadDraftImages() async {
    final keys = {
      _appearance.logoKey,
      _appearance.coverKey,
      _appearance.background.imageKey,
      _profile?.appearance.logoKey,
      _profile?.appearance.coverKey,
      _profile?.appearance.background.imageKey,
    }.whereType<String>().toSet();
    for (final key in keys) {
      if (_images.containsKey(key) || !_loadingImages.add(key)) continue;
      try {
        final bytes =
            await (widget.loadImage ?? _apiClient.loadLinkInBioImage)(key);
        if (!_ownerStillCurrent) return;
        setState(() {
          _images[key] = bytes;
          _imageRevision.value++;
        });
      } catch (_) {
        if (_ownerStillCurrent) {
          setState(() => _errorMessage =
              'โหลดรูปตัวอย่างไม่สำเร็จ เปิดเมนูแล้วกด “ตรวจสถานะหน้าเว็บ” เพื่อลองใหม่');
        }
      } finally {
        _loadingImages.remove(key);
      }
    }
  }

  Future<String?> _uploadDraftImage(String slot) async {
    if (!_ownerStillCurrent || !_canEdit) return null;
    setState(() => _isBusy = true);
    try {
      var bytes = await (widget.pickImage ?? pickLinkInBioImage)();
      if (!mounted || !_ownerStillCurrent || bytes == null) return null;
      if (slot == 'logo') {
        final pickedBytes = bytes;
        bytes = await showDialog<Uint8List>(
            context: context,
            builder: (context) => _ownedModal(
                context, LinkInBioLogoCropDialog(bytes: pickedBytes)));
        if (!_ownerStillCurrent || bytes == null) return null;
      }
      await _draftSaveQueue;
      await withLinkInBioDraftMutationForUser(
          _ownerUserId!, () => _protectImages(_imageKeys(_draft)));
      if (!_ownerStillCurrent) return null;
      final key = widget.uploadImage != null
          ? await widget.uploadImage!(slot: slot, bytes: bytes)
          : await _apiClient.uploadLinkInBioImage(
              slot: slot, bytes: bytes, draftId: await _referenceId());
      if (!_ownerStillCurrent) return null;
      _images[key] = bytes;
      _imageRevision.value++;
      return key;
    } finally {
      if (_ownerStillCurrent) setState(() => _isBusy = false);
    }
  }

  Future<void> _decorate() async {
    if (!_canEdit || _isLoading) return;
    final value = await _showOwnedModal(() => showPostDeeSheet<LinkInBioAppearance>(
        context: context,
        builder: (context) => _ownedModal(context, LinkInBioAppearanceEditor(
            showThemePicker: false,
            hasPremiumThemeAccess: _themeMembership.value,
            premiumThemeAccess: _themeMembership,
            beforeApply: (value) => _checkThemeApplication(value, allowRetainedStyle: true),
            appearance: _appearance,
            storeName: _storeNameController.text,
            slug: _slugController.text,
            links: _activeLinks,
            images: _images,
            imageRevision: _imageRevision,
            uploadImage: _uploadDraftImage))));
    if (!_ownerStillCurrent || value == null) return;
    // The description is edited in store info only, so the field there keeps
    // whatever the seller typed.
    setState(() {
      _appearance = value;
      _markEdited();
    });
  }

  Widget _draftPreview({double cornerRadius = 20}) => LinkInBioPreview(
      storeName: _storeNameController.text,
      slug: _slugController.text,
      links: _activeLinks,
      appearance: _effectiveAppearance,
      images: _images,
      cornerRadius: cornerRadius);

  LinkInBioDraft _profileDraft(LinkInBioProfileResult profile) => LinkInBioDraft(
      storeName: profile.storeName,
      slug: profile.slug,
      autoUpdateFromScheduledPosts: false,
      enabledLinkIds: profile.links.map((link) => link.id).toSet(),
      customLinks: profile.links
          .map((link) => LinkInBioCustomLink(
              id: link.id,
              title: link.title,
              url: link.url,
              category: link.category,
              icon: link.icon,
              font: link.font,
              textColor: link.textColor,
              buttonColor: link.buttonColor))
          .toList(),
      appearance: profile.appearance);

  /// Everything a profile answer could write into the editor, including a
  /// description longer than the limit, which does not count as an edit.
  String get _editorSnapshot =>
      '${_draftSignature(_draft)}\n${_descriptionController.text}';

  Future<void> _loadProfile({bool quiet = false}) async {
    if (_isLoading || _isBusy) return;
    // Once this screen has a confirmed answer, a tab revisit re-checks in the
    // background: the editor stays usable and the last answer stays on
    // screen. The first load, a load after a failure or an account change,
    // and an uncertain publication still hold the editor until they answer.
    if (quiet &&
        _ownerStillCurrent &&
        _hasLoadedDraft &&
        _hasConfirmedProfile &&
        !_profileLoadFailed &&
        !_publicationUncertain) {
      await _refreshProfileQuietly();
      return;
    }
    _profileReadGeneration++;
    unawaited(_refreshSubscription(force: true));
    setState(() {
      _isLoading = true;
      _profileLoadFailed = false;
      _errorMessage = null;
    });
    final editVersion = _editVersion;
    final publicationWasUncertain = _publicationUncertain;
    try {
      if (!_hasLoadedDraft) {
        final draft = await _draftStore.loadDraft();
        if (!_ownerStillCurrent) return;
        _hasLoadedDraft = true;
        if (draft != null) {
          final referenceId =
              await existingLinkInBioDraftReferenceIdForUser(_ownerUserId!);
          if (!_ownerStillCurrent) return;
          if (referenceId != null) {
            _draftReferenceId = Future.value(referenceId);
            _draftPinsNeedCleanup = true;
            _protectedImageKeys.addAll(
                await loadLinkInBioProtectedImageKeysForUser(_ownerUserId));
            if (!_ownerStillCurrent) return;
          }
          _hasLocalDraft = true;
          if (_editVersion == editVersion) {
            setState(() {
              _applyDraft(draft);
              _draftBase = draft.basedOn;
              _savedDraftSignature = _draftSignature(draft);
            });
          }
          try {
            await withLinkInBioDraftMutationForUser(
                _ownerUserId, () => _protectImages(_imageKeys(draft)));
          } catch (error) {
            if (_ownerStillCurrent) {
              setState(() => _errorMessage = _draftErrorMessage(error,
                  fallbackMessage:
                      'ยังบันทึกรูปของฉบับร่างไม่ได้ กรุณาลองใหม่ก่อนเปลี่ยนรูป'));
            }
          }
        }
      }
      final profile =
          await (widget.loadProfile ?? _apiClient.loadLinkInBioProfile)();
      if (!_ownerStillCurrent) return;
      _takePage(profile, editorFree: _editVersion == editVersion);
      setState(() {
        _publicationUncertain = false;
        if (publicationWasUncertain && profile?.isPublished == true) {
          _step = 1;
        }
        _synchronizeFreshStoreName();
      });
      unawaited(_loadDraftImages());
    } catch (error) {
      if (_ownerStillCurrent) {
        setState(() {
          _profileLoadFailed = true;
          _errorMessage = linkInBioErrorMessage(error,
              fallbackMessage: _profileLoadFailure);
        });
      }
    } finally {
      if (_ownerStillCurrent) setState(() => _isLoading = false);
    }
  }

  Future<void> _refreshProfileQuietly() async {
    if (_quietRefreshing) return;
    _quietRefreshing = true;
    final generation = ++_profileReadGeneration;
    unawaited(_refreshSubscription(force: true, quiet: true));
    setState(() => _errorMessage = null);
    final editVersion = _editVersion;
    final snapshot = _editorSnapshot;
    try {
      final profile =
          await (widget.loadProfile ?? _apiClient.loadLinkInBioProfile)();
      // A publish, unpublish or full load that started meanwhile owns the
      // newer answer, so this one is dropped.
      if (!_ownerStillCurrent || generation != _profileReadGeneration) return;
      _takePage(profile,
          editorFree: _editVersion == editVersion &&
              !_isBusy &&
              _pendingDraftSaves == 0 &&
              snapshot == _editorSnapshot &&
              !_ownedModals.any((route) => route.isActive));
      setState(_synchronizeFreshStoreName);
      unawaited(_loadDraftImages());
    } catch (_) {
      // A failed background re-check keeps the last confirmed answer and the
      // editor as they are, without an error over working content. The next
      // visit or "check status" tries again.
    } finally {
      _quietRefreshing = false;
    }
  }

  void _edited() => setState(() {
        _markEdited();
      });

  void _message(String text, {bool success = false}) {
    if (!_ownerStillCurrent) return;
    _noticeTimer?.cancel();
    setState(() {
      _noticeMessage = text;
      _noticeSuccess = success;
    });
    _noticeTimer = Timer(const Duration(seconds: 4), () {
      if (_ownerStillCurrent) {
        setState(() {
          _noticeMessage = null;
          _noticeSuccess = false;
        });
      }
    });
  }

  void _showStatus() {
    if (_scrollController.hasClients) {
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (!widget.isActive ||
          !bioUiMotionAllowed(context) ||
          (lifecycle != null && lifecycle != AppLifecycleState.resumed)) {
        _scrollController.jumpTo(0);
      } else {
        _scrollController.animateTo(0,
            duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      }
    }
  }

  Future<bool> _saveDraft() async {
    if (!_canEdit) return false;
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    try {
      final saved = await _persistDraft(_draft, _editVersion);
      if (!_ownerStillCurrent || !saved) return false;
      _message('บันทึกร่างในเครื่องแล้ว ยังไม่ได้อัปเดตหน้าเว็บ');
      return true;
    } catch (_) {
      if (_ownerStillCurrent) {
        setState(() => _errorMessage = 'บันทึกร่างไม่สำเร็จ กรุณาลองใหม่');
      }
      return false;
    } finally {
      if (_ownerStillCurrent) setState(() => _isBusy = false);
    }
  }

  String? _publishValidation() {
    final draft = _draft;
    if (_descriptionController.text.length > 280) {
      return 'ข้อความแนะนำร้านยาวเกิน 280 ตัวอักษร';
    }
    if (draft.storeName.isEmpty || draft.storeName.length > 80) {
      return 'กรอกชื่อร้าน 1–80 ตัวอักษร';
    }
    if (!isValidLinkInBioSlug(draft.slug)) {
      return 'ชื่อ URL ต้องเป็น a-z, 0-9 หรือขีดกลางภายในชื่อ ความยาว 3–40 ตัวอักษร';
    }
    if (_activeLinks.isEmpty) {
      return 'เพิ่มลิงก์และแสดงอย่างน้อย 1 ลิงก์ก่อนเผยแพร่';
    }
    if (_activeLinks.length > 50) return 'แสดงได้สูงสุด 50 ลิงก์';
    if (_appearance.background.mode == 'image' &&
        _appearance.background.imageKey == null) {
      return 'เพิ่มภาพพื้นหลัง หรือเปลี่ยนพื้นหลังเป็นสีเดียวก่อนเผยแพร่';
    }
    final ids = <String>{};
    for (final link in _activeLinks) {
      if (link.id.trim().isEmpty || link.id.length > 80 || !ids.add(link.id)) {
        return 'ข้อมูลลิงก์ไม่ถูกต้อง กรุณาลบแล้วเพิ่มใหม่';
      }
      final error = linkInBioLinkError(link.title, link.url);
      if (error != null) return error;
    }
    return null;
  }

  static const _subscriptionUnavailable =
      'ยังตรวจจำนวนลิงก์ที่เพิ่มได้ไม่สำเร็จ กรุณาลองใหม่ ระหว่างนี้ยังแก้ฉบับร่างได้';

  /// The generic profile-status load failure. The compact status line already
  /// says the status could not be checked, so this sentence is not repeated
  /// in red; a message naming a specific cause still shows.
  static const _profileLoadFailure =
      'โหลดสถานะหน้าเว็บไม่สำเร็จ กรุณาลองใหม่';

  /// Whether the "check status again" retry is on screen. It reloads the
  /// profile and re-runs the link-allowance check, so the links section
  /// does not offer a second retry while it shows.
  bool get _showsStatusRetry =>
      _publicationUncertain || (!_hasConfirmedProfile && !_isLoading);

  /// A [quiet] read is a background re-check on a tab revisit: it joins a
  /// read already in flight, so it never cancels an answer a publish or a
  /// theme apply is waiting for, and it keeps the last known plan and theme
  /// membership on screen until its own answer arrives.
  Future<SubscriptionStatusResult?> _refreshSubscription(
      {bool force = false, bool quiet = false}) {
    if (!_ownerStillCurrent) return Future.value(null);
    final pending = _subscriptionRequest;
    if ((!force || quiet) && pending != null) return pending;
    final generation = ++_subscriptionReadGeneration;
    if (!quiet) {
      setState(() => _subscriptionLoading = true);
      _themeMembership.value = false;
    }
    final request = _readSubscription(generation, quiet: quiet);
    _subscriptionRequest = request;
    return request;
  }

  Future<SubscriptionStatusResult?> _readSubscription(int generation,
      {bool quiet = false}) async {
    var ownerChanged = false;
    try {
      final value = await Future<SubscriptionStatusResult>.sync(
          widget.loadSubscription ?? _apiClient.loadCurrentSubscription);
      if (!_ownerStillCurrent || generation != _subscriptionReadGeneration) return null;
      if (value.userId != _ownerUserId) {
        ownerChanged = true;
        throw StateError('Subscription owner changed');
      }
      setState(() {
        _subscription = value;
        _subscriptionFailed = false;
      });
      return value;
    } catch (_) {
      // A failed background re-check keeps the last confirmed plan; publish
      // and theme apply still make their own authoritative read.
      final keepLastAnswer = quiet && !ownerChanged && _subscription != null;
      if (_ownerStillCurrent &&
          generation == _subscriptionReadGeneration &&
          !keepLastAnswer) {
        setState(() {
          _subscription = null;
          _subscriptionFailed = true;
        });
      }
      return null;
    } finally {
      if (generation == _subscriptionReadGeneration) {
        _subscriptionRequest = null;
        if (_ownerStillCurrent) {
          setState(() => _subscriptionLoading = false);
          _themeMembership.value = !_subscriptionFailed && bioHasThemeMembership(_subscription);
        }
      }
    }
  }

  static const _themeMembershipRequired =
      'สมัคร Starter, Pro หรือ Business เพื่อใช้ธีมนี้';

  Future<bool> _checkThemeApplication(LinkInBioAppearance value,
      {bool allowRetainedStyle = false}) async {
    final subscription = await _refreshSubscription(force: true);
    if (!_ownerStillCurrent || !_canEdit) return false;
    if (!bioRequiresThemeMembership(value) || bioHasThemeMembership(subscription)) return true;
    if (allowRetainedStyle && bioSameThemeStyle(_appearance, value)) return true;
    _message(subscription == null ? _subscriptionUnavailable : _themeMembershipRequired);
    return false;
  }

  Future<void> _openMembershipPlans() async {
    if (!_ownerStillCurrent) return;
    if (widget.openMembershipPlans != null) {
      await widget.openMembershipPlans!();
    } else {
      await Navigator.of(context).push<void>(MaterialPageRoute(
          builder: (_) => PaywallScreen(sessionStore: _sessionStore)));
    }
    if (_ownerStillCurrent) await _refreshSubscription(force: true);
  }

  String _additionLimitMessage(int limit) =>
      'แพ็กเกจนี้เพิ่มได้สูงสุด $limit ลิงก์ รวมลิงก์ที่ซ่อนไว้ หากต้องการเพิ่ม ให้ลบลิงก์เดิมหรืออัปเกรดแพ็กเกจ';

  Future<String?> _checkAdditionAllowed() async {
    final subscription = await _refreshSubscription();
    if (!_ownerStillCurrent || !_canEdit) return _subscriptionUnavailable;
    if (subscription == null) return _subscriptionUnavailable;
    return _customLinks.length >= subscription.maxProfileLinks
        ? _additionLimitMessage(subscription.maxProfileLinks)
        : null;
  }

  Future<void> _publish() async {
    if (!_canEdit || _isLoading || _publicationUncertain) return;
    if (_draftBase == null) {
      // The copy was not compared with the account's page yet: the first
      // read failed, or an earlier app version saved the copy.
      await _loadProfile();
      if (!_canEdit || _isLoading) return;
      if (_draftBase == null && !_copyChoiceNeeded) {
        _showStatus();
        return;
      }
    }
    if (_copyChoiceNeeded) {
      setState(() => _errorMessage = _chooseCopyFirst);
      _showStatus();
      return;
    }
    final validation = _publishValidation();
    if (validation != null) {
      setState(() => _errorMessage = validation);
      _showStatus();
      return;
    }
    final draft = _draft;
    final links = _activeLinks
        .map((link) => LinkInBioLinkResult(
            id: link.id,
            title: link.title,
            url: link.url,
            category: link.category,
            icon: link.icon,
            font: link.font,
            textColor: link.textColor,
            buttonColor: link.buttonColor))
        .toList();
    // A background profile answer read before this publish must not land
    // after it and bring the older published state back.
    _profileReadGeneration++;
    setState(() {
      _isBusy = true;
      _errorMessage = null;
      // An earlier success line must not carry its mark into this attempt,
      // which may still fail or stay unknown.
      _noticeSuccess = false;
    });
    var requested = false;
    var changedElsewhere = false;
    try {
      final subscription = await _refreshSubscription(force: true);
      if (!_ownerStillCurrent) return;
      if (subscription == null) {
        throw const ApiException(_subscriptionUnavailable);
      }
      if (bioRequiresThemeMembership(draft.appearance) &&
          !bioHasThemeMembership(subscription) &&
          (_profile == null || !bioSameThemeStyle(_profile!.appearance, draft.appearance))) {
        throw const ApiException(_themeMembershipRequired, statusCode: 403,
            code: 'LINK_IN_BIO_PREMIUM_THEME_REQUIRED');
      }
      if (links.length > subscription.maxProfileLinks) {
        throw ApiException(
            'แพ็กเกจนี้แสดงได้สูงสุด ${subscription.maxProfileLinks} ลิงก์ กรุณาซ่อนลิงก์ที่เกินก่อนเผยแพร่ ลิงก์ทั้งหมดยังอยู่');
      }
      if (!await _persistDraft(draft, _editVersion)) {
        throw const ApiException('บันทึกร่างไม่สำเร็จ กรุณาลองใหม่');
      }
      if (!_ownerStillCurrent) return;
      _hasLocalDraft = true;
      requested = true;
      final publish = widget.publishProfile;
      final profile = publish != null
          ? await publish(
              storeName: draft.storeName,
              slug: draft.slug,
              links: links,
              appearance: draft.appearance)
          : await _apiClient.publishLinkInBioProfile(
              storeName: draft.storeName,
              slug: draft.slug,
              links: links,
              appearance: draft.appearance,
              madeFrom: (updatedAt: draft.basedOn?.updatedAt));
      if (!_ownerStillCurrent) return;
      if (!profile.isPublished || profile.publicUrl == null) {
        throw const ApiException('Publication was not confirmed');
      }
      setState(() {
        _profile = profile;
        _draftBase = _baseOf(profile);
        _hasConfirmedProfile = true;
        _profileLoadFailed = false;
        _publicationUncertain = false;
        _storeNameController.text = profile.storeName;
        _slugController.text = profile.slug;
        _appearance = profile.appearance;
        _descriptionController.text = profile.appearance.description;
        _step = 1;
        final publishedLinks = {
          for (final link in profile.links) link.id: link
        };
        _customLinks = _customLinks.map((link) {
          final published = publishedLinks[link.id];
          return published == null
              ? link
              : LinkInBioCustomLink(
                  id: published.id,
                  title: published.title,
                  url: published.url,
                  category: published.category,
                  icon: published.icon,
                  font: published.font,
                  textColor: published.textColor,
                  buttonColor: published.buttonColor);
        }).toList();
      });
      // Publication is already confirmed. A local disk failure must not turn
      // that server result into an unknown or failed publication.
      try {
        if (!await _persistDraft(_draft, _editVersion)) {
          throw StateError('Draft save failed');
        }
      } catch (_) {
        if (_ownerStillCurrent) {
          setState(() => _errorMessage =
              'เผยแพร่แล้ว แต่บันทึกร่างในเครื่องไม่สำเร็จ กรุณาบันทึกร่างอีกครั้ง');
        }
      }
      _message('เผยแพร่หน้าเว็บแล้ว คัดลอกลิงก์ส่งให้ลูกค้าได้',
          success: true);
    } catch (error) {
      if (!_ownerStillCurrent) return;
      final definitive = error is ApiException &&
          ((error.statusCode != null &&
              error.statusCode! >= 400 &&
              error.statusCode! < 500 &&
              error.statusCode != 408) ||
              (error.statusCode == 503 &&
                  error.code == 'LINK_IN_BIO_ENTITLEMENTS_UNAVAILABLE'));
      changedElsewhere = error is ApiException &&
          error.code == 'LINK_IN_BIO_CHANGED_ELSEWHERE';
      setState(() {
        _publicationUncertain = requested && !definitive;
        _errorMessage =
            error is ApiException && error.code == 'LINK_IN_BIO_PREMIUM_THEME_REQUIRED'
                ? _themeMembershipRequired
                : error is ApiException && error.code == 'LINK_IN_BIO_SLUG_TAKEN'
                ? 'ชื่อ URL นี้มีคนใช้แล้ว กรุณาเลือกชื่อใหม่'
                : _publicationUncertain
                    ? 'ยังไม่ทราบผลการเผยแพร่ กรุณาตรวจสถานะก่อนลองอีกครั้ง'
                    : linkInBioErrorMessage(error,
                        maxProfileLinks: _subscription?.maxProfileLinks,
                        fallbackMessage:
                            'เผยแพร่หน้าเว็บไม่สำเร็จ กรุณาลองใหม่');
      });
      if (error is ApiException &&
          (error.code == 'LINK_IN_BIO_LINK_LIMIT_EXCEEDED' ||
              error.code == 'LINK_IN_BIO_PREMIUM_THEME_REQUIRED')) {
        unawaited(_refreshSubscription());
      }
    } finally {
      if (_ownerStillCurrent) setState(() => _isBusy = false);
      if (_ownerStillCurrent) _showStatus();
    }
    if (!changedElsewhere || !_ownerStillCurrent) return;
    // Another device published or hid the page after this copy was made:
    // read it, and let the seller choose when both changed.
    await _loadProfile();
    if (_ownerStillCurrent && !_copyChoiceNeeded && _errorMessage == null) {
      setState(() => _errorMessage = _pageChangedElsewhere);
    }
  }

  Future<void> _unpublish() async {
    if (!_canEdit || _isLoading || _publicationUncertain) return;
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => _ownedModal(context, AlertDialog(
              title: const LinkInBioText('หยุดเผยแพร่หน้าเว็บ?'),
              content: const LinkInBioText(
                  'ลูกค้าจะเปิดลิงก์หน้านี้ไม่ได้จนกว่าจะเผยแพร่อีกครั้ง ฉบับร่างของคุณยังอยู่'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const LinkInBioText('ยกเลิก')),
                BioUiPress(child: FilledButton(
                    key: const ValueKey('link-in-bio-confirm-unpublish'),
                    onPressed: () => Navigator.pop(context, true),
                    child: const LinkInBioText('หยุดเผยแพร่'))),
              ],
            )));
    if (confirmed != true ||
        !_ownerStillCurrent ||
        !_canEdit ||
        _isLoading ||
        _publicationUncertain) {
      return;
    }
    _profileReadGeneration++;
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    try {
      final profile = await (widget.unpublishProfile ??
          _apiClient.unpublishLinkInBioProfile)();
      if (!_ownerStillCurrent) return;
      if (profile.isPublished) {
        throw const ApiException('Unpublishing was not confirmed');
      }
      _takePage(profile);
      _message('หยุดเผยแพร่แล้ว ฉบับร่างของคุณยังอยู่');
    } catch (error) {
      if (!_ownerStillCurrent) return;
      setState(() {
        _publicationUncertain = true;
        _errorMessage =
            'ยังไม่ทราบผลการหยุดเผยแพร่ กรุณาตรวจสถานะก่อนลองอีกครั้ง';
      });
    } finally {
      if (_ownerStillCurrent) setState(() => _isBusy = false);
      if (_ownerStillCurrent) _showStatus();
    }
  }

  /// The Copy button shows a check and "copied" for a moment, then returns.
  void _showLinkCopied() {
    if (!mounted) return;
    _linkCopiedTimer?.cancel();
    setState(() => _linkCopied = true);
    _linkCopiedTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _linkCopied = false);
    });
  }

  Future<void> _copyPublicUrl() async {
    final url = _publicationUncertain ? null : _profile?.publicUrl;
    if (url == null) return;
    try {
      await (widget.copyLink ??
          (text) =>
              Clipboard.setData(ClipboardData(text: text)))(url.toString());
      _showLinkCopied();
      _message('คัดลอกลิงก์แล้ว วางในแชทหรือโปรไฟล์โซเชียลได้เลย');
    } catch (_) {
      _message('คัดลอกลิงก์ไม่สำเร็จ กรุณาลองใหม่');
    }
  }

  Future<void> _openPublicUrl() async {
    final url = _publicationUncertain ? null : _profile?.publicUrl;
    if (url == null) return;
    try {
      final opened = await (widget.openLink ??
          (uri) => launchUrl(uri, mode: LaunchMode.externalApplication))(url);
      if (!opened) {
        _message('เปิดหน้าเว็บไม่สำเร็จ กรุณาคัดลอกลิงก์แล้วเปิดในเบราว์เซอร์');
      }
    } catch (_) {
      _message('เปิดหน้าเว็บไม่สำเร็จ กรุณาลองใหม่');
    }
  }

  void _preview() {
    unawaited(_showOwnedModal(() => showDialog<void>(
        context: context,
        useSafeArea: false,
        builder: (context) => _ownedModal(
            context,
            ValueListenableBuilder<bool>(valueListenable: _themeMembership,
                builder: (context, value, child) =>
            Dialog.fullscreen(
                key: const ValueKey('link-in-bio-full-preview'),
                backgroundColor: bioColor(_effectiveAppearance.background.color),
                child: Semantics(
                    namesRoute: true,
                    label: localizeLinkInBioMessage(context, 'ตัวอย่างก่อนเผยแพร่'),
                    child: LayoutBuilder(
                        builder: (context, viewport) => Stack(
                                fit: StackFit.expand,
                                children: [
                                  SingleChildScrollView(
                                      key: const ValueKey(
                                          'link-in-bio-full-preview-scroll'),
                                      primary: false,
                                      child: ConstrainedBox(
                                          constraints: BoxConstraints(
                                              minHeight: viewport.maxHeight),
                                          child: _draftPreview(cornerRadius: 0))),
                                  Positioned(
                                      top: 0,
                                      right: 0,
                                      child: SafeArea(
                                          left: false,
                                          bottom: false,
                                          minimum: const EdgeInsets.all(12),
                                          child: BioUiPress(child: IconButton.filled(
                                              key: const ValueKey(
                                                  'link-in-bio-full-preview-close'),
                                              tooltip: localizeLinkInBioMessage(context, 'ปิดตัวอย่าง'),
                                              onPressed: () =>
                                                  Navigator.pop(context),
                                              icon: const Icon(Icons.close))))),
                                ])))))))));
  }

  Future<void> _showAddLinkSheet() async {
    if (!_canEdit || _addingLink) return;
    setState(() => _addingLink = true);
    try {
      final error = await _checkAdditionAllowed();
      if (!_ownerStillCurrent) return;
      if (error != null) {
        _message(error);
        return;
      }
      final link = await _linkSheet(validateAddition: _checkAdditionAllowed);
      if (!_ownerStillCurrent || !_canEdit || link == null) return;
      setState(() {
        _customLinks = [..._customLinks, link];
        _enabledLinkIds.add(link.id);
        _markEdited();
      });
    } finally {
      if (_ownerStillCurrent) setState(() => _addingLink = false);
    }
  }

  Future<LinkInBioCustomLink?> _linkSheet({LinkInBioCustomLink? initialLink,
      Future<String?> Function()? validateAddition}) =>
      _showOwnedModal(() => showPostDeeSheet<LinkInBioCustomLink>(
          context: context,
          builder: (context) => _ownedModal(context, _AddLinkSheet(
              initialLink: initialLink, validateAddition: validateAddition))));

  Future<void> _showEditLinkSheet(LinkInBioCustomLink existingLink) async {
    if (!_canEdit) return;
    final link = await _linkSheet(initialLink: existingLink);
    if (!_ownerStillCurrent || link == null) return;
    setState(() {
      _customLinks = [
        for (final item in _customLinks) item.id == link.id ? link : item
      ];
      _markEdited();
    });
  }

  Future<void> _setLinkEnabled(String id, bool value) async {
    if (!_canEdit) return;
    if (value) {
      final subscription = await _refreshSubscription();
      if (!_ownerStillCurrent || !_canEdit ||
          !_customLinks.any((link) => link.id == id) ||
          _enabledLinkIds.contains(id)) {
        return;
      }
      if (subscription == null) {
        _message(_subscriptionUnavailable);
        return;
      }
      if (_activeLinks.length >= subscription.maxProfileLinks) {
        _message('แพ็กเกจนี้แสดงได้สูงสุด ${subscription.maxProfileLinks} ลิงก์ กรุณาซ่อนลิงก์อื่นก่อน');
        return;
      }
    }
    setState(() {
      value ? _enabledLinkIds.add(id) : _enabledLinkIds.remove(id);
      if (!value && _appearance.featuredLinkId == id) {
        _appearance = _appearance.copyWith(featuredLinkId: null);
      }
      _markEdited();
    });
  }

  void _deleteCustomLink(String id) {
    if (!_canEdit) return;
    final index = _customLinks.indexWhere((link) => link.id == id);
    if (index < 0) return;
    final link = _customLinks[index];
    final wasEnabled = _enabledLinkIds.contains(id);
    final wasFeatured = _appearance.featuredLinkId == id;
    _closeDeleteUndo();
    final generation = _deleteUndoGeneration;
    setState(() {
      _customLinks = _customLinks.where((link) => link.id != id).toList();
      _enabledLinkIds.remove(id);
      if (_appearance.featuredLinkId == id) {
        _appearance = _appearance.copyWith(featuredLinkId: null);
      }
      _markEdited();
    });
    final toast = ScaffoldMessenger.of(context).showSnackBar(postDeeToast(
      Builder(builder: (context) => PostDeeBalancedWrap(child: Text(linkInBioText(context,
          'ลบ “${link.title}” จากฉบับร่างแล้ว',
          'Removed “${link.title}” from the draft.')))),
      icon: Icons.link_rounded,
      tone: PostDeeToastTone.success,
      duration: const Duration(milliseconds: 4500),
      actionLabel: localizeLinkInBioMessage(context, 'เลิกทำ'), onAction: () {
        if (generation != _deleteUndoGeneration) return;
        _deleteUndoToast = null;
        if (!_canEdit || _customLinks.any((current) => current.id == id)) return;
        _deleteUndoGeneration++;
        setState(() {
          _customLinks.insert(index.clamp(0, _customLinks.length), link);
          if (wasEnabled) _enabledLinkIds.add(id);
          if (wasFeatured && _appearance.featuredLinkId == null) {
            _appearance = _appearance.copyWith(featuredLinkId: id);
          }
          _markEdited();
        });
      },
    ));
    _deleteUndoToast = toast;
    unawaited(toast.closed.then((_) {
      if (identical(_deleteUndoToast, toast)) _deleteUndoToast = null;
    }));
  }

  void _closeDeleteUndo() {
    _deleteUndoGeneration++;
    _deleteUndoToast?.close();
    _deleteUndoToast = null;
  }

  void _moveLink(int from, int to) {
    if (!_canEdit || to < 0 || to >= _customLinks.length) return;
    setState(() {
      final items = List<LinkInBioCustomLink>.of(_customLinks);
      items.insert(to, items.removeAt(from));
      _customLinks = items;
      _markEdited();
    });
  }

  void _featureLink(String id) {
    if (!_canEdit || !_enabledLinkIds.contains(id)) return;
    setState(() {
      _appearance = _appearance.copyWith(
          featuredLinkId: _appearance.featuredLinkId == id ? null : id);
      _markEdited();
    });
  }

  void _setStep(int value) {
    if (!_canEdit || (_isLoading && value != 1)) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      if (value == 0 && !isValidLinkInBioSlug(_slugController.text.trim())) {
        _urlExpanded = true;
      }
      _step = value;
    });
    _showStatus();
  }

  Future<void> _leave() async {
    if (!_canEdit) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (_step != 1) {
      _setStep(1);
      return;
    }
    if (_editVersion > 0 && _savedDraftSignature != _draftSignature(_draft)) {
      if (!await _saveDraft() || !_ownerStillCurrent) return;
    }
    if (widget.onBack != null) {
      widget.onBack!();
    } else if (mounted) {
      unawaited(Navigator.of(context).maybePop());
    }
  }

  Future<void> _finishSection() async {
    String? error;
    if (_step == 0) {
      if (!(_infoForm.currentState?.validate() ?? false)) return;
      if (_storeNameController.text.trim().isEmpty ||
          _storeNameController.text.trim().length > 80) {
        error = 'กรอกชื่อร้าน 1–80 ตัวอักษร';
      } else if (!isValidLinkInBioSlug(_slugController.text.trim())) {
        _urlSettings.expand();
        error =
            'ชื่อ URL ต้องเป็น a-z, 0-9 หรือขีดกลางภายในชื่อ ความยาว 3–40 ตัวอักษร';
      }
    } else if (_step == 2 &&
        _appearance.background.mode == 'image' &&
        _appearance.background.imageKey == null) {
      error = 'เพิ่มภาพพื้นหลัง หรือเปลี่ยนพื้นหลังเป็นสีเดียวก่อนเผยแพร่';
    }
    if (error != null) {
      setState(() => _errorMessage = error);
      _showStatus();
      return;
    }
    setState(() => _errorMessage = null);
    if (await _saveDraft() && _ownerStillCurrent) _setStep(1);
  }

  Future<void> _chooseLogo() async {
    try {
      final key = await _uploadDraftImage('logo');
      if (!_ownerStillCurrent || key == null) return;
      setState(() {
        _appearance = _appearance.copyWith(logoKey: key);
        _markEdited();
      });
    } catch (_) {
      if (_ownerStillCurrent) {
        setState(() => _errorMessage =
            'อัปโหลดโลโก้ไม่สำเร็จ กรุณาลองใหม่ รูปเดิมยังอยู่');
      }
    }
  }

  Widget _managerHeader() {
    final logo = _images[_appearance.logoKey];
    final confirmedUrl = !_publicationUncertain && _profile?.isPublished == true
        ? _profile?.publicUrl
        : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        CircleAvatar(
            radius: 26,
            backgroundColor: AppTheme.accentCyanInk.withValues(alpha: .1),
            child: logo == null
                ? Icon(Icons.storefront_outlined,
                    color: AppTheme.accentCyanInk, size: 28)
                : ClipOval(
                    child: Image.memory(logo,
                        width: 52,
                        height: 52,
                        fit: BoxFit.cover,
                        errorBuilder: (_, error, stack) => Icon(
                            Icons.storefront_outlined,
                            color: AppTheme.accentCyanInk)))),
        const SizedBox(width: 12),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PostDeeBalancedWrap(child: Text(
              _storeNameController.text.trim().isEmpty
                  ? linkInBioText(context, 'ร้านของคุณ', 'Your store')
                  : _storeNameController.text.trim(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.sectionTitle)),
          const SizedBox(height: 4),
          // The scheme adds length without meaning; Copy still copies the
          // full address.
          if (confirmedUrl != null)
            SelectableText(
                confirmedUrl.toString().replaceFirst(RegExp(r'^https?://'), ''),
                key: const ValueKey('link-in-bio-public-url'),
                style: TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary))
          else
            PostDeeBalancedWrap(child: Text(
                _slugController.text.trim().isEmpty
                    ? localizeLinkInBioMessage(context, 'ตั้งชื่อและ URL ในข้อมูลร้าน')
                    : _slugController.text.trim(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: AppTheme.fontLabel, color: AppTheme.textSecondary))),
        ])),
      ]),
      if (confirmedUrl != null) ...[
        const SizedBox(height: 4),
        Wrap(spacing: 8, children: [
          BioUiPress(
              enabled: _canEdit,
              child: TextButton.icon(
                  key: const ValueKey('link-in-bio-copy'),
                  onPressed: _canEdit ? _copyPublicUrl : null,
                  icon: PostDeeCopyIcon(copied: _linkCopied),
                  label: PostDeeCopyLabel(
                      copied: _linkCopied,
                      label: const LinkInBioText('คัดลอกลิงก์'),
                      copiedLabel: const LinkInBioText('คัดลอกแล้ว')))),
          BioUiPress(
              enabled: _canEdit,
              child: TextButton(
                  key: const ValueKey('link-in-bio-open'),
                  onPressed: _canEdit ? _openPublicUrl : null,
                  child: const LinkInBioText('เปิดหน้าเว็บ'))),
        ]),
      ],
      const SizedBox(height: 16),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _managerAction('info', 'ข้อมูลร้าน', 0),
        const SizedBox(width: 8),
        _managerAction('theme', 'ตกแต่ง', 2),
        const SizedBox(width: 8),
        _managerAction('review', 'ดูตัวอย่าง', 3),
      ]),
      const SizedBox(height: 16),
      BioUiPress(
          enabled: _canEdit && !_addingLink,
          // Secondary: "Review and publish" is the one filled action here.
          child: OutlinedButton(
              key: const ValueKey('link-in-bio-add'),
              onPressed: _canEdit && !_addingLink ? _showAddLinkSheet : null,
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(AppTheme.buttonMinHeight)),
              child: const LinkInBioText('เพิ่มลิงก์'))),
      const SizedBox(height: 24),
      Row(children: [
        Expanded(
            child: LinkInBioText('ลิงก์ในหน้าเว็บ',
                style: TextStyle(
                    fontSize: AppTheme.fontHeading,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary))),
        PostDeeBalancedWrap(child: Text(_subscription == null
                ? linkInBioText(context, '${_customLinks.length} ลิงก์',
                    _customLinks.length == 1 ? '1 link' : '${_customLinks.length} links')
                : '${_customLinks.length}/${_subscription!.maxProfileLinks}',
            key: const ValueKey('link-in-bio-link-count'),
            style: TextStyle(fontSize: AppTheme.fontLabel, color: AppTheme.textSecondary))),
      ]),
      if (_subscriptionLoading)
        const Padding(padding: EdgeInsets.only(top: 8),
            child: LinkInBioText('กำลังตรวจจำนวนลิงก์ที่เพิ่มได้...')),
      if (_subscriptionFailed) ...[
        const SizedBox(height: 8),
        const LinkInBioText(_subscriptionUnavailable),
        if (!_showsStatusRetry)
          Align(alignment: Alignment.centerLeft, child: TextButton(
              key: const ValueKey('link-in-bio-retry-subscription'),
              onPressed: _canEdit && !_subscriptionLoading ? _refreshSubscription : null,
              child: const LinkInBioText('ตรวจอีกครั้ง'))),
      ] else if (_subscription != null) ...[
        const SizedBox(height: 8),
        PostDeeBalancedWrap(child: Text(linkInBioText(context,
            'แสดงอยู่ ${_activeLinks.length}/${_subscription!.maxProfileLinks} ลิงก์\nลิงก์ที่ซ่อนไว้ก็นับรวมในจำนวนที่เพิ่มได้',
            "${_activeLinks.length}/${_subscription!.maxProfileLinks} links shown. Hidden links also count toward your plan's limit."))),
        if (_customLinks.length > _subscription!.maxProfileLinks)
          PostDeeBalancedWrap(child: Text(linkInBioText(context,
              'ลิงก์ทั้งหมดยังอยู่ แพ็กเกจนี้แสดงได้สูงสุด ${_subscription!.maxProfileLinks} ลิงก์ กรุณาซ่อนลิงก์ที่เกินก่อนเผยแพร่อีกครั้ง หน้าเว็บที่เผยแพร่ไว้ยังเหมือนเดิม',
              'All your links are kept. Your plan shows up to ${_subscription!.maxProfileLinks} links: hide the extra ones before you publish again. Your live website stays as it is.'))),
      ],
      const SizedBox(height: 12),
      if (_customLinks.isEmpty)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Column(children: [
              LinkInBioText('เพิ่มลิงก์แรกของร้าน',
                  style: TextStyle(
                      fontSize: AppTheme.fontHeading,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary)),
              const SizedBox(height: 6),
              LinkInBioText('เช่น ร้านค้า สินค้า หรือช่องทางติดต่อ',
                  textAlign: TextAlign.center,
                  style:
                      TextStyle(fontSize: AppTheme.fontLabel, color: AppTheme.textSecondary)),
            ])),
    ]);
  }

  Widget _managerAction(String id, String label, int section) =>
      Expanded(
          child: BioUiPress(
              enabled: _canEdit && !_isLoading,
              child: OutlinedButton(
                  key: ValueKey('link-in-bio-step-$id'),
                  onPressed:
                      _canEdit && !_isLoading ? () => _setStep(section) : null,
                  style: OutlinedButton.styleFrom(
                      backgroundColor: AppTheme.glass,
                      foregroundColor: AppTheme.textPrimary,
                      padding: const EdgeInsets.symmetric(
                          vertical: 12, horizontal: 4),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppTheme.radiusMd))),
                  child: LinkInBioText(label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: AppTheme.fontLabel)))));

  BoxDecoration get _infoPanelDecoration => BoxDecoration(
      color: AppTheme.glass,
      border: Border.all(color: AppTheme.border),
      borderRadius: BorderRadius.circular(AppTheme.cardRadius));

  InputDecoration _infoInputDecoration(String hint) => InputDecoration(
      hintText: localizeLinkInBioMessage(context, hint),
      fillColor: AppTheme.midnight,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusMd)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          borderSide: BorderSide(color: AppTheme.border)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          borderSide: BorderSide(color: AppTheme.accentCyanInk, width: 1.5)));

  Widget _infoCounter(String id, int length, int? limit, bool focused) =>
      Visibility(
          key: ValueKey('link-in-bio-info-$id-counter'),
          visible: focused,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: PostDeeBalancedWrap(child: Text('$length/$limit',
              style: TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary))));

  Widget _infoDraftStatus() {
    final saved = _pendingDraftSaves == 0 && !_draftSaveFailed &&
        _savedDraftSignature == _draftSignature(_draft);
    final color = _draftSaveFailed
        ? Theme.of(context).colorScheme.error
        : saved ? AppTheme.successInk : AppTheme.textSecondary;
    return Padding(
        padding: const EdgeInsets.fromLTRB(8, 20, 8, 4),
        child: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Flexible(child: LinkInBioText(_draftStatusText,
                key: const ValueKey('link-in-bio-draft-status'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: AppTheme.fontCaption, color: color))),
          ]),
          const SizedBox(height: 4),
          LinkInBioText('เผยแพร่เพื่อให้ลูกค้าเห็นการแก้ไข',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary)),
        ]));
  }

  /// [panels] false drops the bordered panels around the fields, for the
  /// website, where the form already sits inside the editor card.
  Widget _info({bool panels = true}) => Form(
      key: _infoForm,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Row(
                key: const ValueKey('link-in-bio-info-logo-panel'),
                crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                  key: const ValueKey('link-in-bio-info-logo'),
                  width: 66, height: 66,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                      color: AppTheme.glass,
                      border: Border.all(color: AppTheme.border),
                      borderRadius: BorderRadius.circular(AppTheme.radiusLg)),
                  child: _images[_appearance.logoKey] == null
                      ? Icon(Icons.storefront_outlined, size: 30,
                          color: AppTheme.accentCyanInk)
                      : Image.memory(_images[_appearance.logoKey]!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, error, stack) =>
                              const Icon(Icons.image_not_supported_outlined))),
              const SizedBox(width: 12),
              Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start, children: [
                LinkInBioText('โลโก้ร้าน', style: TextStyle(fontSize: AppTheme.fontBody,
                    fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
                const SizedBox(height: 2),
                Wrap(spacing: 8, children: [
                  TextButton(
                      key: const ValueKey('link-in-bio-image-logo'),
                      onPressed: _canEdit && !_isLoading ? _chooseLogo : null,
                      style: TextButton.styleFrom(
                          foregroundColor: AppTheme.accentCyanInk,
                          padding: const EdgeInsets.symmetric(horizontal: 4)),
                      child: LinkInBioText(_appearance.logoKey == null
                          ? 'เพิ่มโลโก้' : 'เปลี่ยนโลโก้')),
                  if (_appearance.logoKey != null)
                    Tooltip(message: localizeLinkInBioMessage(context, 'ลบโลโก้'), child: TextButton(
                        key: const ValueKey('link-in-bio-remove-logo'),
                        onPressed: _canEdit ? () => setState(() {
                          _appearance = _appearance.copyWith(logoKey: null);
                          _markEdited();
                        }) : null,
                        style: TextButton.styleFrom(
                            foregroundColor: AppTheme.textSecondary,
                            padding: const EdgeInsets.symmetric(horizontal: 4)),
                        child: const LinkInBioText('ลบรูป'))),
                ]),
              ])),
            ])),
        Container(
            key: const ValueKey('link-in-bio-info-fields-panel'),
            padding: panels ? const EdgeInsets.all(16) : EdgeInsets.zero,
            decoration: panels ? _infoPanelDecoration : null,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              LinkInBioText('ชื่อร้าน', style: TextStyle(fontSize: AppTheme.fontBody,
                  fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
              const SizedBox(height: 8),
              Semantics(label: localizeLinkInBioMessage(context, 'ชื่อร้าน'), child: TextField(
                  key: const ValueKey('link-in-bio-store-name'),
                  controller: _storeNameController,
                  enabled: _canEdit,
                  onChanged: (_) => _edited(),
                  maxLength: 80,
                  buildCounter: (context, {required currentLength,
                      required isFocused, required maxLength}) =>
                      _infoCounter('name', currentLength, maxLength, isFocused),
                  textInputAction: TextInputAction.next,
                  decoration: _infoInputDecoration('เช่น ร้านมีนาขายดี'))),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: LinkInBioText('แนะนำร้านสั้น ๆ', style: TextStyle(
                    fontSize: AppTheme.fontBody, fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary))),
                const SizedBox(width: 8),
                LinkInBioText('ไม่บังคับ', textAlign: TextAlign.end,
                    style: TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary)),
              ]),
              const SizedBox(height: 8),
              Semantics(label: localizeLinkInBioMessage(context, 'แนะนำร้านสั้น ๆ'), child: TextFormField(
                  key: const ValueKey('link-in-bio-description'),
                  controller: _descriptionController,
                  enabled: _canEdit,
                  maxLength: 280,
                  buildCounter: (context, {required currentLength,
                      required isFocused, required maxLength}) =>
                      _infoCounter('description', currentLength, maxLength, isFocused),
                  minLines: 3,
                  maxLines: 4,
                  decoration: _infoInputDecoration('ร้านของคุณขายอะไร มีอะไรน่าสนใจ'),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (value) => (value ?? '').length > 280
                      ? 'ข้อความแนะนำร้านยาวเกิน 280 ตัวอักษร' : null,
                  errorBuilder: (context, error) => LinkInBioText(error,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.error)),
                  onChanged: (value) {
                    if (value.length <= 280) {
                      setState(() {
                        _appearance = _appearance.copyWith(description: value);
                        _markEdited();
                      });
                    }
                  })),
            ])),
        const SizedBox(height: 16),
        Container(
            key: const ValueKey('link-in-bio-info-url-panel'),
            padding: panels
                ? const EdgeInsets.symmetric(horizontal: 14)
                : EdgeInsets.zero,
            decoration: panels ? _infoPanelDecoration : null,
            child: ExpansionTile(
                key: const ValueKey('link-in-bio-url-disclosure'),
                controller: _urlSettings,
                initiallyExpanded: _urlExpanded,
                onExpansionChanged: (value) => setState(() => _urlExpanded = value),
                enabled: _canEdit,
                maintainState: true,
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 8),
                shape: const Border(),
                collapsedShape: const Border(),
                trailing: LinkInBioText(_urlExpanded ? 'ย่อ' : 'แก้ไข',
                    style: TextStyle(fontSize: AppTheme.fontLabel, color: AppTheme.accentCyanInk)),
                title: LinkInBioText('ที่อยู่หน้าเว็บของร้าน',
                    key: const ValueKey('link-in-bio-url-settings'),
                    style: TextStyle(fontSize: AppTheme.fontBody, fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary)),
                subtitle: PostDeeBalancedWrap(child: Text(_slugController.text.trim().isEmpty
                        ? localizeLinkInBioMessage(context, 'ตั้งชื่อ URL ร้าน') : _slugController.text.trim(),
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary))),
                children: [
                  TextField(
                      key: const ValueKey('link-in-bio-slug'),
                      controller: _slugController,
                      enabled: _canEdit,
                      onChanged: (_) => _edited(),
                      maxLength: 40,
                      autocorrect: false,
                      textCapitalization: TextCapitalization.none,
                      decoration: InputDecoration(
                          label: const LinkInBioText('ชื่อ URL'), hintText: 'mina-shop',
                          helper: LinkInBioText('a-z, 0-9 และขีดกลาง ความยาว 3–40 ตัวอักษร',
                              style: Theme.of(context).inputDecorationTheme.helperStyle ??
                                  Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: Theme.of(context).colorScheme.onSurfaceVariant)))),
                ])),
        _infoDraftStatus(),
      ]));

  Widget _linkMenu(int index, LinkInBioCustomLink link) =>
      PopupMenuButton<String>(
          key: ValueKey('link-in-bio-link-menu-${link.id}'),
          tooltip: localizeLinkInBioMessage(context, 'ตัวเลือกลิงก์'),
          enabled: _canEdit,
          onSelected: (value) {
            switch (value) {
              case 'feature':
                _featureLink(link.id);
              case 'up':
                _moveLink(index, index - 1);
              case 'down':
                _moveLink(index, index + 1);
              case 'delete':
                _deleteCustomLink(link.id);
            }
          },
          itemBuilder: (_) => [
                PopupMenuItem(
                    key: ValueKey('link-in-bio-feature-${link.id}'),
                    value: 'feature',
                    enabled: _enabledLinkIds.contains(link.id),
                    child: LinkInBioText(_appearance.featuredLinkId == link.id
                        ? 'เลิกตั้งเป็นโปรโมชันเด่น'
                        : 'เลือกเป็นโปรโมชันเด่น')),
                PopupMenuItem(
                    key: ValueKey('link-in-bio-move-up-${link.id}'),
                    value: 'up',
                    enabled: index > 0,
                    child: const LinkInBioText('เลื่อนขึ้น')),
                PopupMenuItem(
                    key: ValueKey('link-in-bio-move-down-${link.id}'),
                    value: 'down',
                    enabled: index < _customLinks.length - 1,
                    child: const LinkInBioText('เลื่อนลง')),
                PopupMenuItem(
                    key: ValueKey('link-in-bio-delete-${link.id}'),
                    value: 'delete',
                    child: Tooltip(
                        message: localizeLinkInBioMessage(context, 'ลบลิงก์'),
                        child: const LinkInBioText('ลบลิงก์'))),
              ]);

  Widget _links() => SliverLayoutBuilder(
      builder: (context, constraints) => SliverReorderableList(
          itemCount: _customLinks.length,
          onReorderItem: _moveLink,
          proxyDecorator: (child, index, animation) => BioUiOriginScope(
              // The drag overlay is outside the tab's scope. Listen to its origin
              // so hiding the tab also removes feedback after the lift has ended.
              originTicker: TickerMode.getValuesNotifier(context),
              child: AnimatedBuilder(
                  animation: animation,
                  child: child,
                  builder: (context, child) => Material(
                      key: const ValueKey('link-in-bio-drag-proxy'),
                      color: Colors.transparent,
                      animationDuration: Duration.zero,
                      borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                      elevation: bioUiMotionAllowed(context)
                          ? 8 * Curves.easeOut.transform(animation.value)
                          : 0,
                      child: child))),
          itemBuilder: (context, index) {
            final link = _customLinks[index];
            return Padding(
                key: ValueKey('link-in-bio-card-${link.id}'),
                padding: const EdgeInsets.only(bottom: 12),
                child: _BioLinkTile(
                    id: link.id,
                    icon: BioPlatformLogo(
                        icon: bioIconId(link),
                        fallbackColor: AppTheme.accentCyanInk),
                    title: link.title,
                    subtitle: link.category.isEmpty
                        ? link.url
                        : '${link.category} • ${link.url}',
                    enabled: _enabledLinkIds.contains(link.id),
                    featured: _appearance.featuredLinkId == link.id,
                    onChanged: _setLinkEnabled,
                    canEdit: _canEdit,
                    onEdit: () => _showEditLinkSheet(link),
                    menu: _linkMenu(index, link),
                    dragHandle: ReorderableDragStartListener(
                        key: ValueKey('link-in-bio-drag-${link.id}'),
                        index: index,
                        enabled: _canEdit,
                        child: Semantics(
                            label: linkInBioText(context, 'จัดลำดับ ${link.title}', 'Reorder ${link.title}'),
                            hint: localizeLinkInBioMessage(context,
                                'ลากเพื่อย้าย หรือใช้เมนูเลื่อนขึ้นและเลื่อนลง'),
                            child: SizedBox(
                                width: 44,
                                height: 48,
                                child: Icon(Icons.drag_indicator,
                                    color: AppTheme.textMuted, size: 22))))));
          }));

  /// [showPreview] false leaves out the small preview above the gallery, for
  /// the website, which shows the whole page beside the editor.
  Widget _themeStep({bool showPreview = true}) =>
      // The app bar already names this step, so no second large title here.
      // Picking a theme is the main job; the extra settings follow the
      // gallery as a secondary action named like the sheet it opens.
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (showPreview) ...[
        BioPreviewViewport(
            height: (MediaQuery.sizeOf(context).height * .17)
                .clamp(120.0, 150.0)
                .toDouble(),
            appearance: _effectiveAppearance,
            child: _draftPreview()),
        const SizedBox(height: 16),
        ],
        BioOwnedModalScope(onOpened: _recordModal, child: BioThemePicker(
            hasPremiumThemeAccess: _themeMembership.value,
            premiumThemeAccess: _themeMembership,
            beforeApply: _checkThemeApplication,
            onMembershipRequested: _openMembershipPlans,
            onMembershipRetry: () async { await _refreshSubscription(force: true); },
            appearance: _appearance,
            storeName: _storeNameController.text,
            slug: _slugController.text,
            links: _customLinks
                .where((link) => _enabledLinkIds.contains(link.id))
                .toList(),
            images: _images,
            imageRevision: _imageRevision,
            enabled: _canEdit && !_isLoading,
            onChanged: (value) => setState(() {
                  _appearance = value;
                    _markEdited();
                  }))),
        const SizedBox(height: 16),
        BioUiPress(
            enabled: _canEdit && !_isLoading,
            child: OutlinedButton(
                key: const ValueKey('link-in-bio-decorate'),
                onPressed: _canEdit && !_isLoading ? _decorate : null,
                child: const LinkInBioText('ตกแต่งเพิ่มเติม'))),
      ]);

  Widget _previewStep() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
            height:
                (MediaQuery.sizeOf(context).height * .4).clamp(220.0, 380.0),
            child: ClipRRect(
                borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                child: SingleChildScrollView(child: _draftPreview()))),
        const SizedBox(height: 16),
        BioUiPress(
            child: TextButton(
                key: const ValueKey('link-in-bio-preview'),
                onPressed: _preview,
                child: const LinkInBioText('ดูตัวอย่างเต็มหน้า'))),
        BioUiPress(
            enabled: _canEdit && !_isLoading,
            child: TextButton(
                key: const ValueKey('link-in-bio-review-info'),
                onPressed: _canEdit && !_isLoading ? () => _setStep(0) : null,
                child: const LinkInBioText('แก้ไขข้อมูลร้านและ URL'))),
      ]);

  Widget _more() => PopupMenuButton<String>(
      key: const ValueKey('link-in-bio-more'),
      tooltip: localizeLinkInBioMessage(context, 'ตัวเลือกเพิ่มเติม'),
      onSelected: (value) {
        switch (value) {
          case 'save':
            _saveDraft();
          case 'refresh':
            _loadProfile();
          case 'unpublish':
            _unpublish();
        }
      },
      itemBuilder: (_) => [
            PopupMenuItem(
                key: const ValueKey('link-in-bio-save-draft'),
                value: 'save',
                enabled: _canEdit,
                child: const LinkInBioText('บันทึกร่าง')),
            PopupMenuItem(
                key: const ValueKey('link-in-bio-refresh'),
                value: 'refresh',
                enabled: !_isLoading && !_isBusy,
                child: const LinkInBioText('ตรวจสถานะหน้าเว็บ')),
            if (_profile?.isPublished == true && !_publicationUncertain)
              PopupMenuItem(
                  key: const ValueKey('link-in-bio-unpublish'),
                  value: 'unpublish',
                  enabled: _canEdit && !_isLoading,
                  child: const LinkInBioText('หยุดเผยแพร่')),
          ]);

  Widget _footer() {
    final ready = _canEdit && !_isLoading;
    final stacked = MediaQuery.sizeOf(context).width < 560 &&
        MediaQuery.textScalerOf(context).scale(14) > 14 * 1.3;
    // Side by side on the links step, "ตรวจและเผยแพร่" gets the wider share
    // so it stays on one line on small phones with large text. The review
    // step keeps equal halves, because "กลับไปที่ลิงก์" needs its half.
    final primaryFlex = _step == 1 ? 3 : 1;
    final secondaryFlex = _step == 1 ? 2 : 1;
    Widget fitAction(Widget child, {required int flex}) => stacked
        ? SizedBox(width: double.infinity, child: child)
        : Expanded(flex: flex, child: child);
    final buttonStyle = ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 52)),
        padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 12, vertical: 10)),
        textStyle: WidgetStatePropertyAll(AppTheme.uiFont(
            fontSize: AppTheme.fontBody, fontWeight: FontWeight.w600)));
    return Padding(
        padding: EdgeInsets.fromLTRB(
            16,
            12,
            16,
            widget.embeddedInTab && MediaQuery.viewInsetsOf(context).bottom == 0
                ? AppTheme.navClearance(context)
                : 16),
        child: _step == 0 || _step == 2
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_step == 2) ...[
                    LinkInBioText('บันทึกลงฉบับร่างเท่านั้น ต้องเผยแพร่เพื่ออัปเดตหน้าเว็บจริง',
                        key: const ValueKey('link-in-bio-decoration-publish-hint'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary)),
                    const SizedBox(height: 8),
                  ],
                  BioUiPress(
                      enabled: ready,
                      child: FilledButton(
                          key: const ValueKey('link-in-bio-done'),
                          onPressed: ready ? _finishSection : null,
                          style: buttonStyle,
                          child: LinkInBioText(
                              _step == 2 ? 'บันทึกและกลับ' : 'เสร็จสิ้น'))),
                ])
            : Flex(
                direction: stacked ? Axis.vertical : Axis.horizontal,
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: stacked
                    ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
                children: [
                fitAction(BioUiPress(
                        enabled: _canEdit,
                        child: OutlinedButton(
                            key: ValueKey(_step == 1
                                ? 'link-in-bio-save'
                                : 'link-in-bio-back-to-links'),
                            onPressed: _canEdit
                                ? _step == 1
                                    ? _saveDraft
                                    : () => _setStep(1)
                                : null,
                            style: buttonStyle,
                            child: LinkInBioText(
                                _step == 1 ? 'บันทึกร่าง' : 'กลับไปที่ลิงก์',
                                textAlign: TextAlign.center))),
                    flex: secondaryFlex),
                SizedBox(width: stacked ? 0 : 10, height: stacked ? 10 : 0),
                fitAction(BioUiPress(
                        enabled:
                            ready && (_step == 1 || !_publicationUncertain),
                        child: FilledButton(
                            key: ValueKey(_step == 1
                                ? 'link-in-bio-review'
                                : 'link-in-bio-publish'),
                            onPressed: ready
                                ? _step == 1
                                    ? () => _setStep(3)
                                    : _publicationUncertain
                                        ? null
                                        : _publish
                                : null,
                            style: buttonStyle,
                            child: LinkInBioText(
                                _isBusy
                                    ? 'กำลังดำเนินการ...'
                                    : _step == 1
                                        ? 'ตรวจและเผยแพร่'
                                        : (_profile?.isPublished ?? false)
                                            ? 'อัปเดต'
                                            : 'เผยแพร่',
                                textAlign: TextAlign.center))),
                    flex: primaryFlex),
              ]));
  }

  /// A confirmed publish leads its notice with the success mark, which lands
  /// once as the notice appears; the copy-link button stays where it is.
  Widget _noticeLine(Widget text) {
    if (!_noticeSuccess) return text;
    return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          PostDeeSuccessMark(
              key: const ValueKey('link-in-bio-publish-success-mark'),
              size: 24,
              animate: bioUiMotionAllowed(context)),
          const SizedBox(width: 8),
          Flexible(child: text),
        ]);
  }

  @override
  Widget build(BuildContext context) {
    final publication = linkInBioPublicationStatus(_profile,
        confirmed: _ownerMatchesSession &&
            _hasConfirmedProfile &&
            !_isLoading &&
            !_profileLoadFailed &&
            !_publicationUncertain);
    final status = _publicationUncertain
        ? 'ยังไม่ทราบผล กรุณาตรวจสถานะ'
        : _isLoading
            ? 'กำลังตรวจสถานะ...'
            : publication == true
                ? 'เผยแพร่แล้ว'
                : publication == false
                    ? 'ยังไม่ได้เผยแพร่'
                    : 'ยังตรวจสถานะหน้าเว็บไม่ได้';
    if (widget.webLayout) {
      return _screenFrame(_webLayout(publication: publication, status: status));
    }
    final scrollDetails = MediaQuery.sizeOf(context).width < 560 &&
        MediaQuery.textScalerOf(context).scale(14) > 14 * 1.3;
    // Publication and draft state share one line so the editor shows a
    // single status, not a stack of status rows.
    final details = <Widget>[
      Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: 16, vertical: 4),
          child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 2,
              children: [
                LinkInBioPublicationDot(published: publication),
                LinkInBioText(status,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: AppTheme.fontLabel,
                        color: AppTheme.textSecondary)),
                if (_step != 0) ...[
                  PostDeeBalancedWrap(child: Text('·',
                      style: TextStyle(
                          fontSize: AppTheme.fontLabel,
                          color: AppTheme.textMuted))),
                  LinkInBioText(_draftStatusText,
                      key: const ValueKey('link-in-bio-draft-status'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: AppTheme.fontLabel,
                          color: AppTheme.textSecondary)),
                ],
              ])),
      if (_noticeMessage != null)
        Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: _noticeLine(Semantics(
                liveRegion: true,
                child: LinkInBioText(localizeLinkInBioNotice(context, _noticeMessage!),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: AppTheme.fontLabel,
                        color: AppTheme.accentCyanInk))))),
    ];
    final body = Material(
        color: AppTheme.pitchBlack,
        child: SafeArea(
            top: !widget.embeddedInTab,
            bottom: !widget.embeddedInTab,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // As a bottom tab the main page is a tab root: no back
                  // arrow, and the title sits where the other tabs' titles
                  // do. Sub-pages and the pushed route keep their arrow.
                  if (widget.embeddedInTab && _step == 1)
                    Padding(
                        padding: EdgeInsets.fromLTRB(
                            MediaQuery.sizeOf(context).width <= 360 ? 8 : 16,
                            8,
                            8,
                            0),
                        child: PostDeeScreenHeader(
                            title: localizeLinkInBioMessage(
                                context, 'ลิงก์ร้าน'),
                            titleKey: const ValueKey('link-in-bio-title'),
                            actions: [_more()]))
                  else
                  Padding(
                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                      child: Row(children: [
                        BioUiPress(
                            enabled: _canEdit,
                            child: IconButton(
                                key: ValueKey(_step != 1
                                    ? 'link-in-bio-close-editor'
                                    : 'link-in-bio-back'),
                                tooltip: localizeLinkInBioMessage(context, 'กลับ'),
                                onPressed: !_canEdit ? null : _leave,
                                icon: const Icon(Icons.arrow_back))),
                        Expanded(
                            child: LinkInBioText(
                                switch (_step) {
                                  0 => 'ข้อมูลร้าน',
                                  2 => 'ตกแต่งหน้าเว็บ',
                                  3 => 'ตรวจและเผยแพร่',
                                  _ => 'ลิงก์ร้าน',
                                },
                                // Leading-aligned like every other screen
                                // title; the main step reads as a tab title.
                                style: _step == 1
                                    ? AppTheme.screenTitle
                                    : AppTheme.sectionTitle)),
                        _more(),
                      ])),
                  if (!scrollDetails) ...details,
                  Expanded(
                      child: BioUiEntrance(
                          key: ValueKey('link-in-bio-section-motion-$_step'),
                          child: CustomScrollView(
                              key: const ValueKey('link-in-bio-content'),
                              controller: _scrollController,
                              slivers: [
                                if (scrollDetails)
                                  SliverToBoxAdapter(child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: details)),
                                SliverPadding(
                                    padding: const EdgeInsets.fromLTRB(
                                        16, 16, 16, 0),
                                    sliver: SliverToBoxAdapter(
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                          if (_copyChoiceNeeded)
                                            Padding(
                                                padding: const EdgeInsets.only(
                                                    bottom: 16),
                                                child: _copyChoice()),
                                          if (_errorMessage != null &&
                                              !(_profileLoadFailed &&
                                                  _errorMessage ==
                                                      _profileLoadFailure))
                                            Padding(
                                                padding: const EdgeInsets.only(
                                                    bottom: 16),
                                                child: LinkInBioText(localizeLinkInBioNotice(context, _errorMessage!),
                                                    style: TextStyle(
                                                        color: Theme.of(context)
                                                            .colorScheme
                                                            .error))),
                                          if (_showsStatusRetry)
                                            Align(
                                                alignment: Alignment.centerLeft,
                                                child: TextButton(
                                                    key: const ValueKey(
                                                        'link-in-bio-retry'),
                                                    onPressed:
                                                        !_isLoading && !_isBusy
                                                            ? _loadProfile
                                                            : null,
                                                    child: const LinkInBioText(
                                                        'ตรวจสถานะอีกครั้ง'))),
                                          if (_hasUnpublishedChanges)
                                            const Padding(
                                                padding:
                                                    EdgeInsets.only(bottom: 12),
                                                child: LinkInBioText(
                                                    'มีการแก้ไขที่ยังไม่เผยแพร่ ลูกค้ายังเห็นหน้าเดิม')),
                                          if (_profile?.isPublished == true &&
                                              _slugController.text.trim() !=
                                                  _profile!.slug)
                                            const Padding(
                                                padding:
                                                    EdgeInsets.only(bottom: 12),
                                                child: LinkInBioText(
                                                    'เมื่อเผยแพร่ชื่อ URL ใหม่ ลิงก์เดิมจะเปิดไม่ได้ ต้องส่งลิงก์ใหม่ให้ลูกค้า')),
                                          switch (_step) {
                                            0 => _info(),
                                            1 => _managerHeader(),
                                            2 => _themeStep(),
                                            _ => _previewStep(),
                                          },
                                        ]))),
                                if (_step == 1)
                                  SliverPadding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 16),
                                      sliver: _links()),
                                const SliverToBoxAdapter(
                                    child: SizedBox(height: 12)),
                              ]))),
                  _footer(),
                ])));
    return _screenFrame(body);
  }

  /// What the phone and the web layout share around their content: leaving
  /// waits for a running action and the draft save, and motion follows the
  /// tab being active.
  Widget _screenFrame(Widget body) {
    return PopScope(
        canPop: !widget.isActive ||
            (!_isBusy && _pendingDraftSaves == 0 && !_draftSaveFailed),
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && widget.isActive) unawaited(_leave());
        },
        child: BioUiMotionScope(
            enabled: widget.isActive,
            child: widget.embeddedInTab
                ? Material(color: Colors.transparent, child: body)
                : Scaffold(backgroundColor: Colors.transparent, body: body)));
  }
}

class _BioLinkTile extends StatelessWidget {
  const _BioLinkTile(
      {required this.id,
      required this.icon,
      required this.title,
      required this.subtitle,
      required this.enabled,
      required this.onChanged,
      required this.menu,
      required this.dragHandle,
      this.onEdit,
      this.canEdit = true,
      this.featured = false});
  final String id;
  final Widget icon;
  final String title;
  final String subtitle;
  final bool enabled;
  final void Function(String id, bool value) onChanged;
  final Widget menu;
  final Widget dragHandle;
  final VoidCallback? onEdit;
  final bool canEdit;
  final bool featured;

  @override
  Widget build(BuildContext context) => Material(
      color: AppTheme.glass,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          side: BorderSide(color: AppTheme.border)),
      child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 8, 8, 0),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 8), child: dragHandle),
            Expanded(
                child: Column(children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                    child: BioUiPress(
                        enabled: canEdit && onEdit != null,
                        child: InkWell(
                            onTap: canEdit ? onEdit : null,
                            borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                            child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(children: [
                                        icon,
                                        const SizedBox(width: 8),
                                        Expanded(
                                            child: PostDeeBalancedWrap(child: Text(title,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                    fontSize: AppTheme.fontBody,
                                                    fontWeight: FontWeight.w600,
                                                    color:
                                                        AppTheme.textPrimary)))),
                                        if (featured)
                                          Icon(Icons.star,
                                              size: 16,
                                              color: AppTheme.accentCyanInk),
                                      ]),
                                      const SizedBox(height: 4),
                                      PostDeeBalancedWrap(child: Text(subtitle,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              fontSize: AppTheme.fontCaption,
                                              color: AppTheme.textSecondary))),
                                    ]))))),
                Semantics(
                    label: linkInBioText(context, 'แสดงลิงก์ $title', 'Show link $title'),
                    child: Switch.adaptive(
                        key: ValueKey('link-in-bio-toggle-$id'),
                        value: enabled,
                        onChanged:
                            canEdit ? (value) => onChanged(id, value) : null)),
              ]),
              Divider(height: 1, color: AppTheme.borderSoft),
              Row(children: [
                Tooltip(
                    message: localizeLinkInBioMessage(context, 'แก้ไขลิงก์'),
                    child: BioUiPress(
                        enabled: canEdit && onEdit != null,
                        child: TextButton(
                            key: ValueKey('link-in-bio-edit-$id'),
                            onPressed: canEdit ? onEdit : null,
                            style: TextButton.styleFrom(
                                foregroundColor: AppTheme.textSecondary,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                minimumSize: const Size(0, 44)),
                            child: const LinkInBioText('แก้ไข',
                                style: TextStyle(fontSize: AppTheme.fontLabel))))),
                Expanded(
                    child: enabled
                        ? const SizedBox.shrink()
                        : LinkInBioText('ซ่อนอยู่',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: TextStyle(
                                fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary))),
                menu,
              ]),
            ])),
          ])));
}

class _AddLinkSheet extends StatefulWidget {
  const _AddLinkSheet({
    this.initialLink,
    this.validateAddition,
  });

  final LinkInBioCustomLink? initialLink;
  final Future<String?> Function()? validateAddition;

  @override
  State<_AddLinkSheet> createState() => _AddLinkSheetState();
}

class _AddLinkSheetState extends State<_AddLinkSheet> {
  final _form = GlobalKey<FormState>();
  final _errorKey = GlobalKey();
  late final TextEditingController _titleController;
  late final TextEditingController _urlController;
  late final TextEditingController _categoryController;
  late String _icon;
  String? _font;
  String? _textColor;
  String? _buttonColor;
  String? _errorMessage;
  final _linkAdvanced = ExpansibleController();
  bool _advancedOpen = false;
  bool _hasCustomTitle = false;
  bool _isSubmitting = false;
  bool _canLocalizeAutomaticTitle = false;
  String? _automaticTitleSource;
  String? _automaticTitleValue;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.initialLink?.title);
    _urlController = TextEditingController(text: widget.initialLink?.url);
    _hasCustomTitle = _titleController.text.trim().isNotEmpty;
    _categoryController =
        TextEditingController(text: widget.initialLink?.category);
    _icon = widget.initialLink?.icon ?? 'auto';
    _font = widget.initialLink?.font;
    _textColor = widget.initialLink?.textColor;
    _buttonColor = widget.initialLink?.buttonColor;
    _updateTitleFromUrl();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _canLocalizeAutomaticTitle = true;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _urlController.dispose();
    _categoryController.dispose();
    _linkAdvanced.dispose();
    super.dispose();
  }

  void _updateTitleFromUrl() {
    if (_hasCustomTitle) return;
    final input = _urlController.text;
    // A locale change must not rewrite a label that was already generated.
    if (_automaticTitleSource == input &&
        _automaticTitleValue == _titleController.text) {
      return;
    }
    final suggested = suggestedBioLinkTitle(input) ?? '';
    final title = _canLocalizeAutomaticTitle
        ? localizeLinkInBioMessage(context, suggested)
        : suggested;
    _automaticTitleSource = input;
    _automaticTitleValue = title;
    if (_titleController.text == title) return;
    _titleController.value = TextEditingValue(
        text: title, selection: TextSelection.collapsed(offset: title.length));
  }

  bool get _scrollErrorWithContent => MediaQuery.sizeOf(context).width < 560 &&
      MediaQuery.textScalerOf(context).scale(14) > 14 * 1.3;

  void _showError(String message) {
    setState(() => _errorMessage = message);
    if (!_scrollErrorWithContent) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _errorKey.currentContext;
      if (target != null) unawaited(Scrollable.ensureVisible(target));
    });
  }

  Widget _validationError() => Padding(
      key: _errorKey,
      padding: const EdgeInsets.only(top: 8),
      child: Semantics(
          liveRegion: true,
          child: LinkInBioText(localizeLinkInBioNotice(context, _errorMessage!),
              style: TextStyle(color: Theme.of(context).colorScheme.error))));

  Future<void> _submit() async {
    if (_isSubmitting) return;
    _updateTitleFromUrl();
    if (!_form.currentState!.validate()) {
      _linkAdvanced.expand();
      return;
    }
    final title = _titleController.text.trim();
    final url = normalizeBioLinkInput(_urlController.text);
    final error = linkInBioLinkError(title, url);
    if (error != null) {
      _showError(error);
      return;
    }
    final link = LinkInBioCustomLink(
      id: widget.initialLink?.id ??
          'custom_${DateTime.now().microsecondsSinceEpoch}',
      title: title,
      url: url,
      category: _categoryController.text.trim(),
      icon: _icon,
      font: _font,
      textColor: _textColor,
      buttonColor: _buttonColor,
    );
    if (widget.validateAddition != null) {
      setState(() {
        _isSubmitting = true;
        _errorMessage = null;
      });
      final error = await widget.validateAddition!();
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      if (error != null) {
        _showError(error);
        return;
      }
    }
    if (mounted) Navigator.of(context).pop(link);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return BioUiMotionScope(
        child: Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: SafeArea(
                child: SizedBox(
                    key: const ValueKey('link-in-bio-link-sheet'),
                    height: (MediaQuery.sizeOf(context).height - bottomInset)
                        .clamp(
                            0.0,
                            _advancedOpen
                                ? MediaQuery.sizeOf(context).height * .86
                                : 430.0)
                        .toDouble(),
                    // Transparent so the standard sheet surface shows through.
                    child: Material(
                      type: MaterialType.transparency,
                      child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: Column(children: [
                            Row(children: [
                              Expanded(
                                  child: LinkInBioText(
                                      widget.initialLink == null
                                          ? 'เพิ่มลิงก์ใหม่'
                                          : 'แก้ไขลิงก์',
                                      style: AppTheme.sectionTitle)),
                              BioUiPress(
                                  child: IconButton(
                                      tooltip: localizeLinkInBioMessage(context, 'ปิด'),
                                      onPressed: () => Navigator.pop(context),
                                      icon: const Icon(Icons.close))),
                            ]),
                            Expanded(
                                child: AbsorbPointer(
                                    absorbing: _isSubmitting,
                                    child: Form(
                                    key: _form,
                                    child: SingleChildScrollView(
                                        child: Column(children: [
                                      if (_errorMessage != null && _scrollErrorWithContent)
                                        _validationError(),
                                      TextField(
                                          key: const ValueKey(
                                              'link-in-bio-link-title'),
                                          controller: _titleController,
                                          onChanged: (value) =>
                                              _hasCustomTitle =
                                                  value.trim().isNotEmpty,
                                          maxLength: 80,
                                          textInputAction: TextInputAction.next,
                                          decoration: InputDecoration(
                                              label: const LinkInBioText('ชื่อปุ่ม'),
                                              hintText: localizeLinkInBioMessage(context,
                                                  'เว้นว่างเพื่อใช้ชื่อจากลิงก์'))),
                                      TextField(
                                          key: const ValueKey(
                                              'link-in-bio-link-url'),
                                          controller: _urlController,
                                          onChanged: (_) =>
                                              _updateTitleFromUrl(),
                                          maxLength: 2048,
                                          keyboardType: TextInputType.url,
                                          decoration: InputDecoration(
                                              label: const LinkInBioText('ลิงก์หรือช่องทางติดต่อ'),
                                              hintText: 'https://...',
                                              helper: LinkInBioText('วางลิงก์เว็บไซต์ อีเมล หรือเบอร์โทร',
                                                  style: Theme.of(context).inputDecorationTheme.helperStyle ??
                                                      Theme.of(context).textTheme.bodySmall?.copyWith(
                                                          color: Theme.of(context).colorScheme.onSurfaceVariant)))),
                                      ExpansionTile(
                                        key: const ValueKey(
                                            'link-in-bio-link-advanced-disclosure'),
                                        controller: _linkAdvanced,
                                        maintainState: true,
                                        onExpansionChanged: (value) => setState(
                                            () => _advancedOpen = value),
                                        tilePadding: EdgeInsets.zero,
                                        title: const LinkInBioText('ตัวเลือกเพิ่มเติม',
                                            key: ValueKey(
                                                'link-in-bio-link-advanced')),
                                        children: [
                                          TextFormField(
                                              key: const ValueKey(
                                                  'link-in-bio-link-category'),
                                              controller: _categoryController,
                                              maxLength: 60,
                                              validator: (value) => (value ??
                                                              '')
                                                          .trim()
                                                          .length >
                                                      60
                                                  ? 'หมวดหมู่ยาวเกิน 60 ตัวอักษร'
                                                  : null,
                                              errorBuilder: (context, error) =>
                                                  LinkInBioText(error,
                                                      style: Theme.of(context)
                                                          .textTheme.bodySmall
                                                          ?.copyWith(color: Theme.of(context)
                                                              .colorScheme.error)),
                                              decoration: InputDecoration(
                                                  label: const LinkInBioText('หมวดหมู่'),
                                                  hintText: localizeLinkInBioMessage(context,
                                                      'เช่น ช้อปสินค้า หรือ ติดต่อ'))),
                                          const SizedBox(height: 10),
                                          InkWell(
                                              key: const ValueKey(
                                                  'link-in-bio-link-icon'),
                                              onTap: () async {
                                                final value =
                                                    await showBioPlatformPicker(
                                                        context, _icon);
                                                if (mounted && value != null) {
                                                  setState(() => _icon = value);
                                                }
                                              },
                                              child: InputDecorator(
                                                  decoration:
                                                      const InputDecoration(
                                                          label: LinkInBioText('โลโก้'),
                                                          suffixIcon: Icon(Icons
                                                              .expand_more)),
                                                  child: Row(children: [
                                                    BioPlatformLogo(
                                                        icon: _icon,
                                                        fallbackColor: AppTheme
                                                            .textSecondary),
                                                    const SizedBox(width: 10),
                                                    Expanded(
                                                        child: PostDeeBalancedWrap(child: Text(
                                                            bioPlatformLabel(
                                                                _icon, context: context)))),
                                                  ]))),
                                          const SizedBox(height: 16),
                                          const LinkInBioText(
                                              'ปรับปุ่มนี้แยกจากธีมได้ หรือเว้นว่างเพื่อใช้ค่าของธีม'),
                                          const SizedBox(height: 10),
                                          BioFontField(
                                              key: const ValueKey(
                                                  'link-in-bio-link-font'),
                                              label: 'ฟอนต์ปุ่มนี้',
                                              value: _font,
                                              allowDefault: true,
                                              onChanged: (value) => setState(
                                                  () => _font = value)),
                                          const SizedBox(height: 10),
                                          BioColorField(
                                              key: const ValueKey(
                                                  'link-in-bio-link-text-color'),
                                              label: 'สีข้อความปุ่มนี้',
                                              value: _textColor,
                                              allowEmpty: true,
                                              onChanged: (value) => setState(
                                                  () => _textColor = value)),
                                          const SizedBox(height: 10),
                                          BioColorField(
                                              key: const ValueKey(
                                                  'link-in-bio-link-button-color'),
                                              label: 'สีพื้นปุ่มนี้',
                                              value: _buttonColor,
                                              allowEmpty: true,
                                              onChanged: (value) => setState(
                                                  () => _buttonColor = value)),
                                        ],
                                      ),
                                    ]))))),
                            if (_errorMessage != null && !_scrollErrorWithContent)
                              _validationError(),
                            const SizedBox(height: 10),
                            SizedBox(
                                width: double.infinity,
                                child: BioUiPress(
                                    child: FilledButton(
                                        key: const ValueKey(
                                            'link-in-bio-link-save'),
                                        onPressed: _isSubmitting ? null : _submit,
                                        child: const LinkInBioText('บันทึกลิงก์')))),
                          ])),
                    )))));
  }
}
