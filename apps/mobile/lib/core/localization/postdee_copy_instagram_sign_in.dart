/// App-owned copy for connecting Instagram and Threads, which signs in with
/// Instagram (owner question 2026-12-13): the connect guide says what
/// Instagram's sign-in pages need, and Connect channels says it again when
/// an Instagram or Threads attempt ends without an account. Values are
/// Vietnamese and Filipino (Tagalog). The Japanese, Spanish and Portuguese
/// copy are the maps below, spread into their catalogs.
const instagramSignInUiTranslations = <String, (String, String)>{
  "A personal account cannot connect. You can switch to a professional account for free in the Instagram app's settings.": (
    'Không thể kết nối tài khoản cá nhân. Bạn có thể chuyển sang tài khoản chuyên nghiệp miễn phí trong phần cài đặt của ứng dụng Instagram.',
    'Hindi maikokonekta ang personal account. Puwede kang lumipat sa professional account nang libre sa settings ng Instagram app.'
  ),
  'Your Instagram account needs a Threads profile. If it has none, open the Threads app to create one first.': (
    'Tài khoản Instagram của bạn cần có hồ sơ Threads. Nếu chưa có, hãy mở ứng dụng Threads để tạo trước.',
    'Kailangan ng Instagram account mo ng Threads profile. Kung wala pa, buksan muna ang Threads app para gumawa nito.'
  ),
  'Have your Instagram password ready. The page may ask you to sign in again.': (
    'Hãy chuẩn bị sẵn mật khẩu Instagram. Trang kết nối có thể yêu cầu bạn đăng nhập lại.',
    'Ihanda ang password mo sa Instagram. Baka hingin ng page na mag-sign in ka ulit.'
  ),
  'Instagram is not connected yet.': (
    'Instagram chưa được kết nối.',
    'Hindi pa nakakonekta ang Instagram.'
  ),
  'Threads is not connected yet.': (
    'Threads chưa được kết nối.',
    'Hindi pa nakakonekta ang Threads.'
  ),
  'If signing in fails, tap Forgot password on that page, then connect again.': (
    'Nếu không đăng nhập được, hãy nhấn Quên mật khẩu trên trang đó, rồi kết nối lại.',
    'Kung hindi ka makapag-sign in, i-tap ang Forgot password sa page na iyon, saka ikonekta ulit.'
  ),
  // Instagram only (2026-12-14): signing in through Facebook left a tester on
  // Instagram's redirect spinner.
  'Sign in with your Instagram username and password, not through Facebook, where the page can get stuck.': (
    'Hãy đăng nhập bằng tên người dùng và mật khẩu Instagram, đừng đăng nhập qua Facebook vì trang có thể bị treo.',
    'Mag-sign in gamit ang username at password mo sa Instagram, hindi sa pamamagitan ng Facebook, dahil puwedeng ma-stuck ang page.'
  ),
  'Connect again with your Instagram username and password, not through Facebook. If you forgot the password, tap Forgot password on that page.': (
    'Hãy kết nối lại bằng tên người dùng và mật khẩu Instagram, không qua Facebook. Nếu quên mật khẩu, hãy nhấn Quên mật khẩu trên trang đó.',
    'Ikonekta ulit gamit ang username at password mo sa Instagram, hindi sa pamamagitan ng Facebook. Kung nakalimutan mo ang password, i-tap ang Forgot password sa page na iyon.'
  ),
};

