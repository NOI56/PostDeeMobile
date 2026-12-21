part of 'connections_screen.dart';

/// A Facebook connect attempt that shared no Page (owner request
/// 2026-12-15). PostDee posts only to a Facebook Page, and a seller who has
/// none could only go round "connect again and choose a Page", so Connect
/// channels also says a Page is needed and opens Facebook's page for
/// creating one. The next connect or refresh clears it, like
/// [_ConnectedPlatformsCardState._attemptNotice].
extension _ConnectionsFacebookPageHint on _ConnectedPlatformsCardState {
  Widget _buildFacebookPageHint() => Column(
        key: const ValueKey('connections-facebook-page-hint'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PostDeeNotice(
            message: keepWordsTogether(_text(
                'ต้องมีเพจ Facebook ที่คุณดูแลอยู่ ถ้ายังไม่มี ให้สร้างเพจก่อน แล้วกดเชื่อมต่ออีกครั้งและเลือกเพจนั้น',
                'You need a Facebook Page that you manage. If you have none, create one first, then connect again and choose it.')),
            icon: Icons.info_outline,
            color: AppTheme.warning,
          ),
          const SizedBox(height: AppTheme.spaceXs),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              key: const ValueKey('connections-facebook-create-page'),
              onPressed: _openFacebookPageCreation,
              icon: const Icon(Icons.open_in_new, size: 18),
              label: PostDeeBalancedWrap(
                  child: Text(_text('สร้างเพจ Facebook', 'Create a Facebook Page'))),
            ),
          ),
        ],
      );

  Future<void> _openFacebookPageCreation() async {
    if (await launchFacebookPageCreation()) return;
    _showMessage(_text('เปิดหน้าสร้างเพจ Facebook ไม่ได้ กรุณาลองใหม่อีกครั้ง',
        'Could not open Facebook to create a Page. Please try again.'),
        about: SocialPlatform.facebookReels);
  }
}
