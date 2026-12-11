/// App-owned copy for the scissors on each part of "คลิปที่แบ่งไว้" (owner
/// request 2026-12-11): the clip editor makes a new file for one part of a
/// split clip set. Values are Vietnamese and Filipino (Tagalog); the
/// Japanese, Spanish and Portuguese maps below are spread into their
/// catalogs.
const splitPartEditUiTranslations = <String, (String, String)>{
  'Edit this part': ('Chỉnh sửa phần này', 'I-edit ang bahaging ito'),
  'Edited clip saved': (
    'Đã lưu clip đã chỉnh sửa',
    'Na-save ang na-edit na clip'
  ),
  "Edited clip saved. Choose this part's cover again on the review step.": (
    'Đã lưu clip đã chỉnh sửa. Hãy chọn lại ảnh bìa của phần này ở bước Xem lại.',
    'Na-save ang na-edit na clip. Pumili ulit ng cover ng bahaging ito sa hakbang na Suriin.'
  ),
  'Could not save the edited clip. This part keeps its earlier clip.': (
    'Không lưu được clip đã chỉnh sửa. Phần này vẫn dùng clip trước đó.',
    'Hindi na-save ang na-edit na clip. Ang dating clip pa rin ang gamit ng bahaging ito.'
  ),
};

const splitPartEditJapaneseUiTranslations = <String, String>{
  'Edit this part': 'このパートを編集',
  'Edited clip saved': '編集したクリップを保存しました',
  "Edited clip saved. Choose this part's cover again on the review step.":
      '編集したクリップを保存しました。確認ステップで、このパートのカバーをもう一度選んでください。',
  'Could not save the edited clip. This part keeps its earlier clip.':
      '編集したクリップを保存できませんでした。このパートは前のクリップのままです。',
};

/// Latin-American Spanish, spread into `spanishUiTranslations`.
const splitPartEditSpanishUiTranslations = <String, String>{
  'Edit this part': 'Editar esta parte',
  'Edited clip saved': 'Clip editado guardado',
  "Edited clip saved. Choose this part's cover again on the review step.":
      'Clip editado guardado. Vuelve a elegir la portada de esta parte en el paso Revisar.',
  'Could not save the edited clip. This part keeps its earlier clip.':
      'No se pudo guardar el clip editado. Esta parte conserva su clip anterior.',
};

/// Brazilian Portuguese, spread into `portugueseUiTranslations`.
const splitPartEditPortugueseUiTranslations = <String, String>{
  'Edit this part': 'Editar esta parte',
  'Edited clip saved': 'Clipe editado salvo',
  "Edited clip saved. Choose this part's cover again on the review step.":
      'Clipe editado salvo. Escolha de novo a capa desta parte na etapa Revisar.',
  'Could not save the edited clip. This part keeps its earlier clip.':
      'Não foi possível salvar o clipe editado. Esta parte continua com o clipe anterior.',
};
