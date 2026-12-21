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
  'Instagram is not connected yet.': (
    'Instagram chưa được kết nối.',
    'Hindi pa nakakonekta ang Instagram.'
  ),
  'Threads is not connected yet.': (
    'Threads chưa được kết nối.',
    'Hindi pa nakakonekta ang Threads.'
  ),
  // Instagram only (2026-12-14): signing in through Facebook left a tester on
  // Instagram's redirect spinner. Both lines say the Instagram password is
  // not the Facebook one (owner, 2026-12-14).
  "Sign in with your Instagram username and password, which is not your Facebook password. Don't use the Facebook button: the page can get stuck there.": (
    'Hãy đăng nhập bằng tên người dùng và mật khẩu Instagram, khác với mật khẩu Facebook. Đừng nhấn nút Facebook vì trang có thể bị treo.',
    'Mag-sign in gamit ang username at password mo sa Instagram, na iba sa password mo sa Facebook. Huwag i-tap ang button ng Facebook dahil puwedeng ma-stuck ang page.'
  ),
  'Sign in with your Instagram username and password, which is not your Facebook password.': (
    'Hãy đăng nhập bằng tên người dùng và mật khẩu Instagram, khác với mật khẩu Facebook.',
    'Mag-sign in gamit ang username at password mo sa Instagram, na iba sa password mo sa Facebook.'
  ),
  'If you signed up for Instagram with Facebook or forgot the password, tap "Forgot password" on that page to set one first.': (
    'Nếu bạn đã đăng ký Instagram bằng Facebook hoặc quên mật khẩu, hãy nhấn "Quên mật khẩu" trên trang đó để đặt mật khẩu trước.',
    'Kung nag-sign up ka sa Instagram gamit ang Facebook o nakalimutan mo ang password, i-tap ang "Forgot password" sa page na iyon para gumawa muna ng password.'
  ),
  // Facebook sign-in for Instagram and connecting on a computer (2026-12-16).
  'Connect through Facebook': (
    'Kết nối qua Facebook',
    'Kumonekta gamit ang Facebook'
  ),
  'Connect through Instagram': (
    'Kết nối qua Instagram',
    'Kumonekta gamit ang Instagram'
  ),
  'Instagram did not connect through Facebook yet.': (
    'Chưa kết nối được Instagram qua Facebook.',
    'Hindi naikonekta ang Instagram gamit ang Facebook.'
  ),
  // The short hint after an attempt that ended without an account
  // (owner, 2026-12-21).
  'Professional accounts only, free to switch.': (
    'Chỉ tài khoản chuyên nghiệp, chuyển đổi miễn phí.',
    'Professional account lang, libre ang paglipat.'
  ),
  'Use your Instagram password, not your Facebook one.': (
    'Dùng mật khẩu Instagram, không phải mật khẩu Facebook.',
    'Gamitin ang password mo sa Instagram, hindi ang sa Facebook.'
  ),
  'No password, or forgot it? Tap "Forgot password" there.': (
    'Chưa có hoặc quên mật khẩu? Nhấn "Quên mật khẩu" ở trang đó.',
    'Wala o nakalimutan ang password? I-tap doon ang "Forgot password".'
  ),
  'Your Instagram account must have a Threads profile.': (
    'Tài khoản Instagram cần có hồ sơ Threads.',
    'Kailangan ng Instagram account mo ng Threads profile.'
  ),
  'It must be a professional account linked to your Facebook Page.': (
    'Phải là tài khoản chuyên nghiệp đã liên kết với Trang Facebook của bạn.',
    'Kailangang professional account ito na naka-link sa Facebook Page mo.'
  ),
  'If it is not linked, connect through Instagram instead.': (
    'Nếu chưa liên kết, hãy kết nối qua Instagram.',
    'Kung hindi pa naka-link, kumonekta na lang gamit ang Instagram.'
  ),
  'Still not working? Connect on a computer at {site} with the same account.': (
    'Vẫn chưa được? Hãy kết nối trên máy tính tại {site} bằng cùng tài khoản PostDee.',
    'Hindi pa rin gumana? Kumonekta sa computer sa {site} gamit ang parehong PostDee account.'
  ),
};

