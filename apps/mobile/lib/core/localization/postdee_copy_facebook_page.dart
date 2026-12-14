/// App-owned copy for connecting Facebook without a Facebook Page (owner
/// request 2026-12-15): PostDee posts only to a Page, so the connect guide
/// says a Page is needed and links to Facebook's page for creating one, and
/// Connect channels says so again, with the same link, when an attempt
/// shares no Page. Values are Vietnamese and Filipino (Tagalog). The
/// Japanese, Spanish and Portuguese copy are the maps below, spread into
/// their catalogs.
const facebookPageUiTranslations = <String, (String, String)>{
  'You need a Facebook Page that you manage. A personal profile cannot post. If you have no Page yet, create one before you continue.': (
    'Bạn cần có Trang Facebook do bạn quản lý. Trang cá nhân không đăng được. Nếu chưa có Trang, hãy tạo Trang trước khi tiếp tục.',
    'Kailangan mo ng Facebook Page na ikaw ang namamahala. Hindi makakapag-post ang personal profile. Kung wala ka pang Page, gumawa muna bago magpatuloy.'
  ),
  'You need a Facebook Page that you manage. If you have none, create one first, then connect again and choose it.': (
    'Bạn cần có Trang Facebook do bạn quản lý. Nếu chưa có, hãy tạo Trang trước, rồi kết nối lại và chọn Trang đó.',
    'Kailangan mo ng Facebook Page na ikaw ang namamahala. Kung wala pa, gumawa muna, saka ikonekta ulit at piliin ito.'
  ),
  'Create a Facebook Page': ('Tạo Trang Facebook', 'Gumawa ng Facebook Page'),
  'Could not open Facebook to create a Page. Please try again.': (
    'Không mở được Facebook để tạo Trang. Vui lòng thử lại.',
    'Hindi mabuksan ang Facebook para gumawa ng Page. Subukan ulit.'
  ),
};

const facebookPageJapaneseUiTranslations = <String, String>{
  'You need a Facebook Page that you manage. A personal profile cannot post. If you have no Page yet, create one before you continue.':
      'あなたが管理しているFacebookページが必要です。個人のプロフィールには投稿できません。まだページがない場合は、続ける前にページを作成してください。',
  'You need a Facebook Page that you manage. If you have none, create one first, then connect again and choose it.':
      'あなたが管理しているFacebookページが必要です。ない場合は先にページを作成してから、もう一度連携してそのページを選んでください。',
  'Create a Facebook Page': 'Facebookページを作成',
  'Could not open Facebook to create a Page. Please try again.':
      'ページを作成するためにFacebookを開けませんでした。もう一度お試しください。',
};

/// Latin-American Spanish, spread into `spanishUiTranslations`.
const facebookPageSpanishUiTranslations = <String, String>{
  'You need a Facebook Page that you manage. A personal profile cannot post. If you have no Page yet, create one before you continue.':
      'Necesitas una página de Facebook que administres. Un perfil personal no puede publicar. Si todavía no tienes una página, créala antes de continuar.',
  'You need a Facebook Page that you manage. If you have none, create one first, then connect again and choose it.':
      'Necesitas una página de Facebook que administres. Si no tienes una, créala primero y luego vuelve a conectar y elígela.',
  'Create a Facebook Page': 'Crear una página de Facebook',
  'Could not open Facebook to create a Page. Please try again.':
      'No se pudo abrir Facebook para crear una página. Intenta de nuevo.',
};

/// Brazilian Portuguese, spread into `portugueseUiTranslations`.
const facebookPagePortugueseUiTranslations = <String, String>{
  'You need a Facebook Page that you manage. A personal profile cannot post. If you have no Page yet, create one before you continue.':
      'Você precisa de uma página do Facebook que você gerencia. Um perfil pessoal não pode publicar. Se ainda não tiver uma página, crie uma antes de continuar.',
  'You need a Facebook Page that you manage. If you have none, create one first, then connect again and choose it.':
      'Você precisa de uma página do Facebook que você gerencia. Se não tiver, crie uma primeiro, depois conecte de novo e escolha essa página.',
  'Create a Facebook Page': 'Criar uma página do Facebook',
  'Could not open Facebook to create a Page. Please try again.':
      'Não foi possível abrir o Facebook para criar uma página. Tente de novo.',
};
