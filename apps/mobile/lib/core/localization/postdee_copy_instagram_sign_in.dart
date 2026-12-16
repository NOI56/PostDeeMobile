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
  'If your Instagram account is linked to a Facebook Page you manage, you can connect through Facebook instead and sign in with your Facebook account.': (
    'Nếu tài khoản Instagram của bạn đã liên kết với Trang Facebook do bạn quản lý, bạn có thể kết nối qua Facebook và đăng nhập bằng tài khoản Facebook của mình.',
    'Kung naka-link ang Instagram account mo sa Facebook Page na pinamamahalaan mo, puwede kang kumonekta sa pamamagitan ng Facebook at mag-sign in gamit ang Facebook account mo.'
  ),
  'Connect through Facebook': (
    'Kết nối qua Facebook',
    'Kumonekta gamit ang Facebook'
  ),
  'Connect through Instagram': (
    'Kết nối qua Instagram',
    'Kumonekta gamit ang Instagram'
  ),
  'Instagram did not connect through Facebook.': (
    'Chưa kết nối được Instagram qua Facebook.',
    'Hindi naikonekta ang Instagram gamit ang Facebook.'
  ),
  'The Instagram account must be a professional account linked to a Facebook Page you manage. If it is not linked, connect with your Instagram username and password instead.': (
    'Tài khoản Instagram phải là tài khoản chuyên nghiệp đã liên kết với Trang Facebook do bạn quản lý. Nếu chưa liên kết, hãy kết nối bằng tên người dùng và mật khẩu Instagram.',
    'Kailangang professional account ang Instagram account at naka-link sa Facebook Page na pinamamahalaan mo. Kung hindi pa naka-link, kumonekta na lang gamit ang username at password mo sa Instagram.'
  ),
  'If connecting on your phone does not work, sign in to the same PostDee account on a computer at {site} and connect there. Then post from your phone as usual.': (
    'Nếu không kết nối được trên điện thoại, hãy đăng nhập cùng tài khoản PostDee trên máy tính tại {site} và kết nối ở đó. Sau đó bạn vẫn đăng bài từ điện thoại như bình thường.',
    'Kung hindi gumana ang pagkonekta sa phone mo, mag-sign in sa parehong PostDee account sa computer sa {site} at doon kumonekta. Pagkatapos, mag-post mula sa phone mo gaya ng dati.'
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
  'If your Instagram account is linked to a Facebook Page you manage, you can connect through Facebook instead and sign in with your Facebook account.':
      'Instagramアカウントが、あなたが管理するFacebookページにリンクされている場合は、Facebook経由で連携し、Facebookアカウントでログインすることもできます。',
  'Connect through Facebook':
      'Facebook経由で連携',
  'Connect through Instagram':
      'Instagram経由で連携',
  'Instagram did not connect through Facebook.':
      'Facebook経由でInstagramを連携できませんでした。',
  'The Instagram account must be a professional account linked to a Facebook Page you manage. If it is not linked, connect with your Instagram username and password instead.':
      'Instagramアカウントは、あなたが管理するFacebookページにリンクされたプロアカウントである必要があります。リンクしていない場合は、Instagramのユーザーネームとパスワードで連携してください。',
  'If connecting on your phone does not work, sign in to the same PostDee account on a computer at {site} and connect there. Then post from your phone as usual.':
      'スマートフォンで連携できない場合は、パソコンで{site}を開き、同じPostDeeアカウントでログインして連携してください。その後は、いつもどおりスマートフォンから投稿できます。',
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
  'If your Instagram account is linked to a Facebook Page you manage, you can connect through Facebook instead and sign in with your Facebook account.':
      'Si tu cuenta de Instagram está vinculada a una página de Facebook que administras, también puedes conectarla a través de Facebook e iniciar sesión con tu cuenta de Facebook.',
  'Connect through Facebook':
      'Conectar con Facebook',
  'Connect through Instagram':
      'Conectar con Instagram',
  'Instagram did not connect through Facebook.':
      'Instagram no se conectó a través de Facebook.',
  'The Instagram account must be a professional account linked to a Facebook Page you manage. If it is not linked, connect with your Instagram username and password instead.':
      'La cuenta de Instagram debe ser una cuenta profesional vinculada a una página de Facebook que administres. Si no está vinculada, conéctala con tu nombre de usuario y contraseña de Instagram.',
  'If connecting on your phone does not work, sign in to the same PostDee account on a computer at {site} and connect there. Then post from your phone as usual.':
      'Si no logras conectar desde tu teléfono, inicia sesión con la misma cuenta de PostDee en una computadora en {site} y conecta allí. Después, publica desde tu teléfono como siempre.',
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
  'If your Instagram account is linked to a Facebook Page you manage, you can connect through Facebook instead and sign in with your Facebook account.':
      'Se a sua conta do Instagram estiver vinculada a uma Página do Facebook que você gerencia, você também pode conectar pelo Facebook e entrar com a sua conta do Facebook.',
  'Connect through Facebook':
      'Conectar pelo Facebook',
  'Connect through Instagram':
      'Conectar pelo Instagram',
  'Instagram did not connect through Facebook.':
      'O Instagram não foi conectado pelo Facebook.',
  'The Instagram account must be a professional account linked to a Facebook Page you manage. If it is not linked, connect with your Instagram username and password instead.':
      'A conta do Instagram precisa ser uma conta profissional vinculada a uma Página do Facebook que você gerencia. Se não estiver vinculada, conecte com seu nome de usuário e senha do Instagram.',
  'If connecting on your phone does not work, sign in to the same PostDee account on a computer at {site} and connect there. Then post from your phone as usual.':
      'Se não conseguir conectar pelo celular, entre na mesma conta do PostDee em um computador em {site} e conecte por lá. Depois, publique pelo celular normalmente.',
};