const instagramSignInJapaneseUiTranslations = <String, String>{
  "A personal account cannot connect. You can switch to a professional account for free in the Instagram app's settings.":
      '個人用アカウントは連携できません。Instagramアプリの設定から、無料でプロアカウントに切り替えられます。',
  'Your Instagram account needs a Threads profile. If it has none, open the Threads app to create one first.':
      'InstagramアカウントにThreadsプロフィールが必要です。まだない場合は、先にThreadsアプリを開いて作成してください。',
  'Instagram is not connected yet.': 'Instagramはまだ連携されていません。',
  'Threads is not connected yet.': 'Threadsはまだ連携されていません。',
  "Sign in with your Instagram username and password, which is not your Facebook password. Don't use the Facebook button: the page can get stuck there.":
      'Instagramのユーザーネームとパスワードでログインしてください。Facebookのパスワードとは別です。Facebookのボタンは使わないでください。ページが止まることがあります。',
  'Sign in with your Instagram username and password, which is not your Facebook password.':
      'Instagramのユーザーネームとパスワードでログインしてください。Facebookのパスワードとは別です。',
  'If you signed up for Instagram with Facebook or forgot the password, tap "Forgot password" on that page to set one first.':
      'Facebookを使ってInstagramに登録した場合やパスワードを忘れた場合は、そのページで「パスワードを忘れた場合」をタップして、先にパスワードを設定してください。',
  // Facebook sign-in for Instagram and connecting on a computer (2026-12-16).
  'Connect through Facebook':
      'Facebook経由で連携',
  'Connect through Instagram':
      'Instagram経由で連携',
  'Instagram did not connect through Facebook yet.':
      'Facebook経由でInstagramを連携できませんでした。',
  // The short hint after an attempt that ended without an account
  // (owner, 2026-12-21).
  'Professional accounts only, free to switch.':
      'プロアカウントのみ（切り替えは無料）。',
  'Use your Instagram password, not your Facebook one.':
      'Facebookではなく、Instagramのパスワードを使ってください。',
  'No password, or forgot it? Tap "Forgot password" there.':
      'パスワードがない場合や忘れた場合は、そのページで「パスワードを忘れた場合」をタップしてください。',
  'Your Instagram account must have a Threads profile.':
      'InstagramアカウントにThreadsプロフィールが必要です。',
  'It must be a professional account linked to your Facebook Page.':
      'あなたのFacebookページにリンクされたプロアカウントが必要です。',
  'If it is not linked, connect through Instagram instead.':
      'リンクしていない場合は、Instagram経由で連携してください。',
  'Still not working? Connect on a computer at {site} with the same account.':
      'それでも連携できない場合は、パソコンで{site}を開き、同じPostDeeアカウントで連携してください。',
};

/// Latin-American Spanish, spread into `spanishUiTranslations`.
const instagramSignInSpanishUiTranslations = <String, String>{
  "A personal account cannot connect. You can switch to a professional account for free in the Instagram app's settings.":
      'No se puede conectar una cuenta personal. Puedes cambiar a una cuenta profesional gratis en la configuración de la app de Instagram.',
  'Your Instagram account needs a Threads profile. If it has none, open the Threads app to create one first.':
      'Tu cuenta de Instagram necesita un perfil de Threads. Si todavía no tiene uno, abre la app de Threads para crearlo primero.',
  'Instagram is not connected yet.': 'Instagram todavía no está conectado.',
  'Threads is not connected yet.': 'Threads todavía no está conectado.',
  "Sign in with your Instagram username and password, which is not your Facebook password. Don't use the Facebook button: the page can get stuck there.":
      'Inicia sesión con tu nombre de usuario y contraseña de Instagram, que no es tu contraseña de Facebook. No uses el botón de Facebook, porque la página puede quedarse cargando.',
  'Sign in with your Instagram username and password, which is not your Facebook password.':
      'Inicia sesión con tu nombre de usuario y contraseña de Instagram, que no es tu contraseña de Facebook.',
  'If you signed up for Instagram with Facebook or forgot the password, tap "Forgot password" on that page to set one first.':
      'Si te registraste en Instagram con Facebook u olvidaste la contraseña, toca "¿Olvidaste tu contraseña?" en esa página para crear una primero.',
  // Facebook sign-in for Instagram and connecting on a computer (2026-12-16).
  'Connect through Facebook':
      'Conectar con Facebook',
  'Connect through Instagram':
      'Conectar con Instagram',
  'Instagram did not connect through Facebook yet.':
      'Instagram no se conectó a través de Facebook.',
  // The short hint after an attempt that ended without an account
  // (owner, 2026-12-21).
  'Professional accounts only, free to switch.':
      'Solo cuentas profesionales; cambiar es gratis.',
  'Use your Instagram password, not your Facebook one.':
      'Usa tu contraseña de Instagram, no la de Facebook.',
  'No password, or forgot it? Tap "Forgot password" there.':
      '¿No tienes contraseña o la olvidaste? Toca "¿Olvidaste tu contraseña?" en esa página.',
  'Your Instagram account must have a Threads profile.':
      'Tu cuenta de Instagram necesita un perfil de Threads.',
  'It must be a professional account linked to your Facebook Page.':
      'Debe ser una cuenta profesional vinculada a tu página de Facebook.',
  'If it is not linked, connect through Instagram instead.':
      'Si no está vinculada, conéctala con Instagram.',
  'Still not working? Connect on a computer at {site} with the same account.':
      '¿Sigue sin funcionar? Conecta desde una computadora en {site} con la misma cuenta de PostDee.',
};