const instagramSignInJapaneseUiTranslations = <String, String>{
  "A personal account cannot connect. You can switch to a professional account for free in the Instagram app's settings.":
      '個人用アカウントは連携できません。Instagramアプリの設定から、無料でプロアカウントに切り替えられます。',
  'Your Instagram account needs a Threads profile. If it has none, open the Threads app to create one first.':
      'InstagramアカウントにThreadsプロフィールが必要です。まだない場合は、先にThreadsアプリを開いて作成してください。',
  'Have your Instagram password ready. The page may ask you to sign in again.':
      'Instagramのパスワードを用意しておいてください。連携ページで再度ログインを求められることがあります。',
  'Instagram is not connected yet.': 'Instagramはまだ連携されていません。',
  'Threads is not connected yet.': 'Threadsはまだ連携されていません。',
  'If signing in fails, tap Forgot password on that page, then connect again.':
      'ログインできない場合は、そのページで「パスワードを忘れた場合」をタップしてから、もう一度連携してください。',
  'Sign in with your Instagram username and password, not through Facebook, where the page can get stuck.':
      'Facebook経由ではなく、Instagramのユーザーネームとパスワードでログインしてください。Facebook経由だとページが止まることがあります。',
  'Connect again with your Instagram username and password, not through Facebook. If you forgot the password, tap Forgot password on that page.':
      'Facebook経由ではなく、Instagramのユーザーネームとパスワードでもう一度連携してください。パスワードを忘れた場合は、そのページで「パスワードを忘れた場合」をタップしてください。',
};

/// Latin-American Spanish, spread into `spanishUiTranslations`.
const instagramSignInSpanishUiTranslations = <String, String>{
  "A personal account cannot connect. You can switch to a professional account for free in the Instagram app's settings.":
      'No se puede conectar una cuenta personal. Puedes cambiar a una cuenta profesional gratis en la configuración de la app de Instagram.',
  'Your Instagram account needs a Threads profile. If it has none, open the Threads app to create one first.':
      'Tu cuenta de Instagram necesita un perfil de Threads. Si todavía no tiene uno, abre la app de Threads para crearlo primero.',
  'Have your Instagram password ready. The page may ask you to sign in again.':
      'Ten a mano tu contraseña de Instagram. La página puede pedirte que vuelvas a iniciar sesión.',
  'Instagram is not connected yet.': 'Instagram todavía no está conectado.',
  'Threads is not connected yet.': 'Threads todavía no está conectado.',
  'If signing in fails, tap Forgot password on that page, then connect again.':
      'Si no puedes iniciar sesión, toca ¿Olvidaste tu contraseña? en esa página y vuelve a conectar.',
  'Sign in with your Instagram username and password, not through Facebook, where the page can get stuck.':
      'Inicia sesión con tu nombre de usuario y contraseña de Instagram, no a través de Facebook, porque la página puede quedarse cargando.',
  'Connect again with your Instagram username and password, not through Facebook. If you forgot the password, tap Forgot password on that page.':
      'Vuelve a conectar con tu nombre de usuario y contraseña de Instagram, no a través de Facebook. Si olvidaste la contraseña, toca ¿Olvidaste tu contraseña? en esa página.',
};

/// Brazilian Portuguese, spread into `portugueseUiTranslations`.
const instagramSignInPortugueseUiTranslations = <String, String>{
  "A personal account cannot connect. You can switch to a professional account for free in the Instagram app's settings.":
      'Não é possível conectar uma conta pessoal. Você pode mudar para uma conta profissional de graça nas configurações do app do Instagram.',
  'Your Instagram account needs a Threads profile. If it has none, open the Threads app to create one first.':
      'Sua conta do Instagram precisa de um perfil no Threads. Se ainda não tiver, abra o app do Threads para criar um primeiro.',
  'Have your Instagram password ready. The page may ask you to sign in again.':
      'Tenha a senha do Instagram em mãos. A página pode pedir que você entre de novo.',
  'Instagram is not connected yet.': 'O Instagram ainda não está conectado.',
  'Threads is not connected yet.': 'O Threads ainda não está conectado.',
  'If signing in fails, tap Forgot password on that page, then connect again.':
      'Se não conseguir entrar, toque em Esqueceu a senha? nessa página e conecte de novo.',
  'Sign in with your Instagram username and password, not through Facebook, where the page can get stuck.':
      'Entre com seu nome de usuário e senha do Instagram, não pelo Facebook, porque a página pode travar.',
  'Connect again with your Instagram username and password, not through Facebook. If you forgot the password, tap Forgot password on that page.':
      'Conecte de novo com seu nome de usuário e senha do Instagram, não pelo Facebook. Se esqueceu a senha, toque em Esqueceu a senha? nessa página.',
};
