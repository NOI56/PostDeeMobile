/// Store-page controls and theme names; never merchant-written content.
const storeUiTranslations = <String, (String, String)>{
  'Choose {label}': ('Chọn {label}', 'Piliin ang {label}'),
  'Enter a color code, e.g. #1A2B3C': (
    'Nhập mã màu, ví dụ #1A2B3C',
    'Maglagay ng color code, hal. #1A2B3C'
  ),
  'Use theme font': (
    'Dùng phông chữ của giao diện',
    'Gamitin ang font ng theme'
  ),
  '{label} color': ('Màu {label}', 'Kulay ng {label}'),
  '{label} font': ('Phông chữ {label}', 'Font ng {label}'),
  'Remove {label}': ('Xóa {label}', 'Alisin ang {label}'),
  'Effects': ('Hiệu ứng', 'Mga effect'),
  'Animated background': ('Nền chuyển động', 'Gumagalaw na background'),
  'Fade in links': ('Liên kết hiện dần', 'Unti-unting lumalabas ang mga link'),
  'Gently animate the featured promotion': (
    'Chuyển động nhẹ cho khuyến mãi nổi bật',
    'Bahagyang gumagalaw ang tampok na promo'
  ),
  'Floating stickers': ('Nhãn dán nổi', 'Mga lumulutang na sticker'),
  'None': ('Không có', 'Wala'),
  'Hearts': ('Trái tim', 'Mga puso'),
  'Flowers': ('Hoa', 'Mga bulaklak'),
  'Sparkles': ('Lấp lánh', 'Mga kislap'),
  'See each effect in the preview above.': (
    'Xem hiệu ứng ở phần xem trước phía trên.',
    'Makikita ang bawat effect sa preview sa itaas.'
  ),
  'Images and background': ('Hình ảnh và nền', 'Mga larawan at background'),
  'Store description': ('Giới thiệu cửa hàng', 'Paglalarawan ng tindahan'),
  'Background style': ('Kiểu nền', 'Estilo ng background'),
  'Solid color': ('Một màu', 'Solid na kulay'),
  'Gradient': ('Chuyển màu', 'Gradient'),
  'Image': ('Hình ảnh', 'Larawan'),
  'Background color': ('Màu nền', 'Kulay ng background'),
  'Gradient end color': ('Màu cuối dải chuyển màu', 'Huling kulay ng gradient'),
  'Add a background image before publishing': (
    'Thêm ảnh nền trước khi xuất bản',
    'Magdagdag ng background image bago i-publish'
  ),
  'Background dimming {percent}%': (
    'Độ tối nền {percent}%',
    'Dilim ng background: {percent}%'
  ),
  'Button colors and shape': (
    'Màu và hình dạng nút',
    'Mga kulay at hugis ng button'
  ),
  'Content area color': ('Màu vùng nội dung', 'Kulay ng content area'),
  'Button shape': ('Hình dạng nút', 'Hugis ng button'),
  'Rounded': ('Bo góc', 'Bilog ang sulok'),
  'Pill': ('Bo tròn hai đầu', 'Hugis kapsula'),
  'Square corners': ('Góc vuông', 'Matulis ang sulok'),
  'Featured promotion': ('Khuyến mãi nổi bật', 'Tampok na promo'),
  'Featured promotion heading': (
    'Tiêu đề khuyến mãi nổi bật',
    'Pamagat ng tampok na promo'
  ),
  'Promotion heading: 40 characters max.': (
    'Tiêu đề khuyến mãi: tối đa 40 ký tự.',
    'Pamagat ng promo: hanggang 40 character.'
  ),
  "Set the featured promotion from a link's menu": (
    'Đặt khuyến mãi nổi bật từ menu của từng liên kết',
    'Itakda ang tampok na promo mula sa menu ng isang link'
  ),
  'More customization': ('Tùy chỉnh thêm', 'Iba pang pag-customize'),
  'Your theme is kept. Subscribe to a paid plan to use it again. You can still edit text and images.':
      (
    'Giao diện cũ vẫn được giữ. Đăng ký gói trả phí để dùng lại. Bạn vẫn sửa được chữ và hình ảnh.',
    'Naka-save pa ang dati mong theme. Mag-subscribe sa paid plan para magamit ulit ito. Puwede mo pa ring i-edit ang text at mga larawan.'
  ),
  'Changing the theme resets colors and fonts. Your text, images and links are kept.':
      (
    'Đổi giao diện sẽ đặt lại màu và phông chữ. Chữ, hình ảnh và liên kết vẫn được giữ.',
    'Kapag pinalitan ang theme, mare-reset ang mga kulay at font. Mananatili ang teksto, mga larawan at link.'
  ),
  'Apply to draft': ('Áp dụng cho bản nháp', 'Ilapat sa draft'),
  'Choose a color': ('Chọn màu', 'Pumili ng kulay'),
  'Color #{hex}': ('Màu #{hex}', 'Kulay #{hex}'),
  'Hue': ('Sắc độ', 'Hue'),
  'Saturation': ('Độ bão hòa', 'Saturation'),
  'Brightness': ('Độ sáng', 'Liwanag'),
  'Use this color': ('Dùng màu này', 'Gamitin ang kulay na ito'),
  'Your store': ('Cửa hàng của bạn', 'Tindahan mo'),
  'Open link': ('Mở liên kết', 'Buksan ang link'),
  'Choose a channel below': (
    'Chọn một kênh bên dưới',
    'Pumili ng channel sa ibaba'
  ),
  'Add a link to see a preview': (
    'Thêm liên kết để xem trước',
    'Magdagdag ng link para makita ang preview'
  ),
  'Create a store page with PostDee': (
    'Tạo trang cửa hàng bằng PostDee',
    'Gumawa ng pahina ng tindahan gamit ang PostDee'
  ),
  "Could not save your draft's images yet. Please try again later.": (
    'Chưa lưu được ảnh của bản nháp. Vui lòng thử lại sau.',
    'Hindi pa ma-save ang mga larawan ng draft. Subukan muli mamaya.'
  ),
  'Could not load the preview image. Open the menu and tap “Check website status” to try again.':
      (
    'Không thể tải ảnh xem trước. Mở menu và nhấn “Kiểm tra trạng thái trang web” để thử lại.',
    'Hindi ma-load ang preview image. Buksan ang menu at i-tap ang “Suriin ang status ng website” para subukan muli.'
  ),
  "Could not save your draft's images yet. Please try again before changing an image.":
      (
    'Chưa lưu được ảnh của bản nháp. Vui lòng thử lại trước khi đổi ảnh.',
    'Hindi pa ma-save ang mga larawan ng draft. Subukan muli bago magpalit ng larawan.'
  ),
  'You can show up to 20 links.': (
    'Bạn có thể hiện tối đa 20 liên kết.',
    'Hanggang 20 link ang puwede mong ipakita.'
  ),
  'You can show up to 50 links.': (
    'Bạn có thể hiện tối đa 50 liên kết.',
    'Hanggang 50 link ang puwede mong ipakita.'
  ),
  'Add a background image or choose a solid background before publishing.': (
    'Thêm ảnh nền hoặc chọn nền một màu trước khi xuất bản.',
    'Magdagdag ng background image o pumili ng solid na background bago i-publish.'
  ),
  'This link is invalid. Please remove it and add it again.': (
    'Liên kết không hợp lệ. Vui lòng xóa rồi thêm lại.',
    'Hindi wasto ang link na ito. Alisin ito at idagdag muli.'
  ),
  'Published, but the draft could not be saved on this device. Please save the draft again.':
      (
    'Đã xuất bản nhưng không thể lưu bản nháp trên thiết bị. Vui lòng lưu lại bản nháp.',
    'Na-publish na pero hindi ma-save ang draft sa device na ito. I-save muli ang draft.'
  ),
  'Undo': ('Hoàn tác', 'I-undo'),
  'Could not upload the logo. Please try again. Your previous image has been kept.':
      (
    'Không thể tải logo lên. Vui lòng thử lại. Ảnh trước vẫn được giữ.',
    'Hindi ma-upload ang logo. Subukan muli. Napanatili ang dating larawan.'
  ),
  'Category: 60 characters max.': (
    'Danh mục: tối đa 60 ký tự.',
    'Kategorya: hanggang 60 character.'
  ),
  'Enter a button label with 1–80 characters.': (
    'Nhập tên nút gồm 1–80 ký tự.',
    'Maglagay ng label ng button na may 1–80 character.'
  ),
  'Enter a link starting with https:// or http://, an email, or a phone number (7–15 digits, no spaces or dashes).':
      (
    'Nhập liên kết bắt đầu bằng https:// hoặc http://, email hoặc số điện thoại (7–15 chữ số, không có dấu cách hay gạch nối).',
    'Maglagay ng link na nagsisimula sa https:// o http://, email, o numero ng telepono (7–15 digit, walang space o gitling).'
  ),
  'Choose an image no larger than 20 MB.': (
    'Chọn ảnh không lớn hơn 20 MB.',
    'Pumili ng larawang hindi lalampas sa 20 MB.'
  ),
  'This image is too detailed. Please choose another.': (
    'Ảnh này quá phức tạp. Vui lòng chọn ảnh khác.',
    'Masyadong detalyado ang larawang ito. Pumili ng iba.'
  ),
  'Could not upload the image. Please try again. Your previous image has been kept.':
      (
    'Không thể tải ảnh lên. Vui lòng thử lại. Ảnh trước vẫn được giữ.',
    'Hindi ma-upload ang larawan. Subukan muli. Napanatili ang dating larawan.'
  ),
  'Could not open this image. Please choose another image.': (
    'Không thể mở ảnh này. Vui lòng chọn ảnh khác.',
    'Hindi mabuksan ang larawang ito. Pumili ng ibang larawan.'
  ),
  'Could not save the logo. Please try again.': (
    'Không thể lưu logo. Vui lòng thử lại.',
    'Hindi ma-save ang logo. Subukan muli.'
  ),
  'Type and fine lines': ('Chữ và nét mảnh', 'Teksto at pinong linya'),
  'Lavender bands': ('Dải tím oải hương', 'Mga guhit na lavender'),
  'Simple featured image': ('Ảnh nổi bật đơn giản', 'Simpleng featured image'),
  'White paper notebook': ('Sổ giấy trắng', 'Kuwaderno na may puting papel'),
  'Fine line rails': ('Khung nét mảnh', 'Mga pinong guhit'),
  'Pebble grid': ('Lưới đá cuội', 'Grid ng maliliit na bato'),
  'Airy gallery': ('Phòng tranh thoáng đãng', 'Maaliwalas na gallery'),
  'Daily poster': ('Áp phích hằng ngày', 'Pang-araw-araw na poster'),
  'Pocket window': ('Cửa sổ nhỏ', 'Munting bintana'),
  'Note collage': ('Ghép giấy ghi chú', 'Collage ng mga note'),
  'Side ribbons': ('Ruy băng hai bên', 'Mga laso sa gilid'),
  'Simple steps': ('Bậc thang đơn giản', 'Mga simpleng baitang'),
  'Plain paper ticket': ('Vé giấy đơn giản', 'Simpleng tiket na papel'),
  'Picture frame arch': ('Khung ảnh vòm', 'Arkong frame ng larawan'),
  'Open glass shelves': ('Kệ kính mở', 'Mga bukas na istanteng salamin'),
  'Layered torn paper': (
    'Giấy xé nhiều lớp',
    'Patong-patong na punit na papel'
  ),
  'Studio seal': ('Dấu studio', 'Selyo ng studio'),
  'Fine branches': ('Cành cây mảnh', 'Mga pinong sanga'),
  'Simple scalloped edge': ('Viền lượn đơn giản', 'Simpleng alon-along gilid'),
  'Signature card': ('Thẻ chữ ký', 'Signature card'),
  'Minimal': ('Tối giản', 'Minimalist'),
  'Mint clay': ('Đất sét xanh bạc hà', 'Clay na mint'),
  'Peach clay': ('Đất sét hồng đào', 'Clay na peach'),
  'Soft clouds': ('Mây mềm mại', 'Malalambot na ulap'),
  'Sand clay': ('Đất sét màu cát', 'Clay na kulay-buhangin'),
  'Folded paper': ('Giấy gấp', 'Tinuping papel'),
  'Paper stage': ('Sân khấu giấy', 'Entabladong papel'),
  'Paper ribbon': ('Ruy băng giấy', 'Lasong papel'),
  'Lavender glass': ('Kính tím oải hương', 'Salaming lavender'),
  'Misty glass': ('Kính phủ sương', 'Maulap na salamin'),
  'Sage glass': ('Kính xanh xô thơm', 'Salaming sage green'),
  'Night chrome': ('Crôm đêm', 'Chrome sa gabi'),
  'Low-poly dawn': ('Bình minh đa giác', 'Low-poly na bukang-liwayway'),
  'Zen garden': ('Vườn thiền', 'Harding Zen'),
  'Wooden toy blocks': ('Khối gỗ đồ chơi', 'Mga laruang bloke na kahoy'),
  'Parcel stack': ('Chồng bưu kiện', 'Tumpok ng mga pakete'),
  'Glazed tiles': ('Gạch men', 'Mga makinang na tile'),
  'Pop shapes': ('Hình khối nổi bật', 'Mga hugis na pop'),
  'Neon night': ('Đêm neon', 'Gabing neon'),
  'Raw concrete': ('Bê tông thô', 'Kongkretong walang palitada'),
  'Terrazzo steps': ('Bậc thang terrazzo', 'Mga baitang na terrazzo'),
  'Cartoon': ('Hoạt hình', 'Cartoon'),
  'Doodle shop': ('Cửa hàng nét vẽ', 'Tindahang doodle'),
  'Comic panels': ('Khung truyện tranh', 'Mga panel ng komiks'),
  'Little tag buddy': ('Thẻ nhỏ đáng yêu', 'Munting kaibigang tag'),
  'Sticker sheet': ('Tờ nhãn dán', 'Sheet ng mga sticker'),
  'Chalkboard': ('Bảng phấn', 'Pisara'),
  'Street shopfront': ('Mặt tiền cửa hàng', 'Harapan ng tindahan'),
  'Chat bubbles': ('Bong bóng chat', 'Mga chat bubble'),
  'Signposts': ('Biển chỉ đường', 'Mga karatula'),
  'Crayon sky': ('Bầu trời sáp màu', 'Langit na krayola'),
  'Cartoon rocket': ('Tên lửa hoạt hình', 'Cartoon na rocket'),
  'Puppet stage': ('Sân khấu rối', 'Entablado ng papet'),
  'Corkboard': ('Bảng ghim', 'Corkboard'),
  'Treasure map': ('Bản đồ kho báu', 'Mapa ng kayamanan'),
  'Party bunting': ('Cờ tiệc', 'Mga banderitas ng party'),
  'Jigsaw': ('Ghép hình', 'Jigsaw puzzle'),
  'Pixel landscape': ('Phong cảnh pixel', 'Pixel na tanawin'),
  'Rainy day': ('Ngày mưa', 'Araw ng ulan'),
  'Hot-air balloons': ('Khinh khí cầu', 'Mga hot-air balloon'),
  'Under the sea': ('Dưới biển', 'Sa ilalim ng dagat'),
  'Tiny town': ('Thị trấn nhỏ', 'Munting bayan'),
  'Gold leaf': ('Vàng lá', 'Gintong palara'),
  'White marble': ('Cẩm thạch trắng', 'Puting marmol'),
  'Thai gold pattern': ('Hoa văn vàng Thái', 'Gintong disenyong Thai'),
  'Art Deco': ('Art Deco', 'Art Deco'),
  'Cut emerald': ('Ngọc lục bảo mài', 'Hinasa na esmeralda'),
  'Pearl strands': ('Chuỗi ngọc trai', 'Mga kuwintas na perlas'),
  'Wine velvet': ('Nhung màu rượu vang', 'Velvet na kulay-alak'),
  'Champagne bubbles': ('Bọt champagne', 'Mga bula ng champagne'),
  'Guilloche engraving': ('Hoa văn khắc guilloché', 'Ukit na guilloche'),
  'Rose gold': ('Vàng hồng', 'Rose gold'),
  'Midnight stars': ('Sao nửa đêm', 'Mga bituin sa hatinggabi'),
  'Gold-veined onyx': ('Mã não vân vàng', 'Onyx na may gintong guhit'),
  'Silk ribbon': ('Ruy băng lụa', 'Lasong seda'),
  'Crystal': ('Pha lê', 'Kristal'),
  'Damask': ('Gấm damask', 'Damask'),
  'Golden palms': ('Lá cọ vàng', 'Mga gintong palmera'),
  'Spotlight': ('Đèn sân khấu', 'Spotlight'),
  'Colonnade': ('Hàng cột', 'Hanay ng mga haligi'),
  'Hand-stitched leather': ('Da khâu tay', 'Balat na tinahi sa kamay'),
  'Sapphire waves': ('Sóng sapphire', 'Mga alon na sapphire'),
  'Cute / Pastel': ('Dễ thương / Pastel', 'Cute / Pastel'),
  'Nature / Warm': ('Thiên nhiên / Ấm áp', 'Kalikasan / Mainit na tono'),
  'Luxury / Premium': ('Sang trọng / Cao cấp', 'Maluho / Premium'),
  'Premium': ('Cao cấp', 'Premium'),
  'Bright / Creative': ('Tươi sáng / Sáng tạo', 'Makulay / Malikhain'),
  'Shop': ('Cửa hàng', 'Tindahan'),
  'Pastel': ('Pastel', 'Pastel'),
  'Pastel pink': ('Hồng pastel', 'Pastel na pink'),
  'Flower garden': ('Vườn hoa', 'Hardin ng mga bulaklak'),
  'Shop cards': ('Thẻ cửa hàng', 'Mga card ng tindahan'),
  'Cherry scalloped frame': (
    'Khung anh đào viền lượn',
    'Frame na cherry na may alon-along gilid'
  ),
  'Sticker notebook': ('Sổ nhãn dán', 'Kuwaderno ng mga sticker'),
  'Candy window': ('Cửa sổ kẹo', 'Bintana ng kendi'),
  'Heart letter': ('Thư trái tim', 'Liham na puso'),
  'Marshmallow steps': ('Bậc thang kẹo mềm', 'Mga baitang na marshmallow'),
  'Pink notebook': ('Sổ tay hồng', 'Pink na kuwaderno'),
  'Thin ribbons': ('Ruy băng mảnh', 'Mga manipis na laso'),
  'Pastel picnic grid': ('Ô caro picnic pastel', 'Pastel na picnic grid'),
  'Color pair friends': ('Đôi bạn sắc màu', 'Magkaibigang pares ng kulay'),
  'Torn edge letter': ('Thư viền xé', 'Liham na may punit na gilid'),
  'Bow gift card': ('Thẻ quà tặng thắt nơ', 'Gift card na may laso'),
  'Bakery ticket': ('Vé tiệm bánh', 'Tiket ng panaderya'),
  'Cotton cloud mirror': ('Gương mây bông', 'Salaming ulap na bulak'),
  'Sweet postcard': ('Bưu thiếp ngọt ngào', 'Matamis na postcard'),
  'Doll gallery': ('Phòng tranh búp bê', 'Gallery ng mga manika'),
  'Candy poster': ('Áp phích kẹo', 'Poster ng kendi'),
  'Heart seal': ('Dấu trái tim', 'Selyong puso'),
  'Flower petal garden': ('Vườn cánh hoa', 'Hardin ng mga talulot'),
  'Sugar gem arch': ('Vòm đá quý kẹo', 'Arko ng sugar gem'),
  'Gift card rails': ('Khung thẻ quà tặng', 'Mga guhit ng gift card'),
  'Olive garden': ('Vườn ô liu', 'Hardin ng olibo'),
  'Greenhouse': ('Nhà kính', 'Greenhouse'),
  'Fiber paper': ('Giấy sợi', 'Papel na may hibla'),
  'Morning garden picture': (
    'Tranh vườn buổi sáng',
    'Larawan ng hardin sa umaga'
  ),
  'Clay pot card': ('Thẻ hình chậu đất', 'Card na may palayok'),
  'Leaf gallery': ('Phòng tranh lá', 'Gallery ng mga dahon'),
  'Craft journal': ('Nhật ký thủ công', 'Craft journal'),
  'Wooden desk colors': ('Sắc bàn gỗ', 'Mga kulay ng mesang kahoy'),
  'Pressed leaf notebook': ('Sổ lá ép', 'Kuwaderno ng pinatuyong dahon'),
  'Leaf collage': ('Ghép lá', 'Collage ng mga dahon'),
  'Grass stem rails': ('Khung thân cỏ', 'Mga guhit na tangkay ng damo'),
  'Garden basket scallops': (
    'Giỏ vườn viền lượn sóng',
    'Basket sa hardin na may alon-along gilid'
  ),
  'Layered wooden steps': (
    'Bậc gỗ nhiều tầng',
    'Patong-patong na baitang na kahoy'
  ),
  'Garden veranda arch': ('Vòm hiên vườn', 'Arko ng beranda sa hardin'),
  'Linen window': ('Cửa sổ vải lanh', 'Bintanang linen'),
  'Flower shelf grid': ('Lưới kệ hoa', 'Grid ng istante ng bulaklak'),
  'Forest poster': ('Áp phích rừng', 'Poster ng kagubatan'),
  'Leaf seal': ('Dấu lá', 'Selyong dahon'),
  'Wreath ribbon': ('Ruy băng vòng hoa', 'Lasong korona ng bulaklak'),
  'Herbal tea ticket': ('Vé trà thảo mộc', 'Tiket ng herbal na tsaa'),
  'Gold seal': ('Dấu vàng', 'Gintong selyo'),
  'Silver signature card': ('Thẻ chữ ký bạc', 'Pilak na signature card'),
  'Monochrome gallery': ('Phòng tranh đơn sắc', 'Gallery na monochrome'),
  'Emerald room picture': (
    'Tranh phòng ngọc lục bảo',
    'Larawan ng kuwartong esmeralda'
  ),
  'Gold editorial': ('Tạp chí vàng', 'Gintong editorial'),
  'Jewel box grid': ('Lưới hộp trang sức', 'Grid ng kahon ng alahas'),
  'Velvet steps': ('Bậc nhung', 'Mga baitang na velvet'),
  'Black studio poster': ('Áp phích studio đen', 'Itim na studio poster'),
  'Wine color pair': ('Cặp màu rượu vang', 'Pares ng kulay-alak'),
  'Ink collage': ('Ghép mực', 'Collage ng tinta'),
  'Monogram rails': ('Khung chữ lồng', 'Mga guhit na monogram'),
  'Champagne ribbons': ('Ruy băng champagne', 'Mga lasong champagne'),
  'Pearl scallops': ('Viền lượn sóng ngọc trai', 'Gilid na alon-alon at may perlas'),
  'Torn marble paper': ('Giấy cẩm thạch xé', 'Punit na papel na marmol'),
  'Brass arch': ('Vòm đồng thau', 'Arkong tanso'),
  'Jewelry window': ('Cửa sổ trang sức', 'Bintana ng alahas'),
  'Premium album mirror': ('Gương album cao cấp', 'Salaming premium album'),
  'Premium notebook': ('Sổ tay cao cấp', 'Premium na kuwaderno'),
  'Onyx night garden': ('Vườn đêm mã não', 'Hardin ng gabing onyx'),
  'Platinum ticket': ('Vé bạch kim', 'Tiket na platinum'),
  'Yellow pop poster': ('Áp phích pop vàng', 'Dilaw na pop poster'),
  'Color block window': ('Cửa sổ khối màu', 'Bintanang color block'),
  'Retro ticket': ('Vé hoài cổ', 'Retro na tiket'),
  'Sunday pop colors': ('Sắc pop Chủ nhật', 'Mga kulay na Sunday pop'),
  'Vivid typography': ('Chữ sắc màu', 'Matingkad na typography'),
  'Stacked poster steps': (
    'Bậc áp phích xếp lớp',
    'Patong-patong na baitang ng poster'
  ),
  'Yellow studio rails': ('Khung studio vàng', 'Mga dilaw na guhit ng studio'),
  'Marker notebook': ('Sổ bút dạ', 'Kuwaderno ng marker'),
  'Playful color collage': ('Ghép màu vui nhộn', 'Masayang collage ng kulay'),
  'Blue featured image': ('Ảnh nổi bật xanh', 'Asul na featured image'),
  'Torn paper ink frame': (
    'Giấy xé viền mực',
    'Punit na papel na may frame na tinta'
  ),
  'Comic window': ('Cửa sổ truyện tranh', 'Bintanang komiks'),
  'Neon mirror': ('Gương neon', 'Salaming neon'),
  'Playful color arch': ('Vòm màu vui nhộn', 'Masayang arko ng kulay'),
  'Vivid color gallery': (
    'Phòng tranh màu rực rỡ',
    'Gallery ng matitingkad na kulay'
  ),
  'Modern scalloped edge': ('Viền lượn hiện đại', 'Modernong alon-along gilid'),
  'Orange seal': ('Dấu cam', 'Kahel na selyo'),
  'Pop ring garden': ('Vườn vòng pop', 'Hardin ng pop ring'),
  'Color patch ribbon': ('Ruy băng mảng màu', 'Lasong tagpi-tagping kulay'),
  'Contrast color card': (
    'Thẻ màu tương phản',
    'Card na magkasalungat ang kulay'
  ),
  'Drag the image to position your logo in the circle': (
    'Kéo ảnh để đặt logo trong vòng tròn',
    'I-drag ang larawan para iposisyon ang logo sa bilog'
  ),
  'Adjust logo': ('Điều chỉnh logo', 'Ayusin ang logo'),
  'Drag to reposition. Pinch or use the slider to zoom.': (
    'Kéo để đổi vị trí. Dùng hai ngón tay hoặc thanh trượt để thu phóng.',
    'I-drag para ilipat. I-pinch ang larawan o gamitin ang slider para mag-zoom.'
  ),
  'Zoom {scale}×': ('Thu phóng {scale}×', 'Zoom {scale}×'),
  'Center': ('Căn giữa', 'Igitna'),
  'Reset': ('Đặt lại', 'I-reset'),
  'Saving…': ('Đang lưu…', 'Sine-save…'),
  'Use this logo': ('Dùng logo này', 'Gamitin ang logo na ito'),
  'Choose a logo': ('Chọn logo', 'Pumili ng logo'),
  'Search app or country': (
    'Tìm ứng dụng hoặc quốc gia',
    'Maghanap ng app o bansa'
  ),
  'No matching logos': ('Không có logo phù hợp', 'Walang katugmang logo'),
  // App-owned rows of the logo picker; brand names are never translated.
  'Auto-detect from link': ('Tự nhận theo liên kết', 'Auto-detect mula sa link'),
  'Link': ('Liên kết', 'Link'),
  'Website': ('Trang web', 'Website'),
  'Phone': ('Điện thoại', 'Telepono'),
  'Page preview. Scroll to see more.': (
    'Xem trước trang. Cuộn để xem thêm.',
    'Preview ng pahina. Mag-scroll para makakita pa.'
  ),
  'Removed “{label}” from the draft.': (
    'Đã xóa “{label}” khỏi bản nháp.',
    'Inalis ang “{label}” sa draft.'
  ),
  "{count}/{limit} links shown • Hidden links also count toward your plan's limit.":
      (
    '{count}/{limit} liên kết đang hiện • Liên kết ẩn cũng được tính vào giới hạn của gói.',
    '{count}/{limit} link ang nakikita • Kasama sa limit ng plan ang mga nakatagong link.'
  ),
  "{count}/{limit} links shown. Hidden links also count toward your plan's limit.":
      (
    '{count}/{limit} liên kết đang hiện. Liên kết ẩn cũng được tính vào giới hạn của gói.',
    '{count}/{limit} link ang nakikita. Kasama sa limit ng plan ang mga nakatagong link.'
  ),
  'All your links are kept. Your plan shows up to {limit} links: hide the extra ones before you publish again. Your live website stays as it is.':
      (
    'Tất cả liên kết vẫn được giữ. Gói của bạn hiển thị tối đa {limit} liên kết: hãy ẩn bớt trước khi xuất bản lại. Trang web đang hoạt động không thay đổi.',
    'Nandito pa ang lahat ng link mo. Hanggang {limit} link lang ang maipapakita sa plan mo: itago ang sobra bago mag-publish ulit. Walang nagbago sa live na website.'
  ),
  'Reorder {label}': (
    'Đổi thứ tự {label}',
    'Ayusin ang pagkakasunod ng {label}'
  ),
  'Show link {label}': ('Hiện liên kết {label}', 'Ipakita ang link na {label}'),
  'This theme needs a paid plan': (
    'Giao diện này cần gói trả phí',
    'Kailangan ng paid plan para sa theme na ito'
  ),
  'Preview this theme. Subscribe to Starter, Pro or Business to apply it.': (
    'Xem trước giao diện này. Đăng ký Starter, Pro hoặc Business để áp dụng.',
    'I-preview ang theme na ito. Mag-subscribe sa Starter, Pro o Business para mailapat ito.'
  ),
  'Check my plan again': ('Kiểm tra lại gói', 'I-check ulit ang plan'),
  'View plans': ('Xem các gói', 'Tingnan ang mga plan'),
  '{name} · {count} themes': (
    '{name} · {count} giao diện',
    '{name} · {count} theme'
  ),
  'Tap a theme to preview it with your store.': (
    'Nhấn vào giao diện để xem thử với cửa hàng của bạn.',
    'I-tap ang theme para ma-preview sa tindahan mo.'
  ),
  '{theme} is kept · Using Minimal until you subscribe.': (
    '{theme} vẫn được giữ · Dùng Tối giản cho đến khi bạn đăng ký gói.',
    'Naka-save pa ang {theme} · Minimalist muna hanggang mag-subscribe ka.'
  ),
  'Currently using {theme}': (
    'Đang dùng {theme}',
    'Kasalukuyang ginagamit ang {theme}'
  ),
  'Preview before applying': ('Xem trước khi áp dụng', 'I-preview bago ilapat'),
  // Review-step footer buttons; the screen title already names the website.
  'Update': ('Cập nhật', 'I-update'),
  'Publish': ('Xuất bản', 'I-publish'),
  // The website's Store link page (editor tabs beside a live preview).
  'Links ({count})': ('Liên kết ({count})', 'Mga link ({count})'),
  'Theme and decoration': (
    'Giao diện và trang trí',
    'Theme at dekorasyon'
  ),
  'Edit your store link': (
    'Chỉnh sửa Link cửa hàng',
    'I-edit ang Store link mo'
  ),
  "Drag to reorder. Links that are off don't show on your store page.": (
    'Kéo để sắp xếp. Liên kết đã tắt sẽ không hiện trên trang cửa hàng.',
    'I-drag para ayusin ang pagkakasunod. Hindi lalabas sa store page ang mga link na naka-off.'
  ),
  'Store page preview on a phone': (
    'Xem trước trang cửa hàng trên điện thoại',
    'Preview ng store page sa phone'
  ),
  'Publish changes': ('Xuất bản thay đổi', 'I-publish ang mga pagbabago'),
  // The website's plans page header ("Account / Plans").
  'Plans': ('Gói', 'Mga plan'),
};