/// Brazilian Portuguese, spread into `portugueseUiTranslations`.
const instagramSignInPortugueseUiTranslations = <String, String>{
  "A personal account cannot connect. You can switch to a professional account for free in the Instagram app's settings.":
      'Não é possível conectar uma conta pessoal. Você pode mudar para uma conta profissional de graça nas configurações do app do Instagram.',
  'Your Instagram account needs a Threads profile. If it has none, open the Threads app to create one first.':
      'Sua conta do Instagram precisa de um perfil no Threads. Se ainda não tiver, abra o app do Threads para criar um primeiro.',
  'Instagram is not connected yet.': 'O Instagram ainda não está conectado.',
  'Threads is not connected yet.': 'O Threads ainda não está conectado.',
  "Sign in with your Instagram username and password, which is not your Facebook password. Don't use the Facebook button: the page can get stuck there.":
      'Entre com seu nome de usuário e senha do Instagram, que não é a sua senha do Facebook. Não use o botão do Facebook, porque a página pode travar.',
  'Sign in with your Instagram username and password, which is not your Facebook password.':
      'Entre com seu nome de usuário e senha do Instagram, que não é a sua senha do Facebook.',
  'If you signed up for Instagram with Facebook or forgot the password, tap "Forgot password" on that page to set one first.':
      'Se você criou o Instagram com o Facebook ou esqueceu a senha, toque em "Esqueceu a senha?" nessa página para criar uma primeiro.',
  // Facebook sign-in for Instagram and connecting on a computer (2026-12-16).
  'Connect through Facebook':
      'Conectar pelo Facebook',
  'Connect through Instagram':
      'Conectar pelo Instagram',
  'Instagram did not connect through Facebook yet.':
      'O Instagram não foi conectado pelo Facebook.',
  // The short hint after an attempt that ended without an account
  // (owner, 2026-12-21).
  'Professional accounts only, free to switch.':
      'Só contas profissionais; a mudança é gratuita.',
  'Use your Instagram password, not your Facebook one.':
      'Use sua senha do Instagram, não a do Facebook.',
  'No password, or forgot it? Tap "Forgot password" there.':
      'Não tem senha ou esqueceu? Toque em "Esqueceu a senha?" nessa página.',
  'Your Instagram account must have a Threads profile.':
      'Sua conta do Instagram precisa de um perfil no Threads.',
  'It must be a professional account linked to your Facebook Page.':
      'Precisa ser uma conta profissional vinculada à sua Página do Facebook.',
  'If it is not linked, connect through Instagram instead.':
      'Se não estiver vinculada, conecte pelo Instagram.',
  'Still not working? Connect on a computer at {site} with the same account.':
      'Ainda não funcionou? Conecte em um computador em {site} com a mesma conta do PostDee.',
};
