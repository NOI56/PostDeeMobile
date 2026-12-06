/// App-owned copy for connecting YouTube with a Google account that has no
/// YouTube channel yet (owner report 2026-12-06): the connect guide says a
/// channel is needed, and Connect channels says so again, with a way to
/// create one, when the attempt ends without an account. Values are
/// Vietnamese and Filipino (Tagalog). The Japanese, Spanish and Portuguese
/// copy are the maps below, spread into their catalogs.
const youTubeChannelUiTranslations = <String, (String, String)>{
  'You need a YouTube channel. If your Google account has no channel yet, create one on YouTube before you continue.': (
    'Bạn cần có kênh YouTube. Nếu tài khoản Google của bạn chưa có kênh, hãy tạo kênh trên YouTube trước khi tiếp tục.',
    'Kailangan mo ng YouTube channel. Kung wala pang channel ang Google account mo, gumawa muna sa YouTube bago magpatuloy.'
  ),
  'YouTube is not connected yet. If the Google account you chose has no YouTube channel, create one first, then connect again.': (
    'YouTube chưa được kết nối. Nếu tài khoản Google bạn đã chọn chưa có kênh YouTube, hãy tạo kênh trước rồi kết nối lại.',
    'Hindi pa nakakonekta ang YouTube. Kung walang YouTube channel ang Google account na pinili mo, gumawa muna ng channel, saka ikonekta ulit.'
  ),
  'Create a YouTube channel': ('Tạo kênh YouTube', 'Gumawa ng YouTube channel'),
  'Could not open the YouTube channel page. Please try again.': (
    'Không mở được trang tạo kênh YouTube. Vui lòng thử lại.',
    'Hindi mabuksan ang page ng YouTube channel. Subukan ulit.'
  ),
};

const youTubeChannelJapaneseUiTranslations = <String, String>{
  'You need a YouTube channel. If your Google account has no channel yet, create one on YouTube before you continue.':
      'YouTubeチャンネルが必要です。Googleアカウントにまだチャンネルがない場合は、先にYouTubeでチャンネルを作成してから続けてください。',
  'YouTube is not connected yet. If the Google account you chose has no YouTube channel, create one first, then connect again.':
      'YouTubeはまだ連携されていません。選んだGoogleアカウントにYouTubeチャンネルがない場合は、先にチャンネルを作成してから、もう一度連携してください。',
  'Create a YouTube channel': 'YouTubeチャンネルを作成',
  'Could not open the YouTube channel page. Please try again.':
      'YouTubeチャンネルのページを開けませんでした。もう一度お試しください。',
};

/// Latin-American Spanish, spread into `spanishUiTranslations`.
const youTubeChannelSpanishUiTranslations = <String, String>{
  'You need a YouTube channel. If your Google account has no channel yet, create one on YouTube before you continue.':
      'Necesitas un canal de YouTube. Si tu cuenta de Google todavía no tiene canal, crea uno en YouTube antes de continuar.',
  'YouTube is not connected yet. If the Google account you chose has no YouTube channel, create one first, then connect again.':
      'YouTube todavía no está conectado. Si la cuenta de Google que elegiste no tiene canal de YouTube, crea uno primero y vuelve a conectar.',
  'Create a YouTube channel': 'Crear un canal de YouTube',
  'Could not open the YouTube channel page. Please try again.':
      'No se pudo abrir la página del canal de YouTube. Intenta de nuevo.',
};

/// Brazilian Portuguese, spread into `portugueseUiTranslations`.
const youTubeChannelPortugueseUiTranslations = <String, String>{
  'You need a YouTube channel. If your Google account has no channel yet, create one on YouTube before you continue.':
      'Você precisa de um canal no YouTube. Se a sua conta do Google ainda não tem canal, crie um no YouTube antes de continuar.',
  'YouTube is not connected yet. If the Google account you chose has no YouTube channel, create one first, then connect again.':
      'O YouTube ainda não está conectado. Se a conta do Google que você escolheu não tem canal no YouTube, crie um primeiro e conecte de novo.',
  'Create a YouTube channel': 'Criar um canal no YouTube',
  'Could not open the YouTube channel page. Please try again.':
      'Não foi possível abrir a página do canal do YouTube. Tente de novo.',
};
