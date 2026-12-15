// Japanese app copy, keyed by the English source message (see
// `postDeeUiTranslations` in postdee_text.dart for the master list).
// First translated 2026-11-29; edit entries in place. Keep every
// {placeholder} exactly as in the English key.
import 'postdee_copy_background_send.dart';
import 'postdee_copy_business_credits.dart';
import 'postdee_copy_catalog_gaps.dart';
import 'postdee_copy_clip_file_gone.dart';
import 'postdee_copy_facebook_page.dart';
import 'postdee_copy_tiktok_agreement_at_review.dart';
import 'postdee_copy_clip_gallery.dart';
import 'postdee_copy_cloud_clip.dart';
import 'postdee_copy_draft_account_set.dart';
import 'postdee_copy_extra_set_lowering.dart';
import 'postdee_copy_free_welcome.dart';
import 'postdee_copy_japan_seller.dart';
import 'postdee_copy_payment_pending.dart';
import 'postdee_copy_plan_cards.dart';
import 'postdee_copy_plan_sales.dart';
import 'postdee_copy_post_stats.dart';
import 'postdee_copy_support_media.dart';
import 'postdee_copy_threads.dart';
import 'postdee_copy_instagram_pro_account.dart';
import 'postdee_copy_instagram_sign_in.dart';
import 'postdee_copy_youtube_channel.dart';
import 'postdee_copy_connect_other_account.dart';
import 'postdee_copy_profile_photo.dart';
import 'postdee_copy_connect_again.dart';
import 'postdee_copy_clip_group_retime.dart';

const japaneseUiTranslations = <String, String>{
  ...profilePhotoJapaneseUiTranslations,
  ...connectAgainJapaneseUiTranslations,
  ...clipGroupRetimeJapaneseUiTranslations,
  ...catalogGapJapaneseTranslations,
  ...facebookPageJapaneseUiTranslations,
  ...youTubeChannelJapaneseUiTranslations,
  ...instagramSignInJapaneseUiTranslations,
  ...instagramProAccountJapaneseUiTranslations,
  ...connectOtherAccountJapaneseUiTranslations,
  ...cloudClipJapaneseUiTranslations,
  ...clipGalleryJapaneseUiTranslations,
  ...postStatsJapaneseTranslations,
  ...draftAccountSetJapaneseTranslations,
  ...threadsJapaneseUiTranslations,
  ...supportMediaJapaneseUiTranslations,
  ...japanSellerJapaneseTranslations,
  ...planSalesJapaneseUiTranslations,
  ...planCardsJapaneseUiTranslations,
  ...freeWelcomeJapaneseUiTranslations,
  ...businessCreditsJapaneseUiTranslations,
  ...extraSetLoweringJapaneseUiTranslations,
  ...paymentPendingJapaneseUiTranslations,
  ...backgroundSendJapaneseUiTranslations,
  ...clipFileGoneJapaneseUiTranslations,
  ...tikTokAgreementAtReviewJapaneseUiTranslations,
  'Sign out?':
      'ログアウトしますか？',
  'You\'ll need to sign in again to use PostDee on this phone.':
      'このスマートフォンでPostDeeを使うには、もう一度ログインする必要があります。',
  'Save settings':
      '設定を保存',
  'Getting started':
      'はじめに',
  'Choose the video you want to post.':
      '投稿したい動画を選びます。',
  'Select the channels you want to post to.':
      '投稿先のチャンネルを選びます。',
  'Post now or schedule your post in the calendar.':
      '今すぐ投稿するか、カレンダーで予約します。',
  'Frequently asked questions':
      'よくある質問',
  'Can I schedule posts?':
      '投稿を予約できますか？',
  'Yes, on a paid plan: Starter up to 10 days ahead, Pro up to 15 days and Business up to 30 days. Basic cannot schedule.':
      '有料プランなら可能です。Starterは10日先まで、Proは15日先まで、Businessは30日先まで予約できます。Basicでは予約できません。',
  'Why can\'t I watch an older post\'s video in the app?':
      '過去の投稿の動画をアプリで見られないのはなぜですか？',
  'Contact the team':
      'チームに問い合わせ',
  'Or email {email}':
      'または{email}にメール',
  'PostDee protects your account and data.':
      'PostDeeはあなたのアカウントとデータを保護します。',
  'If you notice suspicious activity, contact {email}.':
      '不審なアクティビティに気づいた場合は、{email}までご連絡ください。',
  'Profile photo uploads are not available yet.':
      'プロフィール写真のアップロードはまだご利用いただけません。',
  'Email not connected':
      'メール未連携',
  'No email':
      'メールなし',
  'Verified':
      '認証済み',
  'Change profile photo':
      'プロフィール写真を変更',
  'e.g. Mina':
      '例：さくら',
  'e.g. Mina Shop':
      '例：さくらショップ',
  'Enter a display name':
      '表示名を入力',
  'Saved on this device only':
      'この端末にのみ保存されます',
  'Other devices still show the old name.':
      '他の端末では古い名前が表示されたままです。',
  'Choose your app store':
      'アプリストアを選択',
  'Choose where you paid, even if you now use a different kind of phone.':
      '現在は別の種類のスマートフォンを使っている場合でも、支払いをした場所を選んでください。',
  'Could not open subscription management. Open it from the App Store or Google Play.':
      'サブスクリプション管理を開けませんでした。App StoreまたはGoogle Playから開いてください。',
  'Could not open subscription management. Open it from your App Store settings.':
      'サブスクリプション管理を開けませんでした。App Storeの設定から開いてください。',
  'Profile saved':
      'プロフィールを保存しました',
  'Could not complete this action. Please try again.':
      'この操作を完了できませんでした。もう一度お試しください。',
  'Email verified':
      'メールアドレスを認証しました',
  'Your email is not verified yet. Open the link in your email first.':
      'メールアドレスはまだ認証されていません。先にメール内のリンクを開いてください。',
  'Verification link sent. Check your inbox and spam folder.':
      '認証リンクを送信しました。受信トレイと迷惑メールフォルダを確認してください。',
  'Not signed in':
      '未ログイン',
  'Loading channels...':
      'チャンネルを読み込み中...',
  'Could not load channels':
      'チャンネルを読み込めませんでした',
  'Account and profile':
      'アカウントとプロフィール',
  'My account':
      'マイアカウント',
  'Send verification email':
      '認証メールを送信',
  'Could not load':
      '読み込めませんでした',
  'Not verified':
      '未認証',
  'Channels and tools':
      'チャンネルとツール',
  'My plan':
      'マイプラン',
  'Loading plan...':
      'プランを読み込み中...',
  'Could not load plan':
      'プランを読み込めませんでした',
  'View all plans':
      'すべてのプランを見る',
  'Settings and help':
      '設定とヘルプ',
  'Privacy policy':
      'プライバシーポリシー',
  'Terms of service':
      '利用規約',
  'Confirm your age':
      '年齢の確認',
  'PostDee is only for people who have reached the age of majority where they live and are at least 18 (20 in Thailand).':
      'PostDeeは、お住まいの地域で成年に達し、かつ18歳以上（タイでは20歳以上）の方のみご利用いただけます。',
  'We do not ask for your date of birth. We only record when you confirmed.':
      '生年月日はお伺いしません。確認した日時のみを記録します。',
  'I confirm I meet the age requirement':
      '年齢要件を満たしていることを確認します',
  'I\'m not old enough yet':
      'まだ年齢要件を満たしていません',
  'You can\'t use PostDee yet':
      'まだPostDeeをご利用いただけません',
  'Sorry, you can\'t use PostDee yet. You will be signed out. To have your account deleted, contact postdee.support@gmail.com.':
      '申し訳ありませんが、まだPostDeeをご利用いただけません。ログアウトします。アカウントの削除をご希望の場合は、postdee.support@gmail.comまでご連絡ください。',
  '1 post credit = 1 post to 1 channel':
      '1投稿クレジット = 1チャンネルへの1投稿',
  'Purchased credits do not expire · Monthly credits are used first':
      '購入クレジットに有効期限はありません · 月間クレジットから先に使われます',
  'Verify your phone to get {count} free post credits per month':
      '電話番号を認証すると、毎月{count}投稿クレジットを無料でもらえます',
  'Monthly post credits left: {remaining} of {total}':
      '今月の残り投稿クレジット：{remaining}/{total}',
  'Purchased: {posts} post · {ai} AI':
      '購入済み：投稿{posts} · AI {ai}',
  'Your credits are kept. You can use them with Starter or Pro.':
      'クレジットは保持されます。StarterまたはProで使えます。',
  'This cannot be undone. Your PostDee account data is permanently deleted, scheduled posts are canceled and connected channels are disconnected. Drafts and files on this device (and device backups) may remain; delete drafts yourself or clear the app data.':
      'この操作は取り消せません。PostDeeアカウントのデータは完全に削除され、予約投稿はキャンセルされ、連携済みのチャンネルは連携が解除されます。この端末上の下書きやファイル（および端末のバックアップ）は残る場合があります。下書きはご自身で削除するか、アプリのデータを消去してください。',
  'You have purchased credits left: {posts} post credits · {ai} AI credits. These credits cannot be used after account deletion. Review them before confirming.':
      '購入クレジットが残っています：投稿クレジット{posts} · AIクレジット{ai}。アカウントを削除すると、これらのクレジットは使えなくなります。確定する前にご確認ください。',
  'Any purchased credits remaining cannot be used after account deletion. Check your balance before confirming.':
      '残っている購入クレジットは、アカウントを削除すると使えなくなります。確定する前に残高をご確認ください。',
  'Deleting your PostDee account does not cancel Business subscriptions or extra accounts purchased through the App Store or Google Play. To stop renewal, cancel them in the app store before deleting your account.':
      'PostDeeアカウントを削除しても、App StoreまたはGoogle Playで購入したBusinessのサブスクリプションや追加アカウントは解約されません。自動更新を止めるには、アカウントを削除する前にアプリストアで解約してください。',
  'Deleting your PostDee account does not cancel Starter/Pro subscriptions or extra accounts purchased through the App Store or Google Play. To stop renewal, cancel them in the app store before deleting your account.':
      'PostDeeアカウントを削除しても、App StoreまたはGoogle Playで購入したStarter/Proのサブスクリプションや追加アカウントは解約されません。自動更新を止めるには、アカウントを削除する前にアプリストアで解約してください。',
  'Deleting your PostDee account does not cancel Business subscriptions or extra accounts purchased through the App Store or another app store. To stop renewal, cancel them in the app store before deleting your account.':
      'PostDeeアカウントを削除しても、App Storeまたは他のアプリストアで購入したBusinessのサブスクリプションや追加アカウントは解約されません。自動更新を止めるには、アカウントを削除する前にアプリストアで解約してください。',
  'Deleting your PostDee account does not cancel Starter/Pro subscriptions or extra accounts purchased through the App Store or another app store. To stop renewal, cancel them in the app store before deleting your account.':
      'PostDeeアカウントを削除しても、App Storeまたは他のアプリストアで購入したStarter/Proのサブスクリプションや追加アカウントは解約されません。自動更新を止めるには、アカウントを削除する前にアプリストアで解約してください。',
  'Delete account permanently':
      'アカウントを完全に削除',
  'Delete account':
      'アカウントを削除',
  'Choose posting time':
      '投稿時間を選択',
  '24-hour format · Local device time':
      '24時間表記 · 端末の現地時間',
  'Hours':
      '時',
  'Minutes':
      '分',
  'Selected time':
      '選択した時間',
  'Use {time}':
      '{time}に設定',
  'Continue in TikTok':
      'TikTokで続ける',
  'Your video is in TikTok as a draft. Nobody can see it yet. Open the TikTok app with your connected account, go to Inbox, and tap the notification to review, edit and post it yourself.':
      '動画はTikTokの下書きに入っています。まだ誰にも公開されていません。連携済みのアカウントでTikTokアプリを開き、受信トレイで通知をタップして、内容を確認・編集してからご自身で投稿してください。',
  'Finish posting in TikTok':
      'TikTokで投稿を完了',
  'Opening TikTok...':
      'TikTokを開いています...',
  'Open TikTok':
      'TikTokを開く',
  'Could not open TikTok. Open the TikTok app yourself and check Inbox.':
      'TikTokを開けませんでした。TikTokアプリをご自身で開き、受信トレイを確認してください。',
  'Copy caption':
      'キャプションをコピー',
  'Caption copied':
      'キャプションをコピーしました',
  'The TikTok draft may not include your caption. Copy it, then paste it when you post in TikTok.':
      'TikTokの下書きにはキャプションが入らない場合があります。コピーして、TikTokで投稿するときに貼り付けてください。',
  'Could not copy. Press and hold the caption on the post page to copy it yourself.':
      'コピーできませんでした。投稿ページのキャプションを長押ししてご自身でコピーしてください。',
  'Posts to every channel, including {platforms}':
      'すべてのチャンネルに投稿できます（{platforms}を含む）',
  'Post stats: views, likes, comments and shares':
      '投稿の統計：再生数・いいね・コメント・シェア',
  'Store link themes: 3D, Cartoon and Premium':
      'ストアリンクのテーマ：3D・カートゥーン・プレミアム',
  'You have reached the daily message limit. Wait for the team to reply.':
      '1日のメッセージ上限に達しました。チームからの返信をお待ちください。',
  'Could not load the chat. Please try again.':
      'チャットを読み込めませんでした。もう一度お試しください。',
  'Could not send the message. Tap it to retry.':
      'メッセージを送信できませんでした。タップして再送信してください。',
  'Could not send your request to the team. Please try again.':
      'チームにリクエストを送信できませんでした。もう一度お試しください。',
  'Send':
      '送信',
  '{price}/month':
      '{price}/月',
  'Subscribed to {plan}':
      '{plan}に登録しました',
  '{plan} plan access has been restored.':
      '{plan}プランの利用を復元しました。',
  'Purchased credits left: {posts} post · {ai} AI':
      '購入クレジットの残り：投稿{posts} · AI {ai}',
  'Small':
      '小',
  'Medium':
      '中',
  'Large':
      '大',
  'Subscribe {price}':
      '{price}で登録する',
  'The app store has a temporary problem. Please try again later.':
      'アプリストアで一時的な問題が発生しています。しばらくしてからもう一度お試しください。',
  'Could not connect to the app store. Check your internet connection and try again.':
      'アプリストアに接続できませんでした。インターネット接続を確認して、もう一度お試しください。',
  'Your last payment is still pending. Do not buy again. Check your purchase again.':
      '前回のお支払いはまだ保留中です。再度購入しないでください。購入状況をもう一度確認してください。',
  'This plan is unavailable for purchase. Please try again later.':
      'このプランは現在購入できません。しばらくしてからもう一度お試しください。',
  'Purchases are not allowed for this account or device. Check your app store settings.':
      'このアカウントまたは端末では購入が許可されていません。アプリストアの設定を確認してください。',
  'You already have this subscription. Restore your purchases.':
      'このサブスクリプションはすでに登録済みです。購入を復元してください。',
  'Could not complete the purchase. Please try again later.':
      '購入を完了できませんでした。しばらくしてからもう一度お試しください。',
  'Purchases are not ready. Please try again later.':
      '購入の準備ができていません。しばらくしてからもう一度お試しください。',
  'Business subscriptions are unavailable for purchase. Please try again later.':
      'Businessのサブスクリプションは現在購入できません。しばらくしてからもう一度お試しください。',
  'Could not load the Business price. Please try again.':
      'Businessの価格を読み込めませんでした。もう一度お試しください。',
  'Restore purchases is not ready. Please try again later.':
      '購入の復元の準備ができていません。しばらくしてからもう一度お試しください。',
  'App store purchases are unavailable on this device. Check your app store settings.':
      'この端末ではアプリストアでの購入をご利用いただけません。アプリストアの設定を確認してください。',
  'Your plan is not confirmed yet. Do not buy again. Check your purchase again.':
      'プランはまだ確定していません。再度購入しないでください。購入状況をもう一度確認してください。',
  'Could not verify the purchase receipt. Restore purchases or try again later.':
      '購入レシートを確認できませんでした。購入を復元するか、しばらくしてからもう一度お試しください。',
  'Please sign in again before purchasing a plan.':
      'プランを購入する前に、もう一度ログインしてください。',
  'Could not start payment. Please try again.':
      '支払いを開始できませんでした。もう一度お試しください。',
  'Store subscriptions are available on Android and iPhone only.':
      'ストアでのサブスクリプションはAndroidとiPhoneでのみご利用いただけます。',
  'Restore purchases or check your current subscription in the app store you used before subscribing to Business.':
      'Businessに登録する前に、購入を復元するか、以前使ったアプリストアで現在のサブスクリプションを確認してください。',
  'To move to a lower plan, change or cancel your current subscription in the app store first.':
      '下位のプランに変更するには、先にアプリストアで現在のサブスクリプションを変更または解約してください。',
  'Reload Business price':
      'Businessの価格を再読み込み',
  'Could not load your current plan. Try again before subscribing, or restore your previous purchase.':
      '現在のプランを読み込めませんでした。登録する前にもう一度お試しいただくか、以前の購入を復元してください。',
  'The signed-in account has changed. Please reopen the plans page.':
      'ログイン中のアカウントが変わりました。プランのページを開き直してください。',
  'Your last purchase is not finished yet. Do not buy again. Tap "Check purchase again".':
      '前回の購入はまだ完了していません。再度購入しないでください。「購入をもう一度確認」をタップしてください。',
  'OK':
      'OK',
  'Got it':
      '了解',
  'Purchase help':
      '購入に関するヘルプ',
  'Do not buy again while your previous purchase is awaiting confirmation. You can close this page and check the credit pack purchase again later.\n\nIf you have paid but your credits have not arrived, contact postdee.support@gmail.com with your order number or proof of purchase from Google Play / App Store and the PostDee account email used for the purchase. Do not send your password.':
      '前回の購入が確認待ちの間は、再度購入しないでください。このページを閉じて、後でクレジットパックの購入をもう一度確認できます。\n\nお支払い済みなのにクレジットが届かない場合は、Google Play / App Storeの注文番号または購入証明と、購入に使ったPostDeeアカウントのメールアドレスを添えて、postdee.support@gmail.comまでご連絡ください。パスワードは送らないでください。',
  'Do not buy again while your previous purchase is awaiting confirmation. You can close this page and check the credit pack purchase again later.\n\nIf you have paid but your credits have not arrived, contact postdee.support@gmail.com with your order number or proof of purchase from the App Store and the PostDee account email used for the purchase. Do not send your password.':
      '前回の購入が確認待ちの間は、再度購入しないでください。このページを閉じて、後でクレジットパックの購入をもう一度確認できます。\n\nお支払い済みなのにクレジットが届かない場合は、App Storeの注文番号または購入証明と、購入に使ったPostDeeアカウントのメールアドレスを添えて、postdee.support@gmail.comまでご連絡ください。パスワードは送らないでください。',
  'Your previous purchase is awaiting confirmation. Check it again without buying again.':
      '前回の購入は確認待ちです。再度購入せずに、もう一度確認してください。',
  'The result of your last purchase is not known yet. Do not buy again. Check your purchase again.':
      '前回の購入結果はまだわかりません。再度購入しないでください。購入状況をもう一度確認してください。',
  'The app store has processed your purchase, but PostDee has not confirmed your plan yet. Do not buy again. Check your purchase again.':
      'アプリストアでの購入処理は完了しましたが、PostDeeでプランがまだ確定していません。再度購入しないでください。購入状況をもう一度確認してください。',
  'Your store has not confirmed the purchase result yet. Check your previous purchase before buying again.':
      'ストアで購入結果がまだ確定していません。再度購入する前に、前回の購入を確認してください。',
  'Credit pack purchase canceled':
      'クレジットパックの購入をキャンセルしました',
  'Payment has not started. Reload the credit pack and try again.':
      '支払いは開始されていません。クレジットパックを再読み込みして、もう一度お試しください。',
  'There is no purchase awaiting confirmation.':
      '確認待ちの購入はありません。',
  'Plans cannot be bought in the app right now. Please try again later.':
      '現在アプリ内でプランを購入できません。しばらくしてからもう一度お試しください。',
  'Purchases cannot be restored right now. Please try again later.':
      '現在購入を復元できません。しばらくしてからもう一度お試しください。',
  'We found your purchase but could not turn on your plan. Please contact PostDee support.':
      '購入は見つかりましたが、プランを有効にできませんでした。PostDeeサポートにお問い合わせください。',
  'Could not check your subscription. Please try again.':
      'サブスクリプションを確認できませんでした。もう一度お試しください。',
  'No purchase to restore was found.':
      '復元できる購入が見つかりませんでした。',
  'Your store does not support credit packs in this version.':
      'このバージョンでは、お使いのストアはクレジットパックに対応していません。',
  'Credit packs are supported on Android and iPhone only.':
      'クレジットパックはAndroidとiPhoneでのみご利用いただけます。',
  'Credit packs are not available for this account. Please check your plan again.':
      'このアカウントではクレジットパックをご利用いただけません。プランをもう一度確認してください。',
  'Could not load the credit pack from your store. Please try again.':
      'ストアからクレジットパックを読み込めませんでした。もう一度お試しください。',
  'Credit purchases are unavailable. Please reload the credit pack.':
      'クレジットを購入できません。クレジットパックを再読み込みしてください。',
  'This purchase was refunded or canceled, so no credits were added.':
      'この購入は返金またはキャンセルされたため、クレジットは追加されませんでした。',
  'This date has passed. Choose today or a later date.':
      'この日付は過ぎています。今日以降の日付を選んでください。',
  'Could not reschedule. Please try again.':
      '予約を変更できませんでした。もう一度お試しください。',
  'Rescheduled to {date} {time}':
      '{date} {time}に予約を変更しました',
  'This post is no longer listed. It may have been canceled or removed.':
      'この投稿は一覧にありません。キャンセルまたは削除された可能性があります。',
  'This post has started sending and cannot be canceled. Check its latest status.':
      'この投稿は送信が始まっているため、キャンセルできません。最新のステータスを確認してください。',
  'This post is still scheduled. Cancellation is not confirmed.':
      'この投稿はまだ予約済みです。キャンセルは確定していません。',
  'Post canceled':
      '投稿をキャンセルしました',
  'Not updated yet':
      'まだ更新されていません',
  'Last updated {time}':
      '最終更新：{time}',
  'Post calendar':
      '投稿カレンダー',
  'Create post for {date}':
      '{date}の投稿を作成',
  'Previous week':
      '前の週',
  'Next week':
      '次の週',
  'This week':
      '今週',
  'Selected week':
      '選択した週',
  'This month':
      '今月',
  'Selected month':
      '選択した月',
  'Needs review':
      '要確認',
  'All':
      'すべて',
  'Loading post calendar...':
      '投稿カレンダーを読み込み中...',
  'Could not update. Showing previous data.\n{error}':
      '更新できませんでした。以前のデータを表示しています。\n{error}',
  'Loading posts for this period...':
      'この期間の投稿を読み込み中...',
  'Could not load posts for this period. Please try again.':
      'この期間の投稿を読み込めませんでした。もう一度お試しください。',
  'Could not load posts for this period.\n{error}':
      'この期間の投稿を読み込めませんでした。\n{error}',
  'Could not update. Showing data from {time}.\n{error}':
      '更新できませんでした。{time}時点のデータを表示しています。\n{error}',
  'Next post · {date}':
      '次の投稿 · {date}',
  'Next post: {date}':
      '次の投稿: {date}',
  'No posts for this channel':
      'このチャンネルの投稿はありません',
  'Back to today':
      '今日に戻る',
  '{count} posts':
      '{count}件の投稿',
  '{count} post':
      '{count}件の投稿',
  'Could not open the post. Please retry.':
      '投稿を開けませんでした。もう一度お試しください。',
  'Checking saved drafts...':
      '保存した下書きを確認中...',
  'Could not check saved drafts':
      '保存した下書きを確認できませんでした',
  'Continue your clip group':
      'クリップグループを続ける',
  'Continue your post':
      '投稿を続ける',
  'Create your first post':
      '最初の投稿を作成しましょう',
  'Create a new post':
      '新しい投稿を作成',
  'Post your next clip':
      '次のクリップを投稿',
  'Choose a clip and post to multiple channels':
      'クリップを選んで複数のチャンネルに投稿',
  'Create first post':
      '最初の投稿を作成',
  'Saved clip group':
      '保存したクリップグループ',
  'Saved draft on this device':
      'この端末に保存した下書き',
  'Next: {step}':
      '次：{step}',
  'Review group':
      'グループを確認',
  'Could not check channels':
      'チャンネルを確認できませんでした',
  'Connect your accounts to post':
      'アカウントを連携して投稿しましょう',
  'Loading scheduled posts...':
      '予約投稿を読み込み中...',
  'Could not load scheduled posts':
      '予約投稿を読み込めませんでした',
  'Next scheduled post':
      '次の予約投稿',
  'Your post':
      'あなたの投稿',
  'Could not check your plan. Please try again.':
      'プランを確認できませんでした。もう一度お試しください。',
  'Could not load latest posts':
      '最新の投稿を読み込めませんでした',
  'Home is up to date':
      'ホームは最新の状態です',
  'Some updates failed. Retry the affected section':
      '一部の更新に失敗しました。該当するセクションを再試行してください',
  'Status unknown':
      'ステータス不明',
  'Open your store link':
      'ストアリンクを開く',
  'Verify your phone to get {count} free post credits':
      '電話番号を認証すると、{count}投稿クレジットを無料でもらえます',
  '{count} post units left':
      '残り{count}投稿クレジット',
  'Your credits are kept. Subscribe to Starter or above to use them.':
      'クレジットは保持されます。使うにはStarter以上に登録してください。',
  'Check plan again':
      'プランをもう一度確認',
  'No posts yet':
      'まだ投稿はありません',
  'Your posts will appear here':
      '投稿はここに表示されます',
  'in {count} days':
      '{count}日後',
  'in {count} day':
      '{count}日後',
  'in {count} hours':
      '{count}時間後',
  'in {count} hour':
      '{count}時間後',
  'in {count} minutes':
      '{count}分後',
  'in {count} minute':
      '{count}分後',
  'Save draft':
      '下書きを保存',
  'Could not save the draft. Please try again.':
      '下書きを保存できませんでした。もう一度お試しください。',
  'Sent as draft':
      '下書きとして送信済み',
  'Private':
      '非公開',
  'Unlisted':
      '限定公開',
  'Published':
      '公開済み',
  'Delivered':
      '投稿完了',
  'Delivered to some channels':
      '一部のチャンネルで投稿完了',
  'Sending':
      '送信中',
  'Pending':
      '保留中',
  'Queued':
      '待機中',
  'Scheduled':
      '予約済み',
  'Failed':
      '失敗',
  'Awaiting result':
      '結果待ち',
  'Scheduling requires a paid plan (Starter or higher).':
      '予約投稿には有料プラン（Starter以上）が必要です。',
  'Could not verify your plan. Try again before scheduling.':
      'プランを確認できませんでした。予約する前にもう一度お試しください。',
  'Starter: schedule up to 10 days ahead · Pro: 15 days · Business: 30 days':
      'Starter：10日先まで予約可能 · Pro：15日先まで · Business：30日先まで',
  'You can reschedule up to {days} days ahead. Choose another time.':
      '予約の変更は{days}日先までです。別の時間を選んでください。',
  'You can schedule posts up to {days} days ahead. Choose another time.':
      '投稿は{days}日先まで予約できます。別の時間を選んでください。',
  'The rescheduled time must be in the future.':
      '変更後の予約時間は未来の時間にしてください。',
  'The posting time must be in the future.':
      '投稿時間は未来の時間にしてください。',
  'Starter can schedule up to 10 days ahead, Pro up to 15 days and Business up to 30 days. Choose another time.':
      'Starterは10日先まで、Proは15日先まで、Businessは30日先まで予約できます。別の時間を選んでください。',
  'Display mode':
      '表示モード',
  'Light':
      'ライト',
  'Dark':
      'ダーク',
  'In-app sounds':
      'アプリ内のサウンド',
  'Help':
      'ヘルプ',
  'Rate PostDee':
      'PostDeeを評価',
  'Could not open Google Play. Please try again.':
      'Google Playを開けませんでした。もう一度お試しください。',
  'Security':
      'セキュリティ',
  'Privacy Policy':
      'プライバシーポリシー',
  'Terms of Service':
      '利用規約',
  'Edit profile':
      'プロフィールを編集',
  'Name':
      '名前',
  'Display name':
      '表示名',
  'Profile photo':
      'プロフィール写真',
  'Email not verified':
      'メールアドレス未認証',
  'Current plan':
      '現在のプラン',
  'Unknown plan':
      '不明なプラン',
  'Active':
      '有効',
  'Inactive':
      '無効',
  'Expired':
      '期限切れ',
  'Canceled':
      '解約済み',
  'Credit details':
      'クレジットの詳細',
  'Free':
      '無料',
  'Post credits':
      '投稿クレジット',
  'AI credits':
      'AIクレジット',
  '{count} post credits left':
      '残り{count}投稿クレジット',
  'Monthly: {remaining} of {limit} left':
      '今月：残り{remaining}/{limit}',
  'Monthly: {remaining} of {limit} left · resets {date}':
      '今月：残り{remaining}/{limit} · {date}にリセット',
  'Monthly credits reset on {date}':
      '月間クレジットは{date}にリセットされます',
  'Resets {date}':
      '{date}にリセット',
  'Purchased credits do not expire':
      '購入クレジットに有効期限はありません',
  'Monthly credits are used first':
      '月間クレジットから先に使われます',
  'Purchased: {posts} post, {ai} AI':
      '購入済み：投稿{posts}、AI {ai}',
  'You have purchased credits left: {posts} post credits and {ai} AI credits. These credits cannot be used after account deletion. Review them before confirming.':
      '購入クレジットが残っています：投稿クレジット{posts}とAIクレジット{ai}。アカウントを削除すると、これらのクレジットは使えなくなります。確定する前にご確認ください。',
  'Manage subscription':
      'サブスクリプションを管理',
  'App store on this device':
      'この端末のアプリストア',
  'Before deleting your account':
      'アカウントを削除する前に',
  'Loading plan':
      'プランを読み込み中',
  'Could not check plan':
      'プランを確認できませんでした',
  'Basic plan':
      'Basicプラン',
  'Starter plan':
      'Starterプラン',
  'Pro plan':
      'Proプラン',
  'Business plan':
      'Businessプラン',
  'Post credits not known yet':
      '投稿クレジットはまだ不明です',
  'Checking store link':
      'ストアリンクを確認中',
  'Could not check store link':
      'ストアリンクを確認できませんでした',
  'Create your store link':
      'ストアリンクを作成',
  'Not published':
      '未公開',
  'Manage':
      '管理',
  'Check store link again':
      'ストアリンクをもう一度確認',
  'Upgrade':
      'アップグレード',
  'Latest posts':
      '最新の投稿',
  'Just now':
      'たった今',
  '{count} minutes ago':
      '{count}分前',
  '{count} minute ago':
      '{count}分前',
  '{count} hours ago':
      '{count}時間前',
  '{count} hour ago':
      '{count}時間前',
  '{count} days ago':
      '{count}日前',
  '{count} day ago':
      '{count}日前',
  'Yesterday':
      '昨日',
  'Today':
      '今日',
  'Cause found · fixing':
      '原因を特定 · 修正中',
  'Fixed · monitoring':
      '修正済み · 経過観察中',
  'Investigating':
      '調査中',
  'Whole app':
      'アプリ全体',
  'Affects':
      '影響範囲',
  '{scope} · updated {time}':
      '{scope} · {time}に更新',
  'Cannot connect to PostDee':
      'PostDeeに接続できません',
  'Cannot connect to PostDee API':
      'PostDee APIに接続できません',
  'Could not load your post calendar. Please try again.':
      '投稿カレンダーを読み込めませんでした。もう一度お試しください。',
  'Could not load the post calendar':
      '投稿カレンダーを読み込めませんでした',
  'Checking plan...':
      'プランを確認中...',
  'Rescheduling...':
      '予約を変更中...',
  'Canceling...':
      'キャンセル中...',
  'Month':
      '月',
  'Week':
      '週',
  'Day':
      '日',
  'List':
      'リスト',
  'All channels':
      'すべてのチャンネル',
  'All posts':
      'すべての投稿',
  'Create post for this day':
      'この日の投稿を作成',
  'Refresh':
      '更新',
  'Previous month':
      '前の月',
  'Next month':
      '次の月',
  'No posts on this day':
      'この日の投稿はありません',
  'No scheduled posts':
      '予約投稿はありません',
  'Reschedule':
      '予約を変更',
  'Cancel post':
      '投稿をキャンセル',
  'Cancel this post?':
      'この投稿をキャンセルしますか？',
  'Keep post':
      '投稿を残す',
  'Choose a date':
      '日付を選択',
  'Choose a time':
      '時間を選択',
  'Confirm time':
      '時間を確定',
  'Hour':
      '時',
  'Minute':
      '分',
  'Chat with the team':
      'チームにチャット',
  'Loading chat':
      'チャットを読み込み中',
  'Have a problem or question? Ask here.':
      '問題や質問がありますか？こちらでお聞きください。',
  'PostDee team':
      'PostDeeチーム',
  'Dee · AI helper':
      'Dee · AIヘルパー',
  'AI answer':
      'AIの回答',
  'Not sent · tap to retry':
      '未送信 · タップして再送信',
  'Sending…':
      '送信中…',
  'Remove this message':
      'このメッセージを削除',
  'Dee is typing…':
      'Deeが入力中…',
  'Talk to the team':
      'チームと話す',
  'Chat with the team is part of the paid plans':
      'チームとのチャットは有料プランでご利用いただけます',
  'On the free plan, email the team at':
      '無料プランの方は、こちらのメールでチームにお問い合わせください',
  'Send an email':
      'メールを送る',
  'Copy email':
      'メールアドレスをコピー',
  'Email address copied':
      'メールアドレスをコピーしました',
  "Couldn't open an email app, so the address was copied.":
      'メールアプリを開けなかったため、アドレスをコピーしました。',
  'Type a message':
      'メッセージを入力',
  'Send message':
      'メッセージを送信',
  'The team has been told and will reply here. Meanwhile you can keep asking Dee.':
      'チームに通知しました。返信はここに届きます。その間もDeeに質問を続けられます。',
  'The PostDee team replies here and notifies you. Never send passwords, OTP codes or card details.':
      'PostDeeチームがここで返信し、通知でお知らせします。パスワード、OTPコード、カード情報は絶対に送らないでください。',
  'Dee, the AI helper, answers right away (AI can be wrong). Tap "Talk to the team" for a person. Never send passwords, OTP codes or card details.':
      'AIヘルパーのDeeがすぐに回答します（AIは間違えることがあります）。担当者と話すには「チームと話す」をタップしてください。パスワード、OTPコード、カード情報は絶対に送らないでください。',
  'Store info':
      'ショップ情報',
  'Customize':
      'カスタマイズ',
  'Preview':
      'プレビュー',
  'Add link':
      'リンクを追加',
  'Links on your website':
      'Webサイトのリンク',
  'Store name':
      'ショップ名',
  'Store logo':
      'ショップのロゴ',
  'Short store description':
      'ショップの短い紹介文',
  'Optional':
      '任意',
  'Collapse':
      '折りたたむ',
  'Your website address':
      'WebサイトのURL',
  'Choose your store URL':
      'ショップのURLを選択',
  'URL name':
      'URL名',
  '3–40 characters: a–z, 0–9 and hyphens':
      '3〜40文字：a〜z、0〜9、ハイフン',
  'Link options':
      'リンクのオプション',
  'Stop featuring this link':
      'このリンクのおすすめ表示をやめる',
  'Set as featured promotion':
      'おすすめのプロモーションに設定',
  'Move up':
      '上へ移動',
  'Move down':
      '下へ移動',
  'Delete link':
      'リンクを削除',
  'Choose a theme':
      'テーマを選択',
  'Full-screen preview':
      '全画面プレビュー',
  'Edit store info and URL':
      'ショップ情報とURLを編集',
  'More options':
      'その他のオプション',
  'Check website status':
      'Webサイトのステータスを確認',
  'Save and return':
      '保存して戻る',
  'Back to links':
      'リンクに戻る',
  'Please wait...':
      'お待ちください...',
  'Review and publish':
      '確認して公開',
  'Result unknown. Check website status.':
      '結果が不明です。ウェブサイトの状態を確認してください。',
  'Checking website status...':
      'ウェブサイトの状態を確認中...',
  'Could not check website status':
      'ウェブサイトの状態を確認できませんでした',
  'Customize website':
      'ウェブサイトをカスタマイズ',
  'Check status again':
      'もう一度状態を確認',
  'Edit link':
      'リンクを編集',
  'Hidden':
      '非表示',
  'Button label':
      'ボタンのラベル',
  'Leave blank to use the link\'s name':
      '空欄にするとリンクの名前を使います',
  'Link or contact':
      'リンクまたは連絡先',
  'Paste a website link, email address or phone number':
      'ウェブサイトのリンク、メールアドレス、電話番号のいずれかを貼り付けてください',
  'Category':
      'カテゴリ',
  'For example, Shop or Contact':
      '例：ショップ、お問い合わせ',
  'Logo':
      'ロゴ',
  'Button font':
      'ボタンのフォント',
  'Button text color':
      'ボタンの文字色',
  'Button background color':
      'ボタンの背景色',
  'Save link':
      'リンクを保存',
  'Send email':
      'メールを送る',
  'Call the store':
      'ショップに電話',
  'Copy link':
      'リンクをコピー',
  'Open website':
      'ウェブサイトを開く',
  'Add logo':
      'ロゴを追加',
  'Change logo':
      'ロゴを変更',
  'Remove logo':
      'ロゴを削除',
  'Remove image':
      '画像を削除',
  'For example, Mina Shop':
      '例：Mina Shop',
  'What does your store sell? What makes it special?':
      'どんな商品を販売していますか？お店の特長は何ですか？',
  'Drag to reorder, or use Move up and Move down in the menu':
      'ドラッグで並べ替えるか、メニューの「上へ移動」「下へ移動」を使います',
  'Checking how many links your plan allows...':
      'プランで使えるリンク数を確認中...',
  'Add your store\'s first link':
      'ショップの最初のリンクを追加',
  'For example, a store, product or contact link.':
      '例：ショップ、商品、連絡先のリンク。',
  'Publish to show your changes to customers.':
      '公開すると変更がお客様に表示されます。',
  'This saves to your draft only. Publish to update your live website.':
      '下書きにのみ保存されます。公開中のウェブサイトを更新するには公開してください。',
  'You have unpublished changes. Customers still see the old page.':
      '公開していない変更があります。お客様には以前のページが表示されています。',
  'Publishing a new URL name will make the old link unavailable. Share the new link with your customers.':
      '新しいURL名を公開すると、以前のリンクは使えなくなります。新しいリンクをお客様に共有してください。',
  'Customize this button, or leave these settings empty to use the theme.':
      'このボタンをカスタマイズします。空欄のままにするとテーマの設定を使います。',
  'Saving draft on this device...':
      'この端末に下書きを保存中...',
  'Could not save the draft':
      '下書きを保存できませんでした',
  'Draft saved on this device':
      'この端末に下書きを保存しました',
  'Draft not saved yet':
      '下書きはまだ保存されていません',
  'Draft saved on this device. The website has not been updated.':
      'この端末に下書きを保存しました。ウェブサイトはまだ更新されていません。',
  'You switched PostDee accounts. Please reopen Store link.':
      'PostDeeアカウントが切り替わりました。ストアリンクを開き直してください。',
  'Could not load website status. Please try again.':
      'ウェブサイトの状態を読み込めませんでした。もう一度お試しください。',
  'Website published. You can copy the link and share it with customers.':
      'ウェブサイトを公開しました。リンクをコピーしてお客様に共有できます。',
  'Website unpublished. Your draft has been kept.':
      'ウェブサイトを非公開にしました。下書きは保持されています。',
  'Unpublish this website?':
      'このウェブサイトを非公開にしますか？',
  'Unpublish':
      '非公開にする',
  'Customers will not be able to open this website until you publish it again. Your draft will be kept.':
      '再度公開するまで、お客様はこのウェブサイトを開けなくなります。下書きは保持されます。',
  'Link copied. You can paste it in a chat or social profile.':
      'リンクをコピーしました。チャットやSNSのプロフィールに貼り付けられます。',
  'Could not copy the link. Please try again.':
      'リンクをコピーできませんでした。もう一度お試しください。',
  'Could not open the website. Copy the link and open it in your browser.':
      'ウェブサイトを開けませんでした。リンクをコピーしてブラウザで開いてください。',
  'Could not open the website. Please try again.':
      'ウェブサイトを開けませんでした。もう一度お試しください。',
  'Preview before publishing':
      '公開前にプレビュー',
  'Close preview':
      'プレビューを閉じる',
  'Set your store name and URL in Store info':
      '「ショップ情報」でショップ名とURLを設定してください',
  'Enter a store name with 1–80 characters.':
      'ショップ名を1〜80文字で入力してください。',
  'Store description: 280 characters max.':
      'ショップの説明：最大280文字。',
  'Use 3–40 characters for the URL name: a–z, 0–9 and hyphens between words.':
      'URL名は3〜40文字で、a〜z、0〜9、単語間のハイフンを使ってください。',
  'Add a link and show at least one before publishing.':
      '公開する前に、リンクを追加して1つ以上表示してください。',
  'You can show up to {count} links.':
      '最大{count}件のリンクを表示できます。',
  'Your plan shows up to {count} links. Hide another link first.':
      'ご利用のプランでは最大{count}件のリンクを表示できます。先に別のリンクを非表示にしてください。',
  'Your plan shows up to {count} links. Hide the extra ones before publishing. All your links are kept.':
      'ご利用のプランでは最大{count}件のリンクを表示できます。公開前に超過分を非表示にしてください。リンクはすべて保持されます。',
  'Your plan allows up to {count} links, including hidden links. Delete an existing link or upgrade your plan to add another.':
      'ご利用のプランでは、非表示のリンクを含めて最大{count}件までです。追加するには既存のリンクを削除するか、プランをアップグレードしてください。',
  'More links are shown than your plan allows. Hide some before publishing. All your links are kept.':
      'プランで表示できる数より多くのリンクが表示されています。公開前にいくつか非表示にしてください。リンクはすべて保持されます。',
  'Check the store name, URL name and links, then try publishing again.':
      'ショップ名、URL名、リンクを確認してから、もう一度公開してください。',
  'The website appearance changed. Load the latest version before publishing.':
      'ウェブサイトのデザインが変更されました。公開前に最新版を読み込んでください。',
  'The selected image is unavailable. Please upload it again.':
      '選択した画像は使用できません。もう一度アップロードしてください。',
  'An image in your draft can\'t be used. Please choose it again.':
      '下書き内の画像が使用できません。もう一度選択してください。',
  'The image could not be found. Please upload it again.':
      '画像が見つかりませんでした。もう一度アップロードしてください。',
  'Subscribe to Starter, Pro or Business to use this theme.':
      'このテーマを使うには、Starter、Pro、Businessのいずれかに登録してください。',
  'Could not check how many links your plan allows. Please try again. You can still edit your draft.':
      'プランで使えるリンク数を確認できませんでした。もう一度お試しください。下書きは引き続き編集できます。',
  'Could not publish the website. Please try again.':
      'ウェブサイトを公開できませんでした。もう一度お試しください。',
  'This URL name is already taken. Please choose another.':
      'このURL名はすでに使われています。別の名前を選んでください。',
  'The publishing result is unknown. Check website status before trying again.':
      '公開の結果が不明です。もう一度試す前にウェブサイトの状態を確認してください。',
  'The unpublishing result is unknown. Check website status before trying again.':
      '非公開の結果が不明です。もう一度試す前にウェブサイトの状態を確認してください。',
  'Choose a plan':
      'プランを選択',
  'Recommended':
      'おすすめ',
  'Upgrade to unlock scheduling and AI captions':
      'アップグレードして予約投稿とAIキャプションを利用',
  'Loading prices...':
      '料金を読み込み中...',
  'Price not loaded':
      '料金を読み込めていません',
  'See prices in the mobile app':
      '料金はモバイルアプリで確認してください',
  'Subscribe or change your plan in the mobile app. Your plan works on this website too.':
      'プランの登録・変更はモバイルアプリで行ってください。プランはこのウェブサイトでも有効です。',
  'Checking current plan...':
      '現在のプランを確認中...',
  'Restore purchases':
      '購入を復元',
  'Reload prices':
      '料金を再読み込み',
  'Check purchase again':
      '購入をもう一度確認',
  'You pay the price your app store shows · Cancel renewal at any time in the App Store or Google Play':
      'お支払いはアプリストアに表示される料金です · 自動更新はApp StoreまたはGoogle Playでいつでも停止できます',
  'You pay the price the App Store shows · Cancel renewal at any time in your App Store settings':
      'お支払いはApp Storeに表示される料金です · 自動更新はApp Storeの設定でいつでも停止できます',
  'You pay the price your app store shows. Cancel renewal at any time in the App Store or Google Play.':
      'お支払いはアプリストアに表示される料金です。自動更新はApp StoreまたはGoogle Playでいつでも停止できます。',
  'You pay the price the App Store shows. Cancel renewal at any time in your App Store settings.':
      'お支払いはApp Storeに表示される料金です。自動更新はApp Storeの設定でいつでも停止できます。',
  'Renews automatically every year until you cancel. Monthly credits still reset every month.':
      '解約するまで毎年自動更新されます。毎月のクレジットは引き続き毎月リセットされます。',
  'Switching between monthly and yearly, or to a lower plan, starts when your paid period ends. Upgrades apply at once.':
      '月額と年額の切り替えや下位プランへの変更は、支払い済み期間の終了時に適用されます。アップグレードはすぐに適用されます。',
  'Renews automatically every month until you cancel':
      '解約するまで毎月自動更新されます',
  'Monthly':
      '月額',
  'Yearly':
      '年額',
  'Yearly · Save up to {percent}%':
      '年額 · 最大{percent}%お得',
  '{price}/year':
      '{price}/年',
  '{price}/month on average':
      '平均{price}/月',
  'Save {percent}% vs monthly':
      '月額より{percent}%お得',
  'Subscribe {plan} yearly':
      '{plan}を年額で登録',
  'Switch to yearly':
      '年額に切り替え',
  'Switch to monthly':
      '月額に切り替え',
  'Upgrade to {plan}':
      '{plan}にアップグレード',
  'Switch to {plan}':
      '{plan}に切り替え',
  'Renews automatically every year until you cancel · Monthly credits still reset every month':
      '解約するまで毎年自動更新されます · 毎月のクレジットは引き続き毎月リセットされます',
  'Plan change scheduled':
      'プラン変更を予約しました',
  'Your new plan starts when your current paid period ends. Until then, your current plan stays active.':
      '新しいプランは、現在の支払い済み期間が終わると始まります。それまでは現在のプランが有効です。',
  'Restore purchases or check your current subscription in the app store you used before changing plans.':
      'プランを変更する前に、以前使ったアプリストアで購入を復元するか、現在のサブスクリプションを確認してください。',
  'You are already on this plan.':
      'すでにこのプランをご利用中です。',
  'Could not load the price of this plan. Please try again.':
      'このプランの料金を読み込めませんでした。もう一度お試しください。',
  'Checking your purchase...':
      '購入を確認中...',
  'Opening payment...':
      '支払い画面を開いています...',
  'Payment received. Confirming your plan...':
      '支払いを受け付けました。プランを確認中...',
  'Payment received. Confirming your accounts...':
      '支払いを受け付けました。アカウントを確認中...',
  'Confirming your account change...':
      'アカウントの変更を確認中...',
  'Confirming your plan...':
      'プランを確認中...',
  'This can take a moment. Please don\'t buy again.':
      '少し時間がかかる場合があります。もう一度購入しないでください。',
  'Checking with the app store...':
      'アプリストアに確認中...',
  'Updating your plan...':
      'プランを更新中...',
  'Purchase confirmed':
      '購入が完了しました',
  'Purchases restored':
      '購入を復元しました',
  'Your plan features are now unlocked.':
      'プランの機能が使えるようになりました。',
  'Could not subscribe. Please try again.':
      '登録できませんでした。もう一度お試しください。',
  'Could not check your purchase. Please try again.':
      '購入を確認できませんでした。もう一度お試しください。',
  'Could not restore purchases. Please try again.':
      '購入を復元できませんでした。もう一度お試しください。',
  'Credits added':
      'クレジットを追加しました',
  'Get purchase help':
      '購入に関するヘルプ',
  'Check credit pack purchase again':
      'クレジットパックの購入をもう一度確認',
  'Purchase canceled':
      '購入をキャンセルしました',
  'Everything in Starter':
      'Starterのすべての機能',
  'Everything in Pro':
      'Proのすべての機能',
  'Store link page: up to {count} links':
      'ストアリンクページ：最大{count}件のリンク',
  '{count} post credits a month':
      '毎月{count}投稿クレジット',
  '{count} AI caption credits a month':
      'AIキャプション 毎月{count}クレジット',
  'Buy up to {count} more accounts':
      'アカウントを最大{count}個まで追加購入可能',
  'Buy up to 1 more account':
      'アカウントを最大1個まで追加購入可能',
  'Each account has its own channels and post calendar':
      'アカウントごとにチャンネルと投稿カレンダーが分かれます',
  'Each account has its own channels, post calendar and post stats':
      'アカウントごとにチャンネル、投稿カレンダー、投稿の統計が分かれます',
  'Buy a plan first to buy more accounts':
      'アカウントを追加購入するには、先にプランを購入してください',
  'A plan you have not paid for cannot buy more accounts':
      'お支払いが済んでいないプランではアカウントを追加購入できません',
  'Cannot buy more accounts':
      'アカウントの追加購入不可',
  'Schedule up to {days} days ahead':
      '最大{days}日先まで予約投稿',
  '1 post credit = 1 clip to 1 channel. One clip to 3 channels uses 3 credits.':
      '1投稿クレジット = 1本のクリップを1チャンネルへ。1本のクリップを3チャンネルに投稿すると3クレジットを使います。',
  'Choose account':
      'アカウントを選択',
  'Change':
      '変更',
  'Channels connected: {channels}':
      '連携済みチャンネル：{channels}',
  'No channels connected yet':
      'まだチャンネルが連携されていません',
  'Only accounts with a connected channel can be chosen.':
      'チャンネルが連携されたアカウントのみ選択できます。',
  'Using {used} of {limit} accounts':
      '{used}/{limit}アカウントを使用中',
  'This social account is already connected elsewhere (another of your accounts or another PostDee account). Disconnect it there first or choose another. If you cannot find it, contact support.':
      'このSNSアカウントは別の場所（ご自身の別のアカウント、または別のPostDeeアカウント）ですでに連携されています。先にそちらで連携を解除するか、別のアカウントを選んでください。見つからない場合はサポートにお問い合わせください。',
  'This social account is already connected in your {set}. It can be connected in only one place at a time. Disconnect it from {set} first, or choose a different social account.':
      'このSNSアカウントはすでに{set}で連携されています。同時に連携できるのは1か所だけです。先に{set}から連携を解除するか、別のSNSアカウントを選んでください。',
  'Buy more accounts':
      'アカウントを追加購入',
  'Buy more accounts (monthly)':
      'アカウントを追加購入（月額）',
  'You have all {count} accounts · Manage purchase':
      '{count}アカウントすべて保有中 · 購入を管理',
  'Subscribe to Pro or higher to buy more accounts':
      'アカウントを追加購入するには、Pro以上に登録してください',
  'The new number of accounts starts at your next renewal.':
      '新しいアカウント数は次回の更新時から適用されます。',
  'You now have {count} accounts.':
      'アカウントが{count}個になりました。',
  'This account is locked, so you cannot connect channels to it. Use this account instead of another first.':
      'このアカウントはロックされているため、チャンネルを連携できません。先に、別のアカウントの代わりにこのアカウントを使うよう切り替えてください。',
  'This list is out of date. Refresh and try again.':
      'このリストは古くなっています。更新してもう一度お試しください。',
  'Choose which account to pause':
      '一時停止するアカウントを選択',
  'The paused account stays connected, but it cannot post and its scheduled posts will not be sent until you choose it again.':
      '一時停止したアカウントは連携されたままですが、再び選択するまで投稿できず、予約投稿も送信されません。',
  'Could not change the account. Please try again.':
      'アカウントを変更できませんでした。もう一度お試しください。',
  'This account is locked: your plan covers fewer accounts':
      'このアカウントはロック中です：プランの対象アカウント数を超えています',
  'Buy another account to use this one':
      'このアカウントを使うには、アカウントを追加購入してください',
  'This account cannot be used yet':
      'このアカウントはまだ使用できません',
  'Its channels stay connected, but they cannot post and scheduled posts will not be sent until you buy another account or use this account instead of another.':
      'チャンネルは連携されたままですが、アカウントを追加購入するか、別のアカウントの代わりにこのアカウントを使うまで、投稿できず予約投稿も送信されません。',
  'Its channels stay connected, but they cannot post and scheduled posts will not be sent until you use this account instead of another.':
      'チャンネルは連携されたままですが、別のアカウントの代わりにこのアカウントを使うまで、投稿できず予約投稿も送信されません。',
  'Buy another account to connect another TikTok, YouTube, Instagram and Facebook.':
      'アカウントを追加購入すると、別のTikTok、YouTube、Instagram、Facebookを連携できます。',
  'More accounts can be bought on a paid plan. Each account connects TikTok, YouTube, Instagram and Facebook.':
      '有料プランではアカウントを追加購入できます。各アカウントでTikTok、YouTube、Instagram、Facebookを連携できます。',
  'Use this account instead':
      '代わりにこのアカウントを使う',
  'Channels in {set} will be disconnected on {date} because this account is locked under your current plan. Renew your plan to keep them.':
      '現在のプランではこのアカウントがロックされているため、{set}のチャンネルは{date}に連携が解除されます。維持するにはプランを更新してください。',
  'Channels in {set} lost their connection and will be removed on {date}. Reconnect them to keep them.':
      '{set}のチャンネルは連携が切れたため、{date}に削除されます。維持するには再連携してください。',
  'Channels in {set} will be disconnected on {date} because the extra account you bought has ended. Buy it again to keep them.':
      '購入した追加アカウントの期間が終了したため、{set}のチャンネルは{date}に連携が解除されます。維持するには再度購入してください。',
  'The app store could not take the payment for your extra accounts. Update your payment method there to keep them.':
      'アプリストアで追加アカウントの支払いができませんでした。維持するには、アプリストアで支払い方法を更新してください。',
  'You still pay for {count} extra accounts, but the Basic plan cannot use them. Subscribe to Pro or higher to use them, or cancel in the app store.':
      '{count}個の追加アカウントの料金が引き続き発生していますが、Basicプランでは使用できません。使用するにはPro以上に登録するか、アプリストアで解約してください。',
  'You still pay for {count} extra accounts, but the Starter plan cannot use them. Upgrade to Pro or higher to use them, or cancel in the app store.':
      '{count}個の追加アカウントの料金が引き続き発生していますが、Starterプランでは使用できません。使用するにはPro以上にアップグレードするか、アプリストアで解約してください。',
  'Your extra accounts will not renew. They stay available until {date}.':
      '追加アカウントは更新されません。{date}まで利用できます。',
  '{total} accounts: {included} with your plan + {bought} extra':
      '{total}アカウント：プラン付属{included} + 追加{bought}',
  'Could not load accounts. Please try again.':
      'アカウントを読み込めませんでした。もう一度お試しください。',
  'You already have this number of accounts.':
      'すでにこのアカウント数を保有しています。',
  'You are paying for more than one extra-accounts subscription. Cancel the one you do not use in the app store first.':
      '追加アカウントのサブスクリプションを複数お支払い中です。先にアプリストアで使っていない方を解約してください。',
  'More accounts cannot be bought right now. Please try again later.':
      '現在アカウントを追加購入できません。しばらくしてからもう一度お試しください。',
  'The Basic plan cannot buy more accounts. Subscribe to Pro or higher first.':
      'Basicプランではアカウントを追加購入できません。先にPro以上に登録してください。',
  'A plan you have not paid for cannot buy more accounts. Subscribe to Pro or higher first.':
      'お支払いが済んでいないプランではアカウントを追加購入できません。先にPro以上に登録してください。',
  'The Starter plan cannot buy more accounts. Upgrade to Pro or higher first.':
      'Starterプランではアカウントを追加購入できません。先にPro以上にアップグレードしてください。',
  'Each account holds one TikTok, one YouTube, one Instagram and one Facebook channel.':
      '各アカウントにTikTok、YouTube、Instagram、Facebookのチャンネルを1つずつ連携できます。',
  'Loading accounts':
      'アカウントを読み込み中',
  'Extra accounts to buy':
      '追加購入するアカウント',
  'Fewer accounts':
      'アカウントを減らす',
  'More accounts':
      'アカウントを増やす',
  '{count} extra accounts':
      '追加{count}アカウント',
  'Account 1 (with your plan)':
      'アカウント1（プランに付属）',
  'Accounts 1–{count} (with your plan)':
      'アカウント1〜{count}（プランに付属）',
  'Accounts {from}–{to} ({count} × {price})':
      'アカウント{from}〜{to}（{count} × {price}）',
  'Accounts {from}–{to}':
      'アカウント{from}〜{to}',
  'Total {count} accounts':
      '合計{count}アカウント',
  'Change number of accounts':
      'アカウント数を変更',
  'Renews automatically every month until you cancel. Cancel any time in the app store. More accounts start now and the app store charges only the difference; fewer accounts start at your next renewal.':
      '解約するまで毎月自動更新されます。アプリストアでいつでも解約できます。アカウントを増やす場合はすぐに適用され、アプリストアは差額のみを請求します。減らす場合は次回の更新時から適用されます。',
  'AI caption consent':
      'AIキャプションの同意',
  'Consent given':
      '同意済み',
  'Not given yet':
      '未同意',
  'Could not withdraw consent. Please try again.':
      '同意を撤回できませんでした。もう一度お試しください。',
  'Choose a video file from your computer':
      'パソコンから動画ファイルを選んでください',
  'MP4 or MOV, up to 500 MB':
      'MP4またはMOV、500 MBまで',
  'This browser cannot preview the video, but you can still post it.':
      'このブラウザでは動画をプレビューできませんが、投稿はできます。',
  'The preview appears after you choose a video.':
      '動画を選ぶとプレビューが表示されます。',
  'Pause':
      '一時停止',
  'Play':
      '再生',
  'Could not choose the video. Please try again.':
      '動画を選べませんでした。もう一度お試しください。',
  'Only MP4 or MOV files can be posted. Choose another file.':
      '投稿できるのはMP4またはMOVファイルのみです。別のファイルを選んでください。',
  'This file is larger than 500 MB. Choose a smaller file.':
      'このファイルは500 MBを超えています。小さいファイルを選んでください。',
  'This file has no video in it. Choose another file.':
      'このファイルには動画が含まれていません。別のファイルを選んでください。',
  'The browser could not read this video. Try another MP4 file.':
      'ブラウザでこの動画を読み込めませんでした。別のMP4ファイルをお試しください。',
  'You can trim it in the mobile app.':
      'トリミングはモバイルアプリで行えます。',
  'Choose a video first, then let AI write the caption.':
      '先に動画を選んでから、AIにキャプションを書いてもらいましょう。',
  'AI captions on the website work for MP4 clips up to 13.5 MB for now. Use the mobile app for bigger clips.':
      'Webサイトでは現在、AIキャプションは13.5 MBまでのMP4クリップに対応しています。それより大きいクリップはモバイルアプリをご利用ください。',
  'Sending the clip to AI':
      'クリップをAIに送信中',
  'AI is writing the caption':
      'AIがキャプションを作成中',
  'You edited the text while AI was working, so your text was kept.':
      'AIの作業中にテキストが編集されたため、あなたのテキストをそのまま残しました。',
  'AI captions are available on Starter and higher plans.':
      'AIキャプションはStarter以上のプランで利用できます。',
  'You have used this month’s AI credits. Wait for next month or upgrade your plan in the mobile app.':
      '今月のAIクレジットを使い切りました。来月までお待ちいただくか、モバイルアプリでプランをアップグレードしてください。',
  'AI could not write the caption. Please try again.':
      'AIがキャプションを作成できませんでした。もう一度お試しください。',
  'Choose the posting date and time.':
      '投稿日時を選んでください。',
  'Choose a video before posting.':
      '投稿する前に動画を選んでください。',
  'Reading the video...':
      '動画を読み込み中...',
  'Choose at least one channel.':
      'チャンネルを1つ以上選んでください。',
  'Set up TikTok before posting.':
      '投稿する前にTikTokを設定してください。',
  'Set up YouTube Shorts before posting.':
      '投稿する前にYouTube Shortsを設定してください。',
  'Not enough post credits: this post needs {count}, you have {available}.':
      '投稿クレジットが足りません：この投稿には{count}必要ですが、残りは{available}です。',
  'Verify your phone number in the mobile app first to post on the free plan.':
      '無料プランで投稿するには、先にモバイルアプリで電話番号を認証してください。',
  'Upload stopped. Press Post to start again.':
      'アップロードを停止しました。もう一度始めるには「投稿」を押してください。',
  'Direct posting to TikTok is not available right now. Open the TikTok settings again.':
      '現在、TikTokへの直接投稿は利用できません。TikTokの設定をもう一度開いてください。',
  'This post was already sent. Check Calendar before creating a new post.':
      'この投稿はすでに送信されています。新しい投稿を作成する前にカレンダーを確認してください。',
  'Could not send the post. Please try again.':
      '投稿を送信できませんでした。もう一度お試しください。',
  'Leave this page?':
      'このページを離れますか？',
  'The video and caption you added will be lost. The website does not keep drafts.':
      '追加した動画とキャプションは失われます。Webサイトには下書きが保存されません。',
  'Leave':
      '離れる',
  'Loading channels':
      'チャンネルを読み込み中',
  'Could not load your channels.':
      'チャンネルを読み込めませんでした。',
  'Reconnect this account before posting.':
      '投稿する前にこのアカウントを再連携してください。',
  'Not connected':
      '未連携',
  'Ready · Direct post':
      '準備完了 · 直接投稿',
  'Ready · Send as draft':
      '準備完了 · 下書きとして送信',
  'Needs setup before posting':
      '投稿前に設定が必要です',
  'Ready':
      '準備完了',
  'Using saved settings':
      '保存した設定を使用中',
  'Using default settings':
      'デフォルト設定を使用中',
  'Set up':
      '設定する',
  'Write a caption for this post':
      'この投稿のキャプションを書く',
  'Let AI write it':
      'AIに書いてもらう',
  'Posting time':
      '投稿日時',
  'Time':
      '時刻',
  'Post credits used':
      '使用する投稿クレジット',
  'Schedule post':
      '予約投稿する',
  'Post':
      '投稿',
  'View in Calendar':
      'カレンダーで見る',
  'Uploading video {percent}%':
      '動画をアップロード中 {percent}%',
  'Sending the post':
      '投稿を送信中',
  'Getting the post ready':
      '投稿を準備中',
  'Sending to {channels}. See how it goes in Calendar.':
      '{channels}に送信中です。結果はカレンダーで確認できます。',
  'Will post on {when} to {channels}.':
      '{when}に{channels}へ投稿します。',
  'Create another post':
      '別の投稿を作成',
  'Select':
      '選択',
  'Select none':
      '選択を解除',
  'Draft':
      '下書き',
  'Cancel selection':
      '選択をキャンセル',
  'Select drafts':
      '下書きを選択',
  'Selected drafts: {count}':
      '選択した下書き：{count}件',
  'Delete ({count})':
      '削除（{count}）',
  'Delete {count} drafts?':
      '{count}件の下書きを削除しますか？',
  'The selected drafts will be deleted, with the video copies and covers PostDee keeps for them. This cannot be undone. The clips in your gallery stay.':
      '選択した下書きは、PostDeeが保存している動画のコピーとカバーとともに削除されます。この操作は取り消せません。ギャラリー内のクリップは残ります。',
  'Clip sets are deleted as a whole. Submitted posts remain.':
      'クリップセットはまとめて削除されます。送信済みの投稿は残ります。',
  'Deleted {count} drafts':
      '{count}件の下書きを削除しました',
  'Deleted {deleted} of {total} drafts. Try again for the rest.':
      '{total}件中{deleted}件の下書きを削除しました。残りはもう一度お試しください。',
  'Kept on this phone only · No post credits used · About {size} of storage':
      'この端末にのみ保存 · 投稿クレジットは使用しません · 容量 約{size}',
  'Clip set, {count} clips':
      'クリップセット、{count}本のクリップ',
  'Everyone':
      '全員',
  'Friends who follow each other':
      '相互フォローの友達',
  'Followers':
      'フォロワー',
  'Only me':
      '自分のみ',
  'Ready to post · checked':
      '投稿可能 · 確認済み',
  'Connected · can\'t confirm posting yet':
      '連携済み · 投稿できるかまだ確認できません',
  'Reconnect this account before posting':
      '投稿前にこのアカウントを再連携してください',
  'This account hasn\'t allowed PostDee to post. Connect it again.':
      'このアカウントはPostDeeによる投稿を許可していません。もう一度連携してください。',
  'This channel is not connected. Reconnect it.':
      'このチャンネルは連携されていません。再連携してください。',
  'Couldn\'t check whether posting is allowed. Please try again.':
      '投稿が許可されているか確認できませんでした。もう一度お試しください。',
  'Couldn\'t check whether posting is allowed. Tap “Check again”.':
      '投稿が許可されているか確認できませんでした。「もう一度確認」をタップしてください。',
  'Could not check connected channels. Please try again.':
      '連携済みチャンネルを確認できませんでした。もう一度お試しください。',
  'Settings applied to this video, but they could not be remembered for next time.':
      'この動画に設定を適用しましたが、次回のために記憶できませんでした。',
  'Could not load remembered settings. Open channel settings to review them first.':
      '記憶した設定を読み込めませんでした。先にチャンネル設定を開いて確認してください。',
  'Couldn\'t check whether posting is allowed. Tap “Check again” before posting.':
      '投稿が許可されているか確認できませんでした。投稿前に「もう一度確認」をタップしてください。',
  'Could not check channel readiness. Please try again.':
      'チャンネルの準備状況を確認できませんでした。もう一度お試しください。',
  'The account or video has changed. Reopen settings.':
      'アカウントまたは動画が変更されました。設定を開き直してください。',
  'Loading remembered settings':
      '記憶した設定を読み込み中',
  'Couldn\'t read the account name yet':
      'アカウント名をまだ読み込めません',
  'Checking channels...':
      'チャンネルを確認中...',
  'Could not check channels. Try again.':
      'チャンネルを確認できませんでした。もう一度お試しください。',
  'No channels connected':
      '連携済みのチャンネルはありません',
  'Couldn\'t check your connected accounts yet. Try again before posting.':
      '連携済みアカウントをまだ確認できません。投稿前にもう一度お試しください。',
  'Connect your social accounts before posting.':
      '投稿前にSNSアカウントを連携してください。',
  'Choose only the channels for this post.':
      'この投稿に使うチャンネルだけを選んでください。',
  'Recheck publishing permissions':
      '投稿の権限を再確認',
  'Select all':
      'すべて選択',
  'Clear all':
      'すべて解除',
  'Channel settings':
      'チャンネル設定',
  'Checking connected channels. Please wait.':
      '連携済みチャンネルを確認中です。しばらくお待ちください。',
  'Connect and select at least 1 channel first.':
      '先に1つ以上のチャンネルを連携して選択してください。',
  'Couldn\'t check which account or Page this goes to. Tap “Check again” or connect it again.':
      '投稿先のアカウントまたはページを確認できませんでした。「もう一度確認」をタップするか、もう一度連携してください。',
  'TikTok draft':
      'TikTokの下書き',
  'Set up Direct post':
      '直接投稿を設定',
  'Settings required':
      '設定が必要です',
  'Private · Ready':
      '非公開 · 準備完了',
  'Unlisted · Ready':
      '限定公開 · 準備完了',
  'Public · Ready':
      '公開 · 準備完了',
  'Share to feed':
      'フィードでシェア',
  'Do not share to feed':
      'フィードでシェアしない',
  'Page draft':
      'ページの下書き',
  'Not supported yet':
      '未対応',
  'Cannot post to this channel':
      'このチャンネルには投稿できません',
  'Send your video to continue editing in TikTok':
      '動画を送信してTikTokで編集を続ける',
  'Upload the same video to YouTube Shorts':
      '同じ動画をYouTube Shortsにアップロード',
  'Publish Reels to your connected account':
      '連携済みアカウントにリールを投稿',
  'Choose publishing or a Page draft':
      '投稿かページの下書きを選択',
  'Set up TikTok here before posting: choose who can view, then confirm.':
      '投稿前にここでTikTokを設定してください：公開範囲を選んで確認します。',
  'Complete YouTube settings before posting.':
      '投稿前にYouTubeの設定を完了してください。',
  'Choose publishing or a Page draft first.':
      '先に投稿かページの下書きを選んでください。',
  'Complete Instagram settings before posting.':
      '投稿前にInstagramの設定を完了してください。',
  'This channel is not ready for posting yet.':
      'このチャンネルはまだ投稿の準備ができていません。',
  'TikTok\'s rules ask for these settings again on every clip, so this device does not remember them.':
      'TikTokのルールにより、これらの設定はクリップごとに毎回行う必要があるため、この端末には記憶されません。',
  'This device remembers the made-for-kids answer and the AI answer for this channel. Check the AI answer for every clip.':
      'この端末は、このチャンネルの子ども向けかどうかの回答とAIの回答を記憶します。AIの回答はクリップごとに確認してください。',
  'This device remembers sharing to feed and the AI answer for this account. Check the AI answer for every clip.':
      'この端末は、このアカウントのフィードへのシェア設定とAIの回答を記憶します。AIの回答はクリップごとに確認してください。',
  'This device remembers the AI answer for this Page. Check the AI answer for every clip.':
      'この端末は、このページのAIの回答を記憶します。AIの回答はクリップごとに確認してください。',
  'The clip is published on the Page right away. Anyone who sees the Page sees the clip.':
      'クリップはすぐにページに公開されます。ページを見られる人は誰でもクリップを見られます。',
  'The account or this post has changed. Close and reopen TikTok settings.':
      'アカウントまたはこの投稿が変更されました。TikTokの設定を閉じて開き直してください。',
  'Could not load the latest TikTok options. Please try again.':
      '最新のTikTokオプションを読み込めませんでした。もう一度お試しください。',
  'Wait for the latest TikTok account information before setting up Direct post.':
      '直接投稿を設定する前に、最新のTikTokアカウント情報が読み込まれるまでお待ちください。',
  'Your TikTok account details changed. Check your choices again.':
      'TikTokアカウントの情報が変更されました。選択内容をもう一度確認してください。',
  'Choose the type of commercial content first.':
      '先に商業コンテンツの種類を選んでください。',
  'Video delivery':
      '動画の送信方法',
  'Send as draft to TikTok':
      'TikTokに下書きとして送信',
  'Direct post':
      '直接投稿',
  'The video is sent to TikTok and uses a post credit.':
      '動画はTikTokに送信され、投稿クレジットを1つ使います。',
  'Your video will be sent to TikTok Inbox. Open TikTok to review, edit, and confirm publishing it.':
      '動画はTikTokの受信箱に送信されます。TikTokを開いて確認・編集し、投稿を確定してください。',
  'Viewers and interactions':
      '視聴者とインタラクション',
  'Who can view this video':
      'この動画を見られる人',
  'Choose who can view':
      '公開範囲を選択',
  'Allow comments':
      'コメントを許可',
  'Allow Duet':
      'デュエットを許可',
  'Allow Stitch':
      'スティッチを許可',
  'Promotional and sponsored content':
      'プロモーション・スポンサーコンテンツ',
  'Commercial content':
      '商業コンテンツ',
  'Promote my brand':
      '自分のブランドを宣伝',
  'Promote another brand':
      '他のブランドを宣伝',
  '“Promote another brand” cannot be used with Only me. Change who can view first.':
      '「他のブランドを宣伝」は「自分のみ」では使えません。先に公開範囲を変更してください。',
  'This video will show a Paid partnership label.':
      'この動画には「有料パートナーシップ」ラベルが表示されます。',
  'This video will show a promotional content label.':
      'この動画には「プロモーションコンテンツ」ラベルが表示されます。',
  'AI content and usage rights':
      'AIコンテンツと使用権',
  'Disclose AI when images or audio in the video were created with AI. Using AI only to write a caption is not included.':
      '動画の画像や音声をAIで作成した場合は、AIの使用を開示してください。キャプションの作成だけにAIを使った場合は含まれません。',
  'Contains AI-generated content':
      'AI生成コンテンツを含む',
  'I confirm my music usage rights and accept TikTok’s Music Usage Confirmation.':
      '音楽の使用権を確認し、TikTokの「音楽使用に関する確認」に同意します。',
  'Read Music Usage Confirmation':
      '「音楽使用に関する確認」を読む',
  'I accept TikTok’s Branded Content Policy.':
      'TikTokの「ブランドコンテンツポリシー」に同意します。',
  'Read Branded Content Policy':
      '「ブランドコンテンツポリシー」を読む',
  'After sending, TikTok may take a few minutes before the video shows on your profile.':
      '送信後、TikTokのプロフィールに動画が表示されるまで数分かかる場合があります。',
  'This TikTok account does not allow this.':
      'このTikTokアカウントではこの設定を利用できません。',
  'Choose who can view this TikTok video.':
      'このTikTok動画の公開範囲を選んでください。',
  'Recheck the TikTok account and publishing options.':
      'TikTokアカウントと投稿オプションを再確認してください。',
  'Accept TikTok’s Music Usage Confirmation first.':
      '先にTikTokの「音楽使用に関する確認」に同意してください。',
  '“Promote another brand” cannot be used with Only me.':
      '「他のブランドを宣伝」は「自分のみ」では使えません。',
  'Accept TikTok’s Branded Content Policy first.':
      '先にTikTokの「ブランドコンテンツポリシー」に同意してください。',
  'This TikTok account does not support the “who can view” choice you made. Choose again.':
      'このTikTokアカウントは、選択した公開範囲に対応していません。もう一度選んでください。',
  'This TikTok account has disabled a selected interaction. Review your choices.':
      'このTikTokアカウントでは、選択したインタラクションが無効になっています。選択内容を確認してください。',
  'Check that the video duration meets this TikTok account’s limit.':
      '動画の長さがこのTikTokアカウントの上限内か確認してください。',
  'The TikTok account or options have changed. Reopen TikTok settings and confirm again.':
      'TikTokアカウントまたはオプションが変更されました。TikTokの設定を開き直して、もう一度確認してください。',
  'Add a YouTube video title.':
      'YouTube動画のタイトルを追加してください。',
  'YouTube titles must be 100 characters or fewer and cannot contain < or >.':
      'YouTubeタイトルは100文字以内で、<や>は使えません。',
  'Indicate whether this YouTube video is made for kids.':
      'このYouTube動画が子ども向けかどうかを指定してください。',
  'Answer whether this clip has AI-made images or audio that look real.':
      'このクリップに、本物のように見えるAI生成の画像や音声があるか回答してください。',
  'Video details':
      '動画の詳細',
  'Title shown on YouTube Shorts':
      'YouTube Shortsに表示されるタイトル',
  'Add a caption or YouTube title':
      'キャプションまたはYouTubeタイトルを追加',
  'Your full caption and hashtags will be used as the description.':
      'キャプションとハッシュタグはすべて説明欄に使われます。',
  'Instagram allows up to 5 hashtags per post. This caption has {count}. Keep 5 or fewer.':
      'Instagramでは1投稿あたりハッシュタグは5個までです。このキャプションには{count}個あります。5個以下にしてください。',
  'Customize YouTube title':
      'YouTubeタイトルをカスタマイズ',
  'YouTube video title':
      'YouTube動画のタイトル',
  'Leave blank to use a title from your caption.':
      '空欄にするとキャプションからタイトルを作成します。',
  'Use caption title':
      'キャプションのタイトルを使う',
  'AI wrote this title from your clip.':
      'このタイトルはAIがクリップから作成しました。',
  'Leave blank to use the title AI wrote.':
      '空欄にするとAIが作成したタイトルを使います。',
  'Use AI title':
      'AIのタイトルを使う',
  'Who can view':
      '公開範囲',
  'Public':
      '公開',
  'Actual visibility depends on your video and YouTube account status. Check the result after publishing.':
      '実際の公開状態は、動画とYouTubeアカウントの状態によって異なります。投稿後に結果を確認してください。',
  'Audience and content':
      '視聴者とコンテンツ',
  'Is this video made for kids?':
      'この動画は子ども向けですか？',
  'Consider whether children are the intended audience, not just whether they can watch it.':
      '子どもが視聴できるかどうかではなく、子どもを対象にしているかどうかで判断してください。',
  'Does this clip have AI-made images or audio that look real?':
      'このクリップに、本物のように見えるAI生成の画像や音声はありますか？',
  'Images or audio that AI created or changed to look real. Using AI only to write the caption doesn\'t count.':
      'AIで作成または加工した、本物のように見える画像や音声のことです。キャプションの作成だけにAIを使った場合は該当しません。',
  'Reels publishing':
      'リールの投稿',
  'Publishes to the account shown above. This Reel cannot be made private on its own: anyone who can see the account will see it.':
      '上に表示されたアカウントに投稿されます。このリールだけを非公開にすることはできず、アカウントを見られる人は誰でも見られます。',
  'Share Reels to feed':
      'リールをフィードでシェア',
  'Turn off to show only in Reels.':
      'オフにするとリールにのみ表示されます。',
  'Page publishing':
      'ページへの投稿',
  'Send as Facebook Reels to the Page shown above.':
      '上に表示されたページにFacebook Reelsとして送信します。',
  'Publish to Page':
      'ページに投稿',
  'Save as Page draft':
      'ページの下書きとして保存',
  'The video is sent to your Facebook Page and uses a post credit. Open Facebook to publish it. This is not a PostDee draft.':
      '動画はFacebookページに送信され、投稿クレジットを1つ使います。公開するにはFacebookを開いてください。これはPostDeeの下書きではありません。',
  'Posting is not supported for this channel yet.':
      'このチャンネルへの投稿にはまだ対応していません。',
  'AI content disclosure':
      'AIコンテンツの開示',
  'This means images or audio in the video created with AI. Using AI only to write a caption is not included.':
      '動画内の画像や音声をAIで作成したことを指します。キャプションの作成だけにAIを使った場合は含まれません。',
  'Does this video contain AI-generated images or audio?':
      'この動画にAI生成の画像や音声は含まれていますか？',
  'Not specified (optional)':
      '未指定（任意）',
  'Clear answer':
      '回答をクリア',
  'Cover':
      'カバー',
  'Yes':
      'はい',
  'No':
      'いいえ',
  'Choose Publish to Page or Save as Page draft before saving.':
      '保存する前に「ページに投稿」か「ページの下書きとして保存」を選んでください。',
  'Supports TikTok, YouTube Shorts, Instagram Reels, and Facebook Reels. Connect at least 1 to post this video.':
      'TikTok、YouTube Shorts、Instagram Reels、Facebook Reelsに対応しています。この動画を投稿するには1つ以上連携してください。',
  'Connect channels':
      'チャンネルを連携',
  'Remove from this post':
      'この投稿から削除',
  '{count} channel connected':
      '{count}チャンネル連携済み',
  '{count} channels connected':
      '{count}チャンネル連携済み',
  'This draft includes channels that are not connected: {list}. Connect them or remove them from this post.':
      'この下書きには連携されていないチャンネルが含まれています：{list}。連携するか、この投稿から削除してください。',
  'The {platform} account has changed. Refresh channels and review your settings again.':
      '{platform}のアカウントが変更されました。チャンネルを更新して、設定をもう一度確認してください。',
  'Saved channel sets':
      '保存したチャンネルセット',
  'Save this set':
      'このセットを保存',
  'Couldn\'t load saved channel sets.':
      '保存したチャンネルセットを読み込めませんでした。',
  'Reload':
      '再読み込み',
  'Save the channels, accounts and settings you use often, then choose them in one tap next time.':
      'よく使うチャンネル、アカウント、設定を保存すると、次回からワンタップで選べます。',
  'You can keep up to {limit} sets. Delete one or replace one in Manage.':
      'セットは最大{limit}個まで保存できます。「管理」で削除するか置き換えてください。',
  'Channel set “{name}” applied':
      'チャンネルセット「{name}」を適用しました',
  'No channel in “{name}” can be used right now':
      '「{name}」のチャンネルは現在どれも使用できません',
  'Not connected: {platforms}':
      '未連携：{platforms}',
  'Saved account no longer available: {platforms}':
      '保存したアカウントが利用できなくなりました：{platforms}',
  'Loading saved channel sets':
      '保存したチャンネルセットを読み込み中',
  'Name this set':
      'セットに名前を付ける',
  'Rename set':
      'セット名を変更',
  'Set name':
      'セット名',
  'Use 1–{max} characters.':
      '1〜{max}文字で入力してください。',
  'Channel set {number}':
      'チャンネルセット{number}',
  'Channel set “{name}” saved':
      'チャンネルセット「{name}」を保存しました',
  'Couldn\'t save the set. Try again.':
      'セットを保存できませんでした。もう一度お試しください。',
  'Choose channels first, then save this set.':
      '先にチャンネルを選んでから、このセットを保存してください。',
  '{count} of {limit} channel sets':
      'チャンネルセット{count}/{limit}',
  '{count} channel sets':
      '{count}個のチャンネルセット',
  'TikTok: choose who can view and interactions for every clip (TikTok\'s rules)':
      'TikTok：公開範囲とインタラクションはクリップごとに選択（TikTokのルール）',
  'Rename':
      '名前を変更',
  'Replace with current channels':
      '現在のチャンネルで置き換え',
  'Options for “{name}”':
      '「{name}」のオプション',
  'Delete channel set “{name}”?':
      'チャンネルセット「{name}」を削除しますか？',
  'Your connected channels and posts stay as they are.':
      '連携済みのチャンネルと投稿はそのまま残ります。',
  'Channel set “{name}” updated':
      'チャンネルセット「{name}」を更新しました',
  'Channel set “{name}” deleted':
      'チャンネルセット「{name}」を削除しました',
  'Couldn\'t finish that. Try again.':
      '完了できませんでした。もう一度お試しください。',
  'Review your details and choose when to post.':
      '内容を確認して、投稿するタイミングを選んでください。',
  'Keep this screen open while your post is being prepared and sent. You cannot cancel until this step finishes.':
      '投稿の準備と送信が終わるまで、この画面を開いたままにしてください。この手順が終わるまでキャンセルできません。',
  'Edit caption':
      'キャプションを編集',
  'No video selected':
      '動画が選択されていません',
  'Your video':
      'あなたの動画',
  'There is no time left to schedule a post today. Choose Post now or another day.':
      '今日はもう予約できる時間がありません。「今すぐ投稿」または別の日を選んでください。',
  'The scheduled time is invalid. Choose another time.':
      '予約時間が無効です。別の時間を選んでください。',
  'The previous time has passed. Choose a new time or Post now.':
      '前に選んだ時間が過ぎました。新しい時間を選ぶか、「今すぐ投稿」を選んでください。',
  'No channels selected':
      'チャンネルが選択されていません',
  'Select at least 1 channel before posting.':
      '投稿する前に、チャンネルを1つ以上選んでください。',
  'Connect at least 1 channel before posting.':
      '投稿する前に、チャンネルを1つ以上連携してください。',
  'Connect a channel':
      'チャンネルを連携',
  'Not now':
      '今はしない',
  'Preview video':
      '動画をプレビュー',
  '(No caption)':
      '（キャプションなし）',
  'Using separate captions for each channel below':
      '下のチャンネルごとに別々のキャプションを使用中',
  'Edit':
      '編集',
  'Schedule':
      '予約する',
  'Post now':
      '今すぐ投稿',
  'Shared caption':
      '共通キャプション',
  'TikTok settings are incomplete':
      'TikTokの設定が完了していません',
  'YouTube settings are incomplete':
      'YouTubeの設定が完了していません',
  'Reels + feed':
      'リール + フィード',
  'Reels only':
      'リールのみ',
  'Save as a draft on your Facebook Page · It is really sent and uses your post credits.':
      'Facebookページの下書きとして保存 · 実際に送信され、投稿クレジットを使います。',
  'Facebook settings are incomplete':
      'Facebookの設定が完了していません',
  'Could not check this channel’s account yet':
      'このチャンネルのアカウントをまだ確認できません',
  'Publishing method not known yet':
      '投稿方法がまだわかりません',
  'Instagram cannot make a single post private. If your account is public, everyone can see this video.':
      'Instagramでは1つの投稿だけを非公開にすることはできません。アカウントが公開の場合、この動画は誰でも見られます。',
  'No channels selected. Go back and choose channels before posting.':
      'チャンネルが選択されていません。戻って、投稿する前にチャンネルを選んでください。',
  'Could not check the account or Page for some channels yet. Refresh channels or reconnect them.':
      '一部のチャンネルのアカウントまたはページをまだ確認できません。チャンネルを更新するか、再連携してください。',
  'Could not check how some channels will publish. Go back and choose the channels again.':
      '一部のチャンネルの投稿方法を確認できません。戻って、チャンネルを選び直してください。',
  'By confirming a post or schedule, you certify that your uploaded content complies with YouTube’s Terms of Service and Community Guidelines. Respect other people’s copyright and privacy.':
      '投稿または予約を確定すると、アップロードしたコンテンツがYouTubeの利用規約とコミュニティガイドラインに準拠していることを証明したことになります。他の人の著作権とプライバシーを尊重してください。',
  'Read YouTube terms':
      'YouTubeの利用規約を読む',
  'Could not open YouTube terms. Try again or open m.youtube.com/terms in your browser.':
      'YouTubeの利用規約を開けませんでした。もう一度試すか、ブラウザでm.youtube.com/termsを開いてください。',
  'Watch video':
      '動画を見る',
  'View cover':
      'カバー画像を見る',
  'Cover selected in PostDee':
      'PostDeeで選んだカバー画像',
  'Preview before sending · Appearance may vary by platform.':
      '送信前のプレビュー · 表示はプラットフォームによって異なる場合があります。',
  'Collapse caption':
      'キャプションを閉じる',
  'Show full caption':
      'キャプションをすべて表示',
  'Video audio':
      '動画の音声',
  'Could not display the cover':
      'カバー画像を表示できませんでした',
  'Preview information':
      'プレビューについて',
  'Hearts and comments here are samples only.':
      'ここに表示されるハートとコメントはサンプルです。',
  'TikTok uses this frame for a direct post. For a TikTok draft, choose the cover in TikTok.':
      '直接投稿では、TikTokはこのフレームを使います。TikTokの下書きの場合は、TikTokでカバー画像を選んでください。',
  'Facebook may use a different frame as the cover.':
      'Facebookでは別のフレームがカバー画像になる場合があります。',
  'Instagram Reels: Uses the selected frame as the cover':
      'Instagram Reels：選択したフレームをカバー画像に使用',
  'TikTok: Direct post uses the selected frame; for a TikTok draft, choose the cover in TikTok':
      'TikTok：直接投稿では選択したフレームを使用。TikTokの下書きの場合はTikTokでカバー画像を選択',
  'YouTube Shorts: Choose the cover in the YouTube app':
      'YouTube Shorts：YouTubeアプリでカバー画像を選択',
  'Post timing':
      '投稿のタイミング',
  'Schedule each channel separately':
      'チャンネルごとに予約する',
  'Each channel can have its own date and time.':
      'チャンネルごとに日時を設定できます。',
  'Sending has started for this draft, so its scheduling mode cannot be changed.':
      'この下書きは送信が始まっているため、予約方法を変更できません。',
  'Post time · {channel}':
      '投稿時間 · {channel}',
  'Use this time':
      'この時間にする',
  'Sent':
      '投稿完了',
  'Not sent':
      '未送信',
  'Partially sent':
      '一部のみ投稿完了',
  'Time has passed':
      '時間が過ぎました',
  'Tomorrow':
      '明日',
  'Choose date':
      '日付を選択',
  'Choose time':
      '時間を選択',
  'Custom':
      'カスタム',
  '{plan}: schedule up to {days} days ahead':
      '{plan}：{days}日先まで予約可能',
  'Choose a cover frame':
      'カバー画像のフレームを選択',
  'Slide to choose a frame from your video':
      'スライドして動画からフレームを選択',
  'Move the slider to preview a frame, then use it as your cover.':
      'スライダーを動かしてフレームをプレビューし、カバー画像に使ってください。',
  'Cover on your profile':
      'プロフィールでのカバー画像',
  'Center':
      '中央',
  'Regular':
      '標準',
  'Bold':
      '太字',
  'Creating cover...':
      'カバー画像を作成中...',
  'Use this cover':
      'このカバー画像を使う',
  'Video file not found. Choose your video again.':
      '動画ファイルが見つかりません。動画を選び直してください。',
  'Cover image not found. Choose another image.':
      'カバー画像が見つかりません。別の画像を選んでください。',
  'Could not create the cover image. Choose another frame or image.':
      'カバー画像を作成できませんでした。別のフレームまたは画像を選んでください。',
  'Video position':
      '再生位置',
  '{seconds} sec remaining':
      '残り{seconds}秒',
  '{elapsed} of {duration}, {seconds} second remaining':
      '{elapsed} / {duration}、残り{seconds}秒',
  '{elapsed} of {duration}, {seconds} seconds remaining':
      '{elapsed} / {duration}、残り{seconds}秒',
  'Play video':
      '動画を再生',
  'Pause video':
      '動画を一時停止',
  'Restart video':
      '動画を最初から再生',
  'Seek video':
      '動画の再生位置を移動',
  'Adjust preview volume':
      'プレビューの音量を調整',
  'Unmute preview':
      'プレビューのミュートを解除',
  'Mute preview':
      'プレビューをミュート',
  'Preview volume':
      'プレビューの音量',
  'Opening video…':
      '動画を開いています…',
  'Could not open this video':
      'この動画を開けませんでした',
  'Try opening it again, or go back and choose another video.':
      'もう一度開くか、戻って別の動画を選んでください。',
  'Try opening the video again':
      '動画をもう一度開く',
  'Go back and check the post status to open the latest preview.':
      '最新のプレビューを開くには、戻って投稿の状況を確認してください。',
  'Could not play this video. Try again.':
      'この動画を再生できませんでした。もう一度お試しください。',
  "The video didn't start. If you're on a call, end it and tap play again.":
      '動画が再生されませんでした。通話中の場合は、通話を終えてからもう一度再生してください。',
  'Could not adjust the preview volume. Try again.':
      'プレビューの音量を調整できませんでした。もう一度お試しください。',
  '{count} percent':
      '{count}パーセント',
  'Post to which account':
      '投稿先のアカウント',
  'Each post goes to one account and all the channels in it.':
      '1つの投稿は、1つのアカウントとその中のすべてのチャンネルに送られます。',
  '{set} is not connected to {platform}':
      '{set}は{platform}と連携していません',
  '{set} has no channels connected yet. Tap to connect.':
      '{set}にはまだ連携済みのチャンネルがありません。タップして連携してください。',
  'Let AI write your caption':
      'AIにキャプションを書いてもらう',
  'To write captions, hashtags and hooks, PostDee sends data from this clip to an external AI provider, including Google. Audio may also go to an external transcription provider as a backup.':
      'キャプション、ハッシュタグ、フックを作成するため、PostDeeはこのクリップのデータをGoogleを含む外部のAIプロバイダーに送信します。音声はバックアップとして外部の文字起こしプロバイダーにも送られる場合があります。',
  'Audio from the clip':
      'クリップの音声',
  'Still frames taken from the clip':
      'クリップから切り出した静止画',
  'A preview video of the clip in Smart mode':
      'スマートモードでのクリップのプレビュー動画',
  'Your instructions to AI, language and chosen channels':
      'AIへの指示、言語、選択したチャンネル',
  'We ask once per account. You can withdraw your consent in the Account tab. See the privacy policy for details.':
      'この確認はアカウントごとに1回だけです。同意は「アカウント」タブで取り消せます。詳しくはプライバシーポリシーをご覧ください。',
  'Agree and write caption':
      '同意してキャプションを作成',
  'Agree':
      '同意する',
  'Withdraw AI consent':
      'AIへの同意を取り消す',
  'PostDee will stop sending clip data to external AI providers until you agree again when you ask AI to write a caption. Posting and writing captions yourself still work as usual.':
      'AIにキャプションを依頼するときに再度同意するまで、PostDeeはクリップのデータを外部のAIプロバイダーに送信しません。投稿や、自分でキャプションを書くことはこれまでどおりできます。',
  'Withdraw':
      '取り消す',
  'On':
      'オン',
  'Off':
      'オフ',
  'Direct post · {privacy}':
      '直接投稿 · {privacy}',
  'Direct post · {privacy} · TikTok may take several minutes to process.':
      '直接投稿 · {privacy} · TikTokでの処理に数分かかる場合があります。',
  'Could not open TikTok terms. Try again or open this link in your browser: {url}':
      'TikTokの規約を開けませんでした。もう一度試すか、ブラウザでこのリンクを開いてください：{url}',
  'Reconnect all channels saved in this draft before posting: {list}':
      '投稿する前に、この下書きに保存されたすべてのチャンネルを再連携してください：{list}',
  'You can schedule posts up to {days} days ahead. Choose another time. If you already confirmed, check Calendar before starting a new post.':
      '予約できるのは{days}日先までです。別の時間を選んでください。すでに確定した場合は、新しい投稿を始める前に「カレンダー」を確認してください。',
  'Post to {count} channel':
      '{count}チャンネルに投稿',
  'Post to {count} channels':
      '{count}チャンネルに投稿',
  'Cover selected at {seconds} seconds':
      '{seconds}秒の位置でカバー画像を選択済み',
  'This really sends the video and uses your post credits.':
      '実際に動画が送信され、投稿クレジットを使います。',
  'This really sends the post and uses your post credits.':
      '実際に投稿が送信され、投稿クレジットを使います。',
  'Send as draft to {destination} · {explanation}':
      '{destination}に下書きとして送信 · {explanation}',
  'Send to drafts on {date} at {time} · {destination} · {explanation}':
      '{date} {time}に下書きへ送信 · {destination} · {explanation}',
  'Comments: {comments} · Duet: {duet} · Stitch: {stitch}':
      'コメント：{comments} · デュエット：{duet} · スティッチ：{stitch}',
  'Direct post ({privacy}). TikTok may take several minutes to process.':
      '直接投稿（{privacy}）。TikTokでの処理に数分かかる場合があります。',
  'Send as draft to {destination}. {explanation}':
      '{destination}に下書きとして送信。{explanation}',
  'Send to {destination} drafts on {date} at {time}. {explanation}':
      '{date} {time}に{destination}の下書きへ送信。{explanation}',
  'Comments: {comments}, Duet: {duet}, Stitch: {stitch}':
      'コメント：{comments}、デュエット：{duet}、スティッチ：{stitch}',
  'Save as a draft on your Facebook Page. It is really sent and uses your post credits.':
      'Facebookページに下書きとして保存。実際に送信され、投稿クレジットを使います。',
  'This post was already sent earlier: {id} · {status} · So it was not sent again. The draft is still on this device.':
      'この投稿は以前に送信済みです：{id} · {status} · そのため再送信していません。下書きはこの端末に残っています。',
  '{platform}: {count} / {limit} characters':
      '{platform}：{count} / {limit}文字',
  '{platform}: {count} / {limit} bytes':
      '{platform}：{count} / {limit}バイト',
  'AI could not analyze the video. Review the text for {count} channel before use.':
      'AIが動画を分析できませんでした。使う前に{count}チャンネル分のテキストを確認してください。',
  'AI could not analyze the video. Review the text for {count} channels before use.':
      'AIが動画を分析できませんでした。使う前に{count}チャンネル分のテキストを確認してください。',
  ' · No AI credits used':
      ' · AIクレジットは使用されていません',
  'Preparing post':
      '投稿を準備中',
  'Checking publishing service':
      '投稿サービスを確認中',
  'Checking plan':
      'プランを確認中',
  'Uploading video':
      '動画をアップロード中',
  'Uploading cover':
      'カバー画像をアップロード中',
  'Reconnecting upload':
      'アップロードを再接続中',
  'Creating post':
      '投稿を作成中',
  'Finalizing post':
      '投稿を仕上げ中',
  'Step progress':
      'ステップの進捗',
  'Progress by data sent':
      '送信データ量による進捗',
  'While uploading, the percentage follows the data actually sent. At other times, it follows the steps.':
      'アップロード中は、実際に送信したデータ量に応じてパーセントが進みます。それ以外のときはステップに応じて進みます。',
  'Uploaded {sent} of {total}':
      '{sent} / {total}をアップロード済み',
  'Connection is unstable. Sending again (try {attempt} of {total})':
      '接続が不安定です。再送信しています（{attempt} / {total}回目）',
  'Trying another way ({current} of {total})':
      '別の方法を試しています（{current} / {total}）',
  'Prepare':
      '準備',
  'Queue':
      '順番待ち',
  'In progress':
      '処理中',
  'Waiting':
      '待機中',
  'This percentage shows progress through the steps, not uploaded bytes.':
      'このパーセントはステップの進み具合を示しており、アップロードしたデータ量ではありません。',
  'Keep this screen open while your post is prepared and sent. This step cannot be cancelled.':
      '投稿の準備と送信が終わるまで、この画面を開いたままにしてください。この手順はキャンセルできません。',
  'You cannot cancel while data is being sent. Wait for this step to finish.':
      'データの送信中はキャンセルできません。この手順が終わるまでお待ちください。',
  'Keep this screen open while your post is prepared and sent. You can cancel until PostDee starts creating the post.':
      '投稿の準備と送信が終わるまで、この画面を開いたままにしてください。PostDeeが投稿の作成を始めるまではキャンセルできます。',
  'Stopping. Your draft is still on this device.':
      '停止しています。下書きはこの端末に残っています。',
  'PostDee has started creating the post, so it cannot be cancelled. Keep this screen open until it finishes.':
      'PostDeeが投稿の作成を始めたため、キャンセルできません。終わるまでこの画面を開いたままにしてください。',
  'PostDee has started creating the post, so it cannot be cancelled. Please wait until it finishes.':
      'PostDeeが投稿の作成を始めたため、キャンセルできません。終わるまでお待ちください。',
  'Cancelling. Please wait a moment.':
      'キャンセルしています。少々お待ちください。',
  'Cancel sending':
      '送信をキャンセル',
  'Cancelling…':
      'キャンセル中…',
  'Cancel sending this post?':
      'この投稿の送信をキャンセルしますか？',
  'PostDee stops before the post is created. Your draft stays on this device, so you can send it later.':
      'PostDeeは投稿を作成する前に停止します。下書きはこの端末に残るため、あとで送信できます。',
  'Keep sending':
      '送信を続ける',
  'Cancel sending this set?':
      'このセットの送信をキャンセルしますか？',
  'Parts PostDee already received still go out. The rest stop and stay in this set, so you can edit them and send again.':
      'PostDeeが受け取ったパートはそのまま投稿されます。残りは止まってこのセットに残るため、編集して送り直せます。',
  'Sending cancelled. Parts not yet sent stay in this set, so you can edit them and send again.':
      '送信をキャンセルしました。まだ送っていないパートはこのセットに残っているため、編集して送り直せます。',
  'Sending cancelled. Your draft is still on this device.':
      '送信をキャンセルしました。下書きはこの端末に残っています。',
  'Something went wrong while sending your post. Check your internet and try again.':
      '投稿の送信中に問題が発生しました。インターネット接続を確認して、もう一度お試しください。',
  'Could not send post':
      '投稿を送信できませんでした',
  'Go back and check':
      '戻って確認',
  'View this post':
      'この投稿を見る',
  'Sending post':
      '投稿を送信中',
  'Post sent':
      '投稿完了',
  'Post not sent':
      '投稿は送信されませんでした',
  'Post scheduled':
      '投稿を予約しました',
  'PostDee has your post':
      'PostDeeが投稿を受け付けました',
  'Only some channels succeeded. Open the post details to check the channels that failed.':
      '一部のチャンネルのみ成功しました。投稿の詳細を開いて、失敗したチャンネルを確認してください。',
  'This post was not sent. Open the details to see what needs fixing.':
      'この投稿は送信されませんでした。詳細を開いて、修正が必要な点を確認してください。',
  '{percent}% · Step progress':
      '{percent}% · ステップの進捗',
  '{percent}% · Progress by data sent':
      '{percent}% · 送信データ量による進捗',
  'Processing {count} channel':
      '{count}チャンネルを処理中',
  'Processing {count} channels':
      '{count}チャンネルを処理中',
  '{count} channel replied, but we cannot tell yet how the post appears there. Check the post details.':
      '{count}チャンネルから応答がありましたが、投稿がどう表示されるかはまだわかりません。投稿の詳細を確認してください。',
  '{count} channels replied, but we cannot tell yet how the post appears there. Check the post details.':
      '{count}チャンネルから応答がありましたが、投稿がどう表示されるかはまだわかりません。投稿の詳細を確認してください。',
  'Sent to {count} channel as a draft inside that app · Post credits were used.':
      '{count}チャンネルに、アプリ内の下書きとして送信しました · 投稿クレジットを使用しました。',
  'Sent to {count} channels as drafts inside those apps · Post credits were used.':
      '{count}チャンネルに、各アプリ内の下書きとして送信しました · 投稿クレジットを使用しました。',
  'Sent to {count} channel as a draft inside that app. Post credits were used.':
      '{count}チャンネルに、アプリ内の下書きとして送信しました。投稿クレジットを使用しました。',
  'Sent to {count} channels as drafts inside those apps. Post credits were used.':
      '{count}チャンネルに、各アプリ内の下書きとして送信しました。投稿クレジットを使用しました。',
  'Sending to {count} channel. Check the result again in your post list.':
      '{count}チャンネルに送信中です。結果は投稿一覧であらためて確認してください。',
  'Sending to {count} channels. Check the result again in your post list.':
      '{count}チャンネルに送信中です。結果は投稿一覧であらためて確認してください。',
  'Sent to {count} channel.':
      '{count}チャンネルに送信しました。',
  'Sent to {count} channels.':
      '{count}チャンネルに送信しました。',
  'PostDee has your scheduled post for {count} channel.':
      'PostDeeが{count}チャンネルの予約投稿を受け付けました。',
  'PostDee has your scheduled post for {count} channels.':
      'PostDeeが{count}チャンネルの予約投稿を受け付けました。',
  'PostDee has your post for {count} channel and is sending it now.':
      'PostDeeが{count}チャンネルの投稿を受け付け、現在送信中です。',
  'PostDee has your post for {count} channels and is sending it now.':
      'PostDeeが{count}チャンネルの投稿を受け付け、現在送信中です。',
  'This post was already sent earlier · {result}':
      'この投稿は以前に送信済みです · {result}',
  'Sent to {count} channel · {outcome}':
      '{count}チャンネルに送信しました · {outcome}',
  'Sent to {count} channels · {outcome}':
      '{count}チャンネルに送信しました · {outcome}',
  'Publishing is currently unavailable':
      '現在、投稿できません',
  'The video has not been uploaded. Try again later.':
      '動画はアップロードされていません。しばらくしてからもう一度お試しください。',
  'No post was created, so nothing is public. A copy of the video may stay on our server for a short time. Try again later.':
      '投稿は作成されていないため、何も公開されていません。動画のコピーがしばらくの間PostDeeのサーバーに残る場合があります。しばらくしてからもう一度お試しください。',
  'Publishing is currently unavailable. The video has not been uploaded. Try again later.':
      '現在、投稿できません。動画はアップロードされていません。しばらくしてからもう一度お試しください。',
  'Publishing is currently unavailable. No post was created, so nothing is public. A copy of the video may stay on our server for a short time. Try again later.':
      '現在、投稿できません。投稿は作成されていないため、何も公開されていません。動画のコピーがしばらくの間PostDeeのサーバーに残る場合があります。しばらくしてからもう一度お試しください。',
  'Publishing is temporarily unavailable. Please try again later.':
      '一時的に投稿できません。しばらくしてからもう一度お試しください。',
  'Upload or sending problem':
      'アップロードまたは送信の問題',
  'Use a vertical 9:16 video, such as 1080x1920.':
      '1080x1920など、縦向き9:16の動画を使ってください。',
  'Choose another video':
      '別の動画を選ぶ',
  'Choose a local video before posting.':
      '投稿する前に、端末内の動画を選んでください。',
  'The video file is invalid. Choose another video.':
      '動画ファイルが無効です。別の動画を選んでください。',
  'The scheduled time must use a valid ISO format.':
      '予約時間は有効なISO形式で指定してください。',
  'This draft has an unfinished earlier upload. The draft is kept. Check your post list before sending again, so it is not posted twice.':
      'この下書きには、前回完了しなかったアップロードがあります。下書きは保持されています。二重に投稿されないよう、再送信する前に投稿一覧を確認してください。',
  'Preparing the video...':
      '動画を準備中...',
  'Preparing the video and adjusting colors...':
      '動画を準備して色を調整中...',
  'The colors of this HDR video could not be adjusted, so the post may look paler than the original clip.':
      'このHDR動画の色を調整できなかったため、投稿が元のクリップより淡く見える場合があります。',
  'Colors could not be adjusted in some parts of this HDR clip, so they may look paler than the original.':
      'このHDRクリップの一部で色を調整できなかったため、その部分が元より淡く見える場合があります。',
  'Trimming the video...':
      '動画をトリミング中...',
  'This video file type cannot be posted. Nothing was uploaded. Choose an MP4 or MOV video.':
      'この形式の動画ファイルは投稿できません。何もアップロードされていません。MP4またはMOVの動画を選んでください。',
  'This video is too large or too sharp for Instagram, and this phone could not shrink it, so it was not uploaded. Try again or pick another video.':
      'この動画はInstagramにはサイズが大きすぎるか高画質すぎ、この端末で縮小できなかったため、アップロードされませんでした。もう一度試すか、別の動画を選んでください。',
  'This video is too large or too sharp for the selected channels, and this phone could not shrink it, so it was not uploaded. Try again or pick a shorter video.':
      'この動画は選択したチャンネルにはサイズが大きすぎるか高画質すぎ、この端末で縮小できなかったため、アップロードされませんでした。もう一度試すか、短い動画を選んでください。',
  'Long videos can take several minutes.':
      '長い動画は数分かかる場合があります。',
  'Preparing the video for {platform}...':
      '{platform}用に動画を準備中...',
  'Preparing the video for {first} and {second}...':
      '{first}と{second}用に動画を準備中...',
  'Uploading the video for {platform}...':
      '{platform}用の動画をアップロード中...',
  'Uploading the video for {first} and {second}...':
      '{first}と{second}用の動画をアップロード中...',
  'The video file made for TikTok came out faulty, so it was not uploaded.':
      'TikTok用に作成した動画ファイルに不具合があったため、アップロードされませんでした。',
  'Could not read the video details. Nothing was uploaded. Try again or choose the video again.':
      '動画の情報を読み取れませんでした。何もアップロードされていません。もう一度試すか、動画を選び直してください。',
  'Uploading cover...':
      'カバー画像をアップロード中...',
  'The earlier post was not sent. Open its details to see what needs fixing. The draft and upload are kept.':
      '前回の投稿は送信されませんでした。詳細を開いて、修正が必要な点を確認してください。下書きとアップロードは保持されています。',
  'We cannot tell yet whether this post went through. Check your post list before trying again, so it is not posted twice.':
      'この投稿が完了したかどうか、まだわかりません。二重に投稿されないよう、もう一度試す前に投稿一覧を確認してください。',
  'The earlier post failed. The draft is still on this device. Check your channels before sending again.':
      '前回の投稿は失敗しました。下書きはこの端末に残っています。再送信する前にチャンネルを確認してください。',
  'This draft changed since the earlier send. The draft is still on this device. Check your channels before sending again.':
      'この下書きは前回の送信後に変更されています。下書きはこの端末に残っています。再送信する前にチャンネルを確認してください。',
  'An error occurred while creating the post.':
      '投稿の作成中にエラーが発生しました。',
  'Could not remove temporary video files. Check the free space on this device.':
      '一時的な動画ファイルを削除できませんでした。この端末の空き容量を確認してください。',
  'No cover selected':
      'カバー画像が選択されていません',
  'Cover creation was canceled.':
      'カバー画像の作成をキャンセルしました。',
  'Video preparation stopped because the account or draft changed.':
      'アカウントまたは下書きが変わったため、動画の準備を停止しました。',
  'Video preparation stopped.':
      '動画の準備を停止しました。',
  'This phone cannot prepare videos for TikTok. Try another phone.':
      'この端末ではTikTok用の動画を準備できません。別の端末でお試しください。',
  'This phone cannot prepare videos for the selected channels. Try another phone.':
      'この端末では選択したチャンネル用の動画を準備できません。別の端末でお試しください。',
  'Could not prepare the video for the selected channels. Nothing was uploaded. Try again or use another phone.':
      '選択したチャンネル用に動画を準備できませんでした。何もアップロードされていません。もう一度試すか、別の端末をお使いください。',
  'Could not check the original video. Choose another video file.':
      '元の動画を確認できませんでした。別の動画ファイルを選んでください。',
  'This video exceeds the duration allowed by this TikTok account. Choose a shorter video.':
      'この動画は、このTikTokアカウントで投稿できる長さを超えています。短い動画を選んでください。',
  'This video is too wide or tall to resize for TikTok. Choose another video.':
      'この動画は横長または縦長すぎるため、TikTok用にサイズを変更できません。別の動画を選んでください。',
  'Could not prepare the video for TikTok. Nothing was uploaded. Try again or use another phone.':
      'TikTok用に動画を準備できませんでした。何もアップロードされていません。もう一度試すか、別の端末をお使いください。',
  'The converted video has a picture or sound problem, so it was not uploaded. Choose another video or try another phone.':
      '変換した動画の映像または音声に問題があるため、アップロードされませんでした。別の動画を選ぶか、別の端末でお試しください。',
  'Could not prepare the video for TikTok. Nothing was uploaded. Try again.':
      'TikTok用に動画を準備できませんでした。何もアップロードされていません。もう一度お試しください。',
  ' · Draft deleted, but the draft list could not be refreshed.':
      ' · 下書きは削除しましたが、下書き一覧を更新できませんでした。',
  ' · The post was queued, but the draft on this device could not be deleted.':
      ' · 投稿は送信待ちに追加されましたが、この端末の下書きを削除できませんでした。',
  'This post was already sent earlier · ':
      'この投稿は以前に送信済みです · ',
  'Received by PostDee for {count} channel · Sending now':
      '{count}チャンネル分をPostDeeが受け付けました · 送信中',
  'Received by PostDee for {count} channels · Sending now':
      '{count}チャンネル分をPostDeeが受け付けました · 送信中',
  'Received by PostDee, waiting to send':
      'PostDee受付済み、送信待ち',
  'Failed. Check the post details':
      '失敗しました。投稿の詳細を確認してください',
  'Check the status in your posts':
      '投稿一覧で状況を確認してください',
  'This post was already uploaded and sent once. Check that result first. No need to upload or send again.':
      'この投稿はすでに一度アップロードされ、送信されています。まずその結果を確認してください。再度アップロードや送信をする必要はありません。',
  'Checking the earlier send...':
      '前回の送信を確認中...',
  'Check the earlier send':
      '前回の送信を確認',
  'Start a new post request':
      '新しい投稿リクエストを開始',
  'Send this post again':
      'この投稿を再送信',
  'Send this post again?':
      'この投稿を再送信しますか？',
  'The earlier post may already have gone out. Check your posts and the social apps first. Sending again may post the video twice.':
      '前回の投稿はすでに公開されている可能性があります。まず投稿一覧とSNSアプリを確認してください。再送信すると、動画が二重に投稿される場合があります。',
  'Checked. Send again':
      '確認済み。再送信する',
  'A draft to send again is ready. Review it before posting.':
      '再送信用の下書きの準備ができました。投稿する前に確認してください。',
  'This draft has an earlier upload without TikTok duration information. Check the original submission before starting a new post request.':
      'この下書きには、TikTokの動画の長さ情報がない前回のアップロードがあります。新しい投稿リクエストを始める前に、元の送信内容を確認してください。',
  'The video uploaded earlier is not ready for TikTok. Check the earlier post before sending again.':
      '前回アップロードした動画は、TikTokへの投稿準備ができていません。再送信する前に前回の投稿を確認してください。',
  'This draft has an earlier upload that has not passed TikTok video preparation. Check your posts and destinations before starting a new post request.':
      'この下書きには、TikTok用の動画準備を通過していない前回のアップロードがあります。新しい投稿リクエストを始める前に、投稿一覧と投稿先を確認してください。',
  'The video uploaded earlier has not finished preparing for TikTok. Check the earlier post before sending again.':
      '前回アップロードした動画は、TikTok用の準備がまだ終わっていません。再送信する前に前回の投稿を確認してください。',
  'The earlier post\'s details were not found. The draft is still on this device.':
      '前回の投稿の詳細が見つかりませんでした。下書きはこの端末に残っています。',
  'We can\'t find that the earlier post was sent. Your draft and uploaded video are still here. Nothing new was sent.':
      '前回の投稿が送信された記録が見つかりません。下書きとアップロードした動画は残っています。新たに送信されたものはありません。',
  'Could not check the earlier send. The draft is still on this device. Please try again.':
      '前回の送信を確認できませんでした。下書きはこの端末に残っています。もう一度お試しください。',
  'Not specified':
      '指定なし',
  'Confirmed':
      '確認済み',
  'Not confirmed':
      '未確認',
  'Promotes own brand':
      '自分のブランドを宣伝',
  'Sponsored content':
      'スポンサーコンテンツ',
  'AI-generated':
      'AI生成',
  'Made for kids':
      '子ども向け',
  'AI-made images or audio that look real':
      '本物のように見えるAI生成の画像や音声',
  'TikTok Music Usage Confirmation':
      'TikTokの音楽使用に関する確認',
  'Branded Content Policy':
      'ブランドコンテンツポリシー',
  'The time for {channel} has passed. Choose a new time or Post now.':
      '{channel}の時間が過ぎました。新しい時間を選ぶか、「今すぐ投稿」を選んでください。',
  'Received by PostDee: {done} of {total} channels · The other channels were not sent':
      'PostDee受付済み：{done} / {total}チャンネル · 残りのチャンネルは送信されていません',
  'Received by PostDee: {done} of {total} channels · Trying again sends only the remaining channels':
      'PostDee受付済み：{done} / {total}チャンネル · もう一度試すと、残りのチャンネルにのみ送信されます',
  'Already sent earlier for {found} of {total} channels · So it was not sent again. The draft is still on this device.':
      '{found} / {total}チャンネルは以前に送信済み · そのため再送信していません。下書きはこの端末に残っています。',
  'Schedule {count} channel separately':
      '{count}チャンネルを個別に予約',
  'Schedule {count} channels separately':
      '{count}チャンネルを個別に予約',
  'Your post credits could not be checked yet. You can prepare and save drafts; the credits are checked again before sending.':
      '投稿クレジットをまだ確認できません。下書きの準備と保存はできます。クレジットは送信前に再度確認されます。',
  'Verify your phone before sending. You can prepare and save drafts without using post credits.':
      '送信する前に電話番号を認証してください。下書きの準備と保存は、投稿クレジットを使わずにできます。',
  'Scheduling is not available on this plan. You can send now or save drafts.':
      'このプランでは予約投稿を利用できません。今すぐ送信するか、下書きを保存できます。',
  'The entire set is saved as a draft · No post credits used':
      'セット全体を下書きとして保存しました · 投稿クレジットは使用されていません',
  'Could not edit this clip. Please try again.':
      'このクリップを編集できませんでした。もう一度お試しください。',
  'This clip’s custom caption will be replaced by the shared caption.':
      'このクリップの個別キャプションは、共通キャプションに置き換えられます。',
  'Could not open the preview. Please try again.':
      'プレビューを開けませんでした。もう一度お試しください。',
  'Scheduling is not available on this plan. Send now or see plans.':
      'このプランでは予約投稿を利用できません。今すぐ送信するか、プランをご覧ください。',
  'Your plan has not loaded yet. Try again before confirming the schedule.':
      'プランをまだ読み込めていません。予約を確定する前にもう一度お試しください。',
  'Add a caption to every clip before confirming.':
      '確定する前に、すべてのクリップにキャプションを追加してください。',
  'Could not check your post credits. Please try again before sending.':
      '投稿クレジットを確認できませんでした。送信する前にもう一度お試しください。',
  'Verify your phone before using free post credits.':
      '無料の投稿クレジットを使う前に、電話番号を認証してください。',
  'Some did not go through. Check your post list before sending the rest.':
      '一部が完了しませんでした。残りを送信する前に投稿一覧を確認してください。',
  'The set did not finish. Check the results before retrying.':
      'セットが最後まで完了しませんでした。もう一度試す前に結果を確認してください。',
  'Write captions for this set':
      'このセットのキャプションを作成',
  'Schedule each clip':
      'クリップごとに予約',
  'Confirm the entire set':
      'セット全体を確定',
  'Results for this set':
      'このセットの結果',
  '{count} clips in one set':
      '1セットに{count}本のクリップ',
  'Manage individual clips':
      'クリップを個別に管理',
  'Edit captions, covers and channel settings':
      'キャプション、カバー画像、チャンネル設定を編集',
  'Times follow this phone’s clock':
      '時間はこの端末の時計に従います',
  'This confirms the captions shown for every clip. Before each clip is sent, PostDee checks the channel account and its permissions again.':
      'すべてのクリップに表示中のキャプションで確定します。各クリップの送信前に、PostDeeがチャンネルのアカウントと権限を再確認します。',
  'Your split parts':
      '分割したパート',
  'Applies to clips without a custom caption.':
      '個別キャプションがないクリップに適用されます。',
  'Some clips were already being sent. Check your post list before changing the shared caption.':
      '一部のクリップはすでに送信中でした。共通キャプションを変更する前に投稿一覧を確認してください。',
  'Local clip unavailable':
      '端末内のクリップを利用できません',
  'Sending started before · We check first so it is not sent twice':
      '以前に送信を開始済み · 二重送信を防ぐため先に確認します',
  'Custom caption · {part}':
      '個別キャプション · {part}',
  'Edit text':
      'テキストを編集',
  'Caption / AI':
      'キャプション / AI',
  'Checking post credits...':
      '投稿クレジットを確認中...',
  'Received by PostDee · No need to send again':
      'PostDee受付済み · 再送信は不要です',
  'We check first so it is not sent twice.':
      '二重送信を防ぐため、先に確認します。',
  'Schedule each clip separately':
      'クリップごとに個別に予約',
  'Post all now':
      'すべて今すぐ投稿',
  'Sends as soon as you confirm':
      '確定するとすぐに送信されます',
  'Received by PostDee · Sending now':
      'PostDee受付済み · 送信中',
  'Send now':
      '今すぐ送信',
  'This video was already being sent. Check your post list before splitting, so nothing is posted twice.':
      'この動画はすでに送信中でした。二重に投稿されないよう、分割する前に投稿一覧を確認してください。',
  'Review the shared and custom captions before confirming the set.':
      'セットを確定する前に、共通キャプションと個別キャプションを確認してください。',
  'PostDee has the whole set':
      'PostDeeがセット全体を受け付けました',
  'Results for each part':
      'パートごとの結果',
  'PostDee has these clips. That does not mean they are live on every channel yet. Open post details for the latest status.':
      'PostDeeがこれらのクリップを受け付けました。すべてのチャンネルで公開済みになったわけではありません。最新の状況は投稿の詳細でご確認ください。',
  'If sent as a TikTok draft, open post details to continue publishing.':
      'TikTokの下書きとして送信した場合は、投稿の詳細を開いて投稿を続けてください。',
  'View status and next steps':
      '状況と次の手順を見る',
  'Not received by PostDee yet · Check your post list before trying again':
      'PostDeeはまだ受け付けていません · もう一度試す前に投稿一覧を確認してください',
  'Received by PostDee: {accepted}/{total}':
      'PostDee受付済み：{accepted}/{total}',
  'Keep this screen open while clips are prepared and submitted.':
      'クリップの準備と送信が終わるまで、この画面を開いたままにしてください。',
  '{count} / {total} clips have captions':
      '{count} / {total}本のクリップにキャプションあり',
  'This send uses {count} post credits':
      'この送信で投稿クレジットを{count}使います',
  'Clips PostDee already has use no more post credits. Clips it has not received may use post credits when you send again.':
      'PostDeeが受け付け済みのクリップは、投稿クレジットを追加で使いません。受け付けていないクリップは、再送信時に投稿クレジットを使う場合があります。',
  'Back to video selection':
      '動画の選択に戻る',
  'Send the rest':
      '残りを送信',
  'Confirm and schedule {count} parts':
      '{count}パートを確定して予約',
  'Confirm and send {count} parts':
      '{count}パートを確定して送信',
  'Caption for this clip':
      'このクリップのキャプション',
  'PostDee has the whole set. See how each one went in Posts.':
      'PostDeeがセット全体を受け付けました。それぞれの結果は「投稿」で確認できます。',
  'The clip set is saved. Continue from Drafts.':
      'クリップセットを保存しました。「下書き」から続けられます。',
  'Edit clip in set':
      'セット内のクリップを編集',
  'Channels were set when splitting':
      'チャンネルは分割時に設定済みです',
  'Back to set':
      'セットに戻る',
  'Save and return to set':
      '保存してセットに戻る',
  'Save changes without submitting':
      '送信せずに変更を保存',
  'Delete set':
      'セットを削除',
  'Some parts of this saved set have different captions. They are kept. Check them before using one caption for the whole set.':
      '保存したこのセットには、キャプションが異なるパートがあります。それらは保持されています。セット全体に1つのキャプションを使う前に確認してください。',
  'View original captions':
      '元のキャプションを見る',
  'Review the original captions and choose to use one caption for every part before continuing.':
      '続ける前に元のキャプションを確認し、すべてのパートに1つのキャプションを使うことを選んでください。',
  'Use the captions on this page for every part':
      'このページのキャプションをすべてのパートに使う',
  'Use shared caption':
      '共通キャプションを使う',
  'Confirm and send':
      '確定して送信',
  'Add a {platform} caption before posting':
      '投稿する前に{platform}のキャプションを追加してください',
  'No prepared clip for this channel. Add it in the clip splitting step.':
      'このチャンネル用に準備されたクリップがありません。クリップの分割ステップで追加してください。',
  'This set is already being sent, so captions and channels are locked. Go to Review to send the rest.':
      'このセットはすでに送信中のため、キャプションとチャンネルはロックされています。残りを送信するには「確認」に進んでください。',
  'Preparing clip set':
      'クリップセットを準備中',
  'Original saved as a draft · Nothing uploaded or posted, no post credits used':
      '元の動画を下書きとして保存しました · アップロードや投稿はされておらず、投稿クレジットも使用されていません',
  'Saving the original as a draft · Nothing uploaded or posted, no post credits used':
      '元の動画を下書きとして保存中 · アップロードや投稿はされておらず、投稿クレジットも使用されていません',
  'Getting ready to cut...':
      'カットの準備中...',
  'This video is landscape':
      'この動画は横向きです',
  'Choose how it shows on vertical screens':
      '縦長の画面での表示方法を選んでください',
  'Whole picture':
      '全体を表示',
  'Black bars above and below':
      '上下に黒い帯が入ります',
  'Fill the screen':
      '画面いっぱい',
  'Left and right edges cut off':
      '左右の端が切れます',
  'This video is not 9:16. Facebook gets black bars added automatically.':
      'この動画は9:16ではありません。Facebookでは黒い帯が自動で追加されます。',
  'Kept on this phone only · No post credits used':
      'この端末にのみ保存 · 投稿クレジットは使用されていません',
  'Kept on this phone only. No post credits used.':
      'この端末にのみ保存されます。投稿クレジットは使用されていません。',
  'Kept on this phone only. No post credits used. About {size} of storage.':
      'この端末にのみ保存されます。投稿クレジットは使用しません。容量は約{size}です。',
  '{kind} · Saved {time}':
      '{kind} · {time}に保存',
  'Open the clip set from Drafts before sending.':
      '送信する前に、「下書き」からクリップセットを開いてください。',
  'Split parts':
      '分割したパート',
  'This set is already split into parts. To use a different original video, create a new post.':
      'このセットはすでにパートに分割されています。別の元動画を使うには、新しい投稿を作成してください。',
  'Opening the original video...':
      '元の動画を開いています...',
  'Could not open the original video. Your text is kept. Reopen this clip set.':
      '元の動画を開けませんでした。テキストは保持されています。このクリップセットを開き直してください。',
  'Checking channels selected in this draft: ':
      'この下書きで選択したチャンネルを確認中：',
  'Could not check channels selected in this draft: ':
      'この下書きで選択したチャンネルを確認できませんでした：',
  'Using the selected video frame at {seconds} seconds':
      '{seconds}秒の位置で選択したフレームを使用中',
  'Could not read the video length. Choose the video again.':
      '動画の長さを読み取れませんでした。動画を選び直してください。',
  'Select at least one channel.':
      'チャンネルを1つ以上選んでください。',
  'Splitting is not supported for this channel yet.':
      'このチャンネルはまだ分割に対応していません。',
  'TikTok account check pending':
      'TikTokアカウントの確認待ち',
  'The video is shorter than a selected channel allows.':
      '動画が、選択したチャンネルで投稿できる最短の長さより短いです。',
  'Up to {count} parts. Choose a shorter video or fewer channels.':
      'パートは最大{count}個までです。短い動画を選ぶか、チャンネルを減らしてください。',
  'This cut makes a part too short or too long. Adjust it again.':
      'このカットでは、パートが短すぎるか長すぎます。調整し直してください。',
  'Keep ranges within the original, without overlaps, and within the channel’s allowed length.':
      '範囲は元の動画内に収め、重ならないようにし、チャンネルで許可された長さ以内にしてください。',
  'These channels cannot share the same cuts. Split only the channels that need it.':
      'これらのチャンネルでは同じカットを共有できません。必要なチャンネルだけを分割してください。',
  'Choose only the channels you want to post to. Channels that accept this duration can keep the full video.':
      '投稿したいチャンネルだけを選んでください。この長さに対応しているチャンネルでは、動画全体をそのまま使えます。',
  'Split into parts':
      'パートに分割',
  'Split video':
      '動画を分割',
  'Video length {minutes} min':
      '動画の長さ{minutes}分',
  'Your original is kept · Nothing posts until you confirm':
      '元の動画は保持されます · 確定するまで何も投稿されません',
  'What each channel gets':
      '各チャンネルに送られる内容',
  'Up to {minutes} min per part':
      '1パートあたり最大{minutes}分',
  'Use the same parts everywhere':
      'すべてのチャンネルで同じパートを使う',
  'Every channel gets the full video':
      'すべてのチャンネルに動画全体を送ります',
  'Every channel gets the same {count} parts':
      'すべてのチャンネルが同じ{count}パートになります',
  'Tap a split channel to preview, adjust or remove its parts.':
      '分割したチャンネルをタップすると、パートのプレビュー、調整、削除ができます。',
  'Remove part {number}':
      'パート{number}を削除',
  'Remove part {number} from every channel':
      'すべてのチャンネルからパート{number}を削除',
  'Removed part {number}':
      'パート{number}を削除しました',
  'Removed part {number} from every channel':
      'すべてのチャンネルからパート{number}を削除しました',
  'Posting every part uses 1 post credit in total':
      'すべてのパートを投稿すると、合計1投稿クレジットを使います',
  'Posting every part uses {count} post credits in total':
      'すべてのパートを投稿すると、合計{count}投稿クレジットを使います',
  '{range} · {length} min long':
      '{range}・長さ{length}分',
  'Adjust':
      '調整',
  'Reset all parts to automatic':
      'すべてのパートを自動に戻す',
  'Edit part {number} · {channel}':
      'パート{number}を編集・{channel}',
  'Moves within {start}–{end} without overlapping other parts':
      '{start}～{end}の範囲内で、他のパートと重ならないように移動します',
  '{count} ranges were reset to automatic because the split mode or limits changed. Review them again.':
      '分割モードまたは上限が変わったため、{count}件の範囲を自動に戻しました。もう一度確認してください。',
  'Could not open the video preview. Try again.':
      '動画のプレビューを開けませんでした。もう一度お試しください。',
  'Original {minutes} min':
      '元の動画 {minutes}分',
  'Length unavailable':
      '長さを取得できません',
  'Your original is kept':
      '元の動画はそのまま残ります',
  'At least {seconds} seconds required':
      '{seconds}秒以上必要です',
  'Direct post · Up to {minutes} min':
      '直接投稿・最大{minutes}分',
  'Send to TikTok drafts · Up to {minutes} min':
      'TikTokの下書きに送信・最大{minutes}分',
  'Up to {minutes} min':
      '最大{minutes}分',
  'Recommended · Keep the full video where it fits':
      'おすすめ・収まる場合は動画全体をそのまま使う',
  'Full video':
      '動画全体',
  'Length {minutes} min':
      '長さ {minutes}分',
  'Edit time range':
      '時間範囲を編集',
  'Preview this part':
      'このパートをプレビュー',
  'Skipped ranges will not be included in the prepared clips.':
      'スキップした範囲は、準備するクリップに含まれません。',
  'Prepare {count} clip as one set and save them on this device.':
      '{count}本のクリップを1つのセットとして準備し、この端末に保存します。',
  'Prepare {count} clips as one set and save them on this device.':
      '{count}本のクリップを1つのセットとして準備し、この端末に保存します。',
  'Original 0:00–{end}':
      '元の動画 0:00～{end}',
  'Available source range {start}–{end}':
      '使用できる元動画の範囲 {start}～{end}',
  'Apply this section to every selected channel.':
      'この区間を選択中のすべてのチャンネルに適用します。',
  'Could not open this preview. Go back and try again.':
      'このプレビューを開けませんでした。戻ってもう一度お試しください。',
  'Cutting part {part} of {total} · {percent}%':
      'パート{part}/{total}をカット中・{percent}%',
  'Trying this part another way (attempt {attempt})':
      'このパートを別の方法で試しています（{attempt}回目）',
  'Trying another way':
      '別の方法で試しています',
  'Saving {count} draft':
      '{count}件の下書きを保存中',
  'Saving {count} drafts':
      '{count}件の下書きを保存中',
  '{count} part':
      '{count}パート',
  '{count} parts':
      '{count}パート',
  'Selected in this draft but not connected: ':
      'この下書きで選択されていますが、未連携のチャンネル：',
  'Post a video to Shopee Video':
      'Shopee Videoに動画を投稿',
  'Post a video to Lazada Video':
      'Lazada Videoに動画を投稿',
  'How drafts are stored':
      '下書きの保存方法',
  'Option {number}':
      'オプション{number}',
  'Video title: {title}':
      '動画タイトル：{title}',
  'Scheduling is on Starter and above. You can save a draft for now.':
      '予約投稿はStarter以上のプランで利用できます。今は下書きを保存できます。',
  'Calendar date: {date} · Tap Schedule to choose a time.':
      'カレンダーの日付：{date}・「予約する」をタップして時間を選んでください。',
  'Calendar date: {date}. Tap Schedule to choose a time.':
      'カレンダーの日付：{date}。「予約する」をタップして時間を選んでください。',
  'Post {date} at {time}':
      '{date} {time}に投稿',
  'Save the set as a draft':
      'セットを下書きとして保存',
  'View split parts':
      '分割したパートを表示',
  'Full clip':
      'クリップ全体',
  'Part {number}':
      'パート{number}',
  'Part {number}/{total}':
      'パート{number}/{total}',
  'No time chosen yet':
      '時間が未選択です',
  'Beyond the scheduling limit':
      '予約できる期間を超えています',
  'Schedule the whole set':
      'セット全体を予約する',
  'Pick a start time and spacing to fill every part in order.':
      '開始時間と間隔を選ぶと、すべてのパートに順番に時間が入ります。',
  'First part':
      '最初のパート',
  'Time between parts':
      'パートの間隔',
  'Every hour':
      '1時間ごと',
  'Every 3 hours':
      '3時間ごと',
  'Every day':
      '毎日',
  'Every 2 days':
      '2日ごと',
  'The last part goes past the {days}-day scheduling limit. Start earlier or choose shorter spacing.':
      '最後のパートが予約できる期間（{days}日）を超えています。開始を早めるか、間隔を短くしてください。',
  'Apply to {count} parts':
      '{count}パートに適用',
  'Caption for':
      'キャプションの対象：',
  'Prepared {count} clip':
      '{count}本のクリップを準備しました',
  'Prepared {count} clips':
      '{count}本のクリップを準備しました',
  'Prepared {count} part':
      '{count}パートを準備しました',
  'Prepared {count} parts':
      '{count}パートを準備しました',
  'Delivery in progress':
      '配信中',
  'Delivery completed':
      '配信完了',
  'Delivery failed':
      '配信失敗',
  'Received by PostDee · Result not known yet':
      'PostDeeが受け付けました・結果はまだわかりません',
  'Confirming settings':
      '設定を確認中',
  'Checking for an earlier send':
      '以前の送信を確認中',
  'Preparing video':
      '動画を準備中',
  'Creating the post request':
      '投稿リクエストを作成中',
  'Saving the accepted result':
      '受付結果を保存中',
  'Received by PostDee':
      'PostDee受付済み',
  'Checking readiness':
      '準備状況を確認中',
  'Could not complete this set. Check your post list before trying again, so nothing is posted twice.':
      'このセットを完了できませんでした。二重に投稿されないよう、もう一度試す前に投稿一覧を確認してください。',
  'This set could not be found. Check Drafts.':
      'このセットが見つかりません。下書きを確認してください。',
  'Could not open this set. Open it again from Drafts.':
      'このセットを開けませんでした。下書きからもう一度開いてください。',
  'This clip was already being sent. Check your post list before editing.':
      'このクリップはすでに送信中でした。編集する前に投稿一覧を確認してください。',
  'This draft was already being sent. Check your post list before editing.':
      'この下書きはすでに送信中でした。編集する前に投稿一覧を確認してください。',
  'The clip list changed. Reopen this set.':
      'クリップ一覧が変更されました。このセットを開き直してください。',
  'Could not save the cover. Please try again.':
      'カバー画像を保存できませんでした。もう一度お試しください。',
  'This set changed. Reopen it before submitting.':
      'このセットは変更されました。送信する前に開き直してください。',
  'Some clips are missing. The remaining drafts are safe. Review the set.':
      '一部のクリップが見つかりません。残りの下書きは無事です。セットを確認してください。',
  'A channel’s account changed. Review the channels for this set again.':
      'チャンネルのアカウントが変更されました。このセットのチャンネルをもう一度確認してください。',
  'Some local clip files are missing. Check the set before submitting.':
      '端末内のクリップファイルが一部見つかりません。送信する前にセットを確認してください。',
  'Some clips are missing from this set. Check Drafts.':
      'このセットから一部のクリップが見つかりません。下書きを確認してください。',
  'Verify your phone number before sending this set.':
      'このセットを送信する前に、電話番号を認証してください。',
  'The existing request does not match this clip. Check its result before retrying.':
      '既存のリクエストがこのクリップと一致しません。もう一度試す前に結果を確認してください。',
  'The earlier send has not finished. Check it in your post list.':
      '以前の送信がまだ終わっていません。投稿一覧で確認してください。',
  'The existing request was not found and the posting time has passed. Check its result again.':
      '既存のリクエストが見つからず、投稿時間も過ぎています。もう一度結果を確認してください。',
  'The reviewed clip details changed. Review the set again.':
      '確認済みのクリップ情報が変更されました。もう一度セットを確認してください。',
  'A clip or its posting time changed. Review the set again.':
      'クリップまたは投稿時間が変更されました。もう一度セットを確認してください。',
  'This clip was not sent. The other clips are still in the set.':
      'このクリップは送信されませんでした。他のクリップはセットに残っています。',
  'This clip’s local video file is missing. Check Drafts.':
      'このクリップの端末内の動画ファイルが見つかりません。下書きを確認してください。',
  'Some channels are not ready. Check that they are still connected.':
      '一部のチャンネルの準備ができていません。連携が続いているか確認してください。',
  'Some clip settings have not been confirmed. This set is still in Drafts.':
      '一部のクリップ設定が未確認です。このセットは下書きに残っています。',
  'Could not save your check of this clip. Please try again.':
      'このクリップの確認内容を保存できませんでした。もう一度お試しください。',
  'Could not check your post credits. Please try again.':
      '投稿クレジットを確認できませんでした。もう一度お試しください。',
  'Not enough post credits for the remaining clips.':
      '残りのクリップに必要な投稿クレジットが足りません。',
  'The returned post does not match this clip. Check the existing request.':
      '返された投稿がこのクリップと一致しません。既存のリクエストを確認してください。',
  'Could not finish saving the set. Open Drafts to check its items.':
      'セットの保存を完了できませんでした。下書きを開いて内容を確認してください。',
  'This set’s details are not valid. Open it again from Drafts.':
      'このセットの情報が正しくありません。下書きからもう一度開いてください。',
  'This set belongs to another PostDee account. Sign in with that account.':
      'このセットは別のPostDeeアカウントのものです。そのアカウントでログインしてください。',
  'Could not read this set. Check Drafts before retrying.':
      'このセットを読み込めませんでした。もう一度試す前に下書きを確認してください。',
  'The original draft for this set is missing. Check Drafts.':
      'このセットの元の下書きが見つかりません。下書きを確認してください。',
  'A draft belongs to another set. Reopen Drafts.':
      '下書きが別のセットに属しています。下書きを開き直してください。',
  'This set has too much text. Shorten the captions and save again.':
      'このセットのテキストが多すぎます。キャプションを短くして、もう一度保存してください。',
  'Could not save this set. Please try again.':
      'このセットを保存できませんでした。もう一度お試しください。',
  'The account could not be verified. Sign in again.':
      'アカウントを確認できませんでした。もう一度ログインしてください。',
  'Could not open draft storage. Reopen Drafts and try again.':
      '下書きの保存先を開けませんでした。下書きを開き直して、もう一度お試しください。',
  'The clips in this set changed. Reopen the set.':
      'このセットのクリップが変更されました。セットを開き直してください。',
  'A clip PostDee already has cannot be changed. Check it in your post list.':
      'PostDeeが受け付けたクリップは変更できません。投稿一覧で確認してください。',
  'This set could not be identified. Reopen Drafts.':
      'このセットを特定できませんでした。下書きを開き直してください。',
  'Could not read the set file. Reopen Drafts and try again.':
      'セットのファイルを読み込めませんでした。下書きを開き直して、もう一度お試しください。',
  'Stopped. Clips PostDee already has will still be sent.':
      '停止しました。PostDeeが受け付けたクリップは引き続き送信されます。',
  'This set is already being sent. Wait a moment, then try again.':
      'このセットはすでに送信中です。少し待ってから、もう一度お試しください。',
  'Some clips of this set are missing. Check Drafts before sending.':
      'このセットのクリップが一部見つかりません。送信する前に下書きを確認してください。',
  'Some clips changed. Review the set again.':
      '一部のクリップが変更されました。もう一度セットを確認してください。',
  'Some clip details do not match the set. Reopen it.':
      '一部のクリップ情報がセットと一致しません。開き直してください。',
  'Review each clip’s caption, settings, and posting time before confirming again.':
      'もう一度確定する前に、各クリップのキャプション、設定、投稿時間を確認してください。',
  'We could not confirm what happened to the earlier send. Check your post list before trying again, so nothing is posted twice.':
      '以前の送信がどうなったか確認できませんでした。二重に投稿されないよう、もう一度試す前に投稿一覧を確認してください。',
  'Create post':
      '投稿を作成',
  'Edit draft':
      '下書きを編集',
  'Review the remaining clips':
      '残りのクリップを確認',
  'Close create post':
      '投稿の作成を閉じる',
  'Upload once, then choose your channels.':
      '一度アップロードして、チャンネルを選ぶだけです。',
  'Choose video':
      '動画を選択',
  'Write caption':
      'キャプションを入力',
  'Choose channels':
      'チャンネルを選択',
  'Review':
      '確認',
  'Video':
      '動画',
  'Caption':
      'キャプション',
  'Channels':
      'チャンネル',
  'Start with the vertical video you want to post.':
      '投稿したい縦型動画を選んでください。',
  'Choose a video':
      '動画を選択',
  'Change video':
      '動画を変更',
  'Choose cover':
      'カバー画像を選択',
  'Change cover':
      'カバー画像を変更',
  'Loading video...':
      '動画を読み込み中...',
  'Watch':
      '再生',
  'Choose a video first':
      '先に動画を選んでください',
  'Video selected':
      '動画を選択済み',
  'Caption can be edited':
      'キャプションは編集できます',
  'Checking accounts...':
      'アカウントを確認中...',
  'Confirm schedule':
      '予約を確定',
  'Edit the caption before sending':
      '送信前にキャプションを編集してください',
  'Check destinations before sending':
      '送信前に投稿先を確認してください',
  'Next: Video':
      '次へ：動画',
  'Next: Caption':
      '次へ：キャプション',
  'Next: Channels':
      '次へ：チャンネル',
  'Next: Review':
      '次へ：確認',
  'Back':
      '戻る',
  'Saving...':
      '保存中...',
  'Saved':
      '保存しました',
  'Opening draft...':
      '下書きを開いています...',
  'Keep this post?':
      'この投稿を残しますか？',
  'You have unsaved changes. You can continue editing from drafts.':
      '保存していない変更があります。下書きから編集を続けられます。',
  'Keep editing':
      '編集を続ける',
  'Leave without saving':
      '保存せずに終了',
  'Save and exit':
      '保存して終了',
  'Drafts on this device':
      'この端末の下書き',
  'Not uploaded, not sent anywhere, and no post credits used.':
      'アップロードも送信もされておらず、投稿クレジットも使っていません。',
  'Drafts keep a copy of your video and cover on this phone only. They do not appear on other devices and may be included in the phone\'s backup.':
      '下書きには、動画とカバー画像のコピーがこの端末にだけ保存されます。他の端末には表示されず、端末のバックアップに含まれることがあります。',
  'No drafts on this device yet':
      'この端末にはまだ下書きがありません',
  'No drafts yet':
      '下書きはまだありません',
  'Delete draft':
      '下書きを削除',
  'Delete this draft?':
      'この下書きを削除しますか？',
  'The copy of the video and cover kept in this draft will be deleted. The original video on your phone stays.':
      'この下書きに保存されている動画とカバー画像のコピーが削除されます。端末内の元の動画は残ります。',
  'Cancel':
      'キャンセル',
  'Post credits remaining':
      '残りの投稿クレジット',
  '· 1 credit per channel':
      '・1チャンネルにつき1クレジット',
  'Loading post credits...':
      '投稿クレジットを読み込み中...',
  'Could not load post credits.':
      '投稿クレジットを読み込めませんでした。',
  'Reload post credits':
      '投稿クレジットを再読み込み',
  'Verify your phone number to get free post credits':
      '電話番号を認証して、無料の投稿クレジットを受け取りましょう',
  'Choose a video from your device first.':
      '先に端末から動画を選んでください。',
  'Could not read the video dimensions.':
      '動画のサイズを読み取れませんでした。',
  'Reading video duration...':
      '動画の長さを読み取り中...',
  'Video length by channel':
      'チャンネル別の動画の長さ',
  'Video duration is not available yet. It will be checked again before sending.':
      '動画の長さをまだ取得できません。送信前にもう一度確認します。',
  'Cover saved':
      'カバー画像を保存しました',
  'Rebuilding cover file...':
      'カバー画像ファイルを作り直しています...',
  'Could not save the draft. Check the free space on this device.':
      '下書きを保存できませんでした。端末の空き容量を確認してください。',
  'Could not save the draft on this device.':
      'この端末に下書きを保存できませんでした。',
  'Draft storage on this device is not available yet.':
      'この端末の下書き保存はまだ利用できません。',
  'Choose a video from this device before saving a draft.':
      '下書きを保存する前に、この端末から動画を選んでください。',
  'The posting time is invalid. Please choose it again.':
      '投稿時間が正しくありません。もう一度選んでください。',
  'Draft saved on this phone · Not posted, no post credits used':
      '下書きをこの端末に保存しました・未投稿で、投稿クレジットは使っていません',
  'You\'re signed in to a different PostDee account now. Please reopen Drafts.':
      '現在、別のPostDeeアカウントでログインしています。下書きを開き直してください。',
  'This draft\'s video could not be found on this device.':
      'この下書きの動画がこの端末に見つかりませんでした。',
  'Draft opened':
      '下書きを開きました',
  'The previous time has passed. Choose a new time or Post now before confirming.':
      '以前の時間は過ぎています。確定する前に新しい時間を選ぶか、「今すぐ投稿」を選んでください。',
  'This draft could not be opened. It may have been deleted. Choose another draft or create a new post.':
      'この下書きを開けませんでした。削除された可能性があります。別の下書きを選ぶか、新しい投稿を作成してください。',
  'Could not open the draft. Please select it again.':
      '下書きを開けませんでした。もう一度選択してください。',
  'Could not load drafts on this device.':
      'この端末の下書きを読み込めませんでした。',
  'Could not delete the draft.':
      '下書きを削除できませんでした。',
  'Draft deleted':
      '下書きを削除しました',
  'Before you can post':
      '投稿する前に',
  'Verify your phone number':
      '電話番号を認証',
  'Basic requires this before posting':
      'Basicでは投稿前に必要です',
  'Basic requires this first. Verify it from the Account tab.':
      'Basicでは最初にこの手続きが必要です。「アカウント」タブから認証してください。',
  'Verify':
      '認証する',
  'Connect at least 1 social account':
      'SNSアカウントを1つ以上連携',
  'TikTok, YouTube Shorts, Instagram, or Facebook':
      'TikTok、YouTube Shorts、Instagram、またはFacebook',
  'Connect':
      '連携する',
  'Could not select the video. Please try again.':
      '動画を選択できませんでした。もう一度お試しください。',
  'Allow PostDee to access photos and videos in Settings, then try again.':
      '「設定」でPostDeeに写真と動画へのアクセスを許可してから、もう一度お試しください。',
  'Save a draft on this phone to finish later. Nothing is sent and no post credits are used.':
      'この端末に下書きを保存して、あとで仕上げられます。何も送信されず、投稿クレジットも使いません。',
  'Sign in before saving split parts as drafts.':
      '分割したパートを下書きとして保存する前に、ログインしてください。',
  'Could not open draft storage. Please try again.':
      '下書きの保存先を開けませんでした。もう一度お試しください。',
  'Preparation did not finish. Some drafts remain. Check Drafts before retrying.':
      '準備が完了しませんでした。一部の下書きが残っています。もう一度試す前に下書きを確認してください。',
  'Preparation stopped. Your original is still in Drafts.':
      '準備を停止しました。元の動画は下書きに残っています。',
  'Preparation stopped. Your clip is still in this post.':
      '準備を停止しました。クリップはこの投稿に残っています。',
  'Could not split the video. Check available storage and retry. Your original is still in Drafts.':
      '動画を分割できませんでした。空き容量を確認して、もう一度お試しください。元の動画は下書きに残っています。',
  'Could not split the video. Your original is safe. Please try again.':
      '動画を分割できませんでした。元の動画は無事です。もう一度お試しください。',
  'Drafts ({count})':
      '下書き（{count}）',
  '{platform} caption':
      '{platform}のキャプション',
  '{count} channel':
      '{count}チャンネル',
  '{count} channels':
      '{count}チャンネル',
  '{count} channel · Stored on this device':
      '{count}チャンネル・この端末に保存',
  '{count} channels · Stored on this device':
      '{count}チャンネル・この端末に保存',
  '{count} channel selected':
      '{count}チャンネルを選択中',
  '{count} channels selected':
      '{count}チャンネルを選択中',
  'Send to {count} channel':
      '{count}チャンネルに送信',
  'Send to {count} channels':
      '{count}チャンネルに送信',
  'Schedule for {count} channel':
      '{count}チャンネルに予約',
  'Schedule for {count} channels':
      '{count}チャンネルに予約',
  'Confirm send to {count} channel':
      '{count}チャンネルへの送信を確定',
  'Confirm send to {count} channels':
      '{count}チャンネルへの送信を確定',
  'Selected frame at {time}':
      '{time}のフレームを選択中',
  '{count} drafts prepared · Review captions for each part. Open other parts from Drafts.':
      '{count}件の下書きを準備しました・各パートのキャプションを確認してください。他のパートは下書きから開けます。',
  'Step {number} of 4 · Choose video':
      'ステップ{number}/4・動画を選択',
  'Step {number} of 4 · Write caption':
      'ステップ{number}/4・キャプションを入力',
  'Step {number} of 4 · Choose channels':
      'ステップ{number}/4・チャンネルを選択',
  'Step {number} of 4 · Review':
      'ステップ{number}/4・確認',
  'Step {number} of 4 · Choose video · Completed':
      'ステップ{number}/4・動画を選択・完了',
  'Step {number} of 4 · Write caption · Completed':
      'ステップ{number}/4・キャプションを入力・完了',
  'Step {number} of 4 · Choose channels · Completed':
      'ステップ{number}/4・チャンネルを選択・完了',
  'Step {number} of 4 · Review · Completed':
      'ステップ{number}/4・確認・完了',
  'Main caption':
      'メインのキャプション',
  'AI caption settings':
      'AIキャプションの設定',
  'Set up more caption options here':
      'ここでキャプションの詳細オプションを設定できます',
  'Close':
      '閉じる',
  'Credits are counted per use, however many channels you pick.':
      '選んだチャンネルの数に関係なく、クレジットは1回の使用ごとに数えられます。',
  'Standard · 1 credit per use':
      'スタンダード・1回1クレジット',
  'Smart · 2 credits per use':
      'スマート・1回2クレジット',
  'Your AI credit information hasn\'t loaded yet. Reload it, then try again.':
      'AIクレジットの情報がまだ読み込まれていません。再読み込みしてから、もう一度お試しください。',
  'AI settings changed. Please generate captions again.':
      'AIの設定が変更されました。もう一度キャプションを生成してください。',
  'Open AI caption helper':
      'AIキャプションアシスタントを開く',
  'Use separate captions by channel':
      'チャンネルごとに別のキャプションを使う',
  'One shared caption is currently used for all channels.':
      '現在、すべてのチャンネルで1つの共通キャプションを使っています。',
  'Credits are used when results are generated. Viewing or applying them does not use more credits.':
      'クレジットは結果を生成したときに使われます。表示や適用では追加のクレジットは使いません。',
  'View saved AI results · No extra credits':
      '保存したAIの結果を表示・追加クレジットなし',
  'Choose caption language':
      'キャプションの言語を選択',
  'Clear search':
      '検索をクリア',
  'Caption language':
      'キャプションの言語',
  'Auto (match clip)':
      '自動（クリップに合わせる）',
  'Choose the language AI writes in, even when the clip uses another language.':
      'クリップが別の言語でも、AIがキャプションを書く言語を選べます。',
  'Choose a caption':
      'キャプションを選択',
  'Choose without spending more credits. Your original text stays until you tap Use.':
      '追加のクレジットを使わずに選べます。「使う」をタップするまで、元のテキストはそのまま残ります。',
  'Use this caption':
      'このキャプションを使う',
  'Advanced settings':
      '詳細設定',
  'Write your own captions, or choose channels for AI to write for':
      'キャプションを自分で書くか、AIに書いてもらうチャンネルを選んでください',
  'Write separate captions for each channel':
      'チャンネルごとに別のキャプションを書く',
  'Restore text from before AI':
      'AI使用前のテキストに戻す',
  'Tell the story of your video or what you want customers to know...':
      '動画のストーリーや、お客様に伝えたいことを書きましょう...',
  'Add a caption before continuing.':
      '続ける前にキャプションを追加してください。',
  'Add a caption before posting.':
      '投稿する前にキャプションを追加してください。',
  'Add a caption or YouTube video title before posting.':
      '投稿する前にキャプションまたはYouTube動画のタイトルを追加してください。',
  'The TikTok caption must be no longer than 2,200 characters.':
      'TikTokのキャプションは2,200文字以内にしてください。',
  'The Instagram caption must be no longer than 2,200 characters.':
      'Instagramのキャプションは2,200文字以内にしてください。',
  'The Facebook caption must be no longer than 63,206 characters.':
      'Facebookのキャプションは63,206文字以内にしてください。',
  'The YouTube description must be no longer than 5,000 bytes. Shorten the caption before posting.':
      'YouTubeの説明は5,000バイト以内にしてください。投稿する前にキャプションを短くしてください。',
  'YouTube counts emoji and non-English letters as more than one each, so the limit fills faster than the letters you see.':
      'YouTubeでは絵文字や英語以外の文字を1文字につき複数として数えるため、見た目の文字数より早く上限に達します。',
  'Check that the caption matches your selected video before using it.':
      '使う前に、キャプションが選択した動画に合っているか確認してください。',
  'Reviewed':
      '確認済み',
  'AI-suggested keywords':
      'AIがおすすめするキーワード',
  'Templates':
      'テンプレート',
  'Loading templates...':
      'テンプレートを読み込み中...',
  'Load templates':
      'テンプレートを読み込む',
  'Insert caption':
      'キャプションを挿入',
  'YouTube description':
      'YouTubeの説明',
  'Instagram caption':
      'Instagramのキャプション',
  'Write a caption for this channel...':
      'このチャンネルのキャプションを入力...',
  'Back to writing':
      '入力に戻る',
  'Check the captions written without the video (all 4 channels)':
      '動画なしで書かれたキャプションを確認してください（4チャンネルすべて）',
  'AI captions for all 4 channels':
      '4チャンネルすべてのAIキャプション',
  'AI credits remaining':
      '残りのAIクレジット',
  'AI captions are available on Starter and above':
      'AIキャプションはStarter以上のプランで利用できます',
  'Writing style':
      '文体',
  'Style':
      'スタイル',
  'Tone':
      'トーン',
  'Length':
      '長さ',
  'Auto':
      '自動',
  'Friendly':
      '親しみやすい',
  'Fun / playful':
      '楽しい・遊び心',
  'Direct review':
      '率直なレビュー',
  'Soft sell':
      '控えめな販売',
  'Let AI match the clip':
      'AIがクリップに合わせる',
  'AI picks':
      'AIにおまかせ',
  'Short · 1–2 sentences':
      '短め・1～2文',
  'Longer · 3–4 sentences':
      '長め・3～4文',
  'Short':
      '短め',
  'Longer':
      '長め',
  'Match clip':
      'クリップに合わせる',
  'Sounds like:':
      '例：',
  'AI watches the clip and picks a tone that fits':
      'AIがクリップを見て、合ったトーンを選びます',
  '“Let me tell you about this one, it’s the one I use most.”':
      '「これを紹介させてください。私がいちばんよく使っているものです。」',
  '“Opened the box and couldn’t stop smiling.”':
      '「箱を開けたら、思わず笑顔になりました。」',
  '“Good: easy to carry. Not so good: the strap is a bit short.”':
      '「良い点：持ち運びやすい。いまひとつな点：ストラップが少し短い。」',
  '“If you’re looking for one, keep this in mind as an option.”':
      '「探しているなら、選択肢のひとつとして覚えておいてください。」',
  'Tone: {tone} · {length}':
      'トーン：{tone}・{length}',
  'For caption language: {language}':
      'キャプションの言語：{language}',
  'For {set} · caption language: {language}':
      '{set}・キャプションの言語：{language}',
  'Additional instructions (optional)':
      '追加の指示（任意）',
  'e.g. Keep it short / Focus on new customers':
      '例：短くまとめる／新規のお客様向けにする',
  'e.g. Use an honest sales tone / Make it playful / Focus on parents and children':
      '例：誠実な販売トーンにする／楽しい雰囲気にする／親子向けにする',
  'e.g. Product name, price, highlights, or topics to mention':
      '例：商品名、価格、おすすめポイント、触れてほしい話題',
  'Remember my writing edits':
      '自分の編集内容を覚える',
  'Remembered when you edit an AI caption and tap Next. Saved on this device for your account only, and sent as examples to an external AI provider each time you generate a caption.':
      'AIキャプションを編集して「次へ」をタップすると記憶されます。このアカウント専用としてこの端末に保存され、キャプションを生成するたびに例として外部のAIサービスに送信されます。',
  'Clear remembered examples':
      '記憶した例を消去',
  'Delete this example':
      'この例を削除',
  'Edit an AI caption and tap Next. Your examples will appear here.':
      'AIキャプションを編集して「次へ」をタップすると、ここに例が表示されます。',
  'Remembering is off. These examples are not sent to the AI.':
      '記憶はオフです。これらの例はAIに送信されません。',
  'Add my own example':
      '自分で例を追加',
  'Paste a caption you wrote yourself':
      '自分で書いたキャプションを貼り付けてください',
  'Hashtags, links, emails and phone numbers are removed before saving.':
      'ハッシュタグ、リンク、メールアドレス、電話番号は保存前に削除されます。',
  'Add example':
      '例を追加',
  'You can keep up to 3 examples. Delete one to add another.':
      '例は3つまで保存できます。追加するには1つ削除してください。',
  'This example is already saved.':
      'この例はすでに保存されています。',
  'Remembered when you edit an AI caption and tap Next. Kept with your account so every phone can use it, and sent as examples to an external AI provider each time you generate a caption.':
      'AIキャプションを編集して「次へ」をタップすると記憶されます。どの端末でも使えるようアカウントに保存され、キャプションを生成するたびに例として外部のAIサービスに送信されます。',
  'All 3 examples are pinned. New edits are not remembered until you unpin one.':
      '3つの例がすべて固定されています。固定を1つ解除するまで、新しい編集内容は記憶されません。',
  'Remembering is off. You can still add your own example below.':
      '記憶はオフです。下から自分で例を追加することはできます。',
  'Unpin':
      '固定を解除',
  'Could not load your writing style. Check your connection and try again.':
      '文体を読み込めませんでした。接続を確認して、もう一度お試しください。',
  'Couldn\'t save. You already have 30 saved styles (one per account and language).':
      '保存できませんでした。保存済みのスタイルがすでに30件あります（アカウントと言語ごとに1件）。',
  'Pin this example':
      'この例を固定',
  'Pinned examples are never replaced by new edits.':
      '固定した例は、新しい編集内容で置き換えられません。',
  'Save style':
      'スタイルを保存',
  'Saving style...':
      'スタイルを保存中...',
  'Could not remember your writing style. Please try again later.':
      '文体を記憶できませんでした。しばらくしてからもう一度お試しください。',
  'Could not save your style. Please try again.':
      'スタイルを保存できませんでした。もう一度お試しください。',
  'Let AI write':
      'AIに書いてもらう',
  'AI captions from your video':
      '動画からAIキャプションを作成',
  'Let AI write the caption':
      'AIにキャプションを書いてもらう',
  'Expand when you want AI help':
      'AIの手助けが必要なときに開く',
  'Collapse AI options':
      'AIオプションを閉じる',
  'Open to view the message':
      '開いてメッセージを表示',
  'Open to view your saved AI result':
      '開いて保存したAIの結果を表示',
  'Choose a video first. AI will watch and listen to it to write an opening line, search keywords and hashtags.':
      '先に動画を選んでください。AIが動画を見て聞き、書き出しの一文、検索キーワード、ハッシュタグを作成します。',
  'Loading AI credits...':
      'AIクレジットを読み込み中...',
  'Could not load AI credits.':
      'AIクレジットを読み込めませんでした。',
  'Reload AI credits':
      'AIクレジットを再読み込み',
  'Preparing captions...':
      'キャプションを準備中...',
  'Choose channels for AI':
      'AIに書いてもらうチャンネルを選択',
  'No AI credits remaining':
      'AIクレジットが残っていません',
  'Caption ready. Review the text before using it.':
      'キャプションができました。使う前にテキストを確認してください。',
  'Customize style and instructions':
      'スタイルと指示をカスタマイズ',
  'Choose a video first. AI will write a caption from what it sees and hears.':
      '先に動画を選んでください。AIが見て聞いた内容からキャプションを書きます。',
  'Could not check your plan access. Please try again.':
      'プランの利用権限を確認できませんでした。もう一度お試しください。',
  'AI captions are available on the Starter plan and above.':
      'AIキャプションはStarterプラン以上で利用できます。',
  'You edited the text while AI was working. Your writing has been kept.':
      'AIの処理中にテキストが編集されました。入力した内容はそのまま残しています。',
  'This clip set changed. Your text is kept. Reopen the clip set.':
      'このクリップセットは変更されました。テキストは残っています。クリップセットを開き直してください。',
  'AI did not return captions for all selected channels. Please try again later.':
      'AIが選択したすべてのチャンネルのキャプションを返しませんでした。しばらくしてからもう一度お試しください。',
  'Update the app or check your selected channels, then try generating captions again.':
      'アプリを更新するか、選択したチャンネルを確認してから、もう一度キャプションを生成してください。',
  'AI could not write a caption. Please try again.':
      'AIがキャプションを書けませんでした。もう一度お試しください。',
  'An error occurred while AI was writing a caption.':
      'AIがキャプションを書いている間にエラーが発生しました。',
  'The video file was not found on this device.':
      '動画ファイルがこの端末に見つかりませんでした。',
  'This video is too long for AI captions. Try a shorter video.':
      'この動画はAIキャプションには長すぎます。もっと短い動画でお試しください。',
  'The upload link expired. Retrying...':
      'アップロードリンクの有効期限が切れました。再試行しています...',
  'Could not connect to PostDee.':
      'PostDeeに接続できませんでした。',
  'An error occurred while loading templates.':
      'テンプレートの読み込み中にエラーが発生しました。',
  'Could not load templates. Please try again.':
      'テンプレートを読み込めませんでした。もう一度お試しください。',
  'See plans to use AI':
      'プランを見てAIを使う',
  'AI mode':
      'AIモード',
  'Standard · 1 credit/channel':
      'スタンダード・1クレジット/チャンネル',
  'Smart · 2 credits/channel':
      'スマート・2クレジット/チャンネル',
  'More natural wording, fewer mistakes. AI watches the whole clip; takes longer (usually up to 1 minute).':
      'より自然な表現で、ミスも少なくなります。AIがクリップ全体を見るため、時間がかかります（通常1分以内）。',
  'AI listens to your clip and looks at its frames, usually with a result within 30 seconds.':
      'AIがクリップの音声を聞き、フレームを見て、通常30秒以内に結果を出します。',
  'You can choose now. It applies once you subscribe to a plan.':
      '今すぐ選べます。プランに登録すると適用されます。',
  'AI is busy right now. No credits were used this time. Your text is unchanged. Please try again.':
      'AIが混み合っています。今回はクレジットを使用していません。テキストは変更されていません。もう一度お試しください。',
  'Your phone took longer than usual to prepare the clip. No credits were used this time. Try again or use Standard mode.':
      'スマートフォンでのクリップの準備に、いつもより時間がかかりました。今回はクレジットを使用していません。もう一度試すか、スタンダードモードを使ってください。',
  'Your phone took longer than usual to prepare the clip. No credits were used this time. Please try again.':
      'スマートフォンでのクリップの準備に、いつもより時間がかかりました。今回はクレジットを使用していません。もう一度お試しください。',
  'Cancelled. Your text is unchanged — no credits used.':
      'キャンセルしました。テキストは変更されていません。クレジットは使用していません。',
  'Cancelled. Your text is unchanged. {count} credit used.':
      'キャンセルしました。テキストは変更されていません。{count}クレジットを使用しました。',
  'Cancelled. Your text is unchanged. {count} credits used.':
      'キャンセルしました。テキストは変更されていません。{count}クレジットを使用しました。',
  'Cancelling now uses {count} credit':
      '今キャンセルすると{count}クレジットを使用します',
  'Cancelling now uses {count} credits':
      '今キャンセルすると{count}クレジットを使用します',
  'Cancelled. Your text is unchanged.':
      'キャンセルしました。テキストは変更されていません。',
  'The AI hasn\'t finished your caption. If you cancel, you won\'t get this caption and the credits are not returned.':
      'AIはまだキャプションを作成中です。キャンセルするとこのキャプションは受け取れず、クレジットも戻りません。',
  'Keep waiting':
      'このまま待つ',
  'Cancel and use {count} credit':
      'キャンセルして{count}クレジットを使用',
  'Cancel and use {count} credits':
      'キャンセルして{count}クレジットを使用',
  'Cancelling...':
      'キャンセル中…',
  'Couldn\'t prepare your video for Smart mode. Try again, or use Standard (1 credit) instead.':
      'スマートモード用に動画を準備できませんでした。もう一度試すか、代わりにスタンダード（1クレジット）を使ってください。',
  'Smart AI was busy, so the backup AI wrote this caption.':
      'スマートAIが混み合っていたため、予備のAIがこのキャプションを作成しました。',
  'Use Standard instead':
      '代わりにスタンダードを使う',
  'Smart mode is not available right now. No credits were used this time. Use Standard instead.':
      'スマートモードは現在利用できません。今回はクレジットを使用していません。代わりにスタンダードを使ってください。',
  'Preparing your clip for the AI':
      'AI用にクリップを準備中',
  'Sending your clip to the AI':
      'クリップをAIに送信中',
  'AI is writing your caption':
      'AIがキャプションを作成中',
  'Many people are using AI right now, so this may take a little longer.':
      '現在AIの利用が集中しているため、少し時間がかかる場合があります。',
  'Could not prepare the video for AI. Choose a shorter video and try again.':
      'AI用に動画を準備できませんでした。短い動画を選んでもう一度お試しください。',
  'AI took too long. Your original text is unchanged. Please try again.':
      'AIの処理に時間がかかりすぎました。元のテキストは変更されていません。もう一度お試しください。',
  'This month\'s AI credits are used up. Upgrade your plan or wait for the next monthly reset.':
      '今月のAIクレジットを使い切りました。プランをアップグレードするか、毎月のリセットまでお待ちください。',
  '{count} character':
      '{count}文字',
  '{count} characters':
      '{count}文字',
  'Add a {platform} caption before posting.':
      '投稿する前に{platform}のキャプションを追加してください。',
  'Remembered your writing style ({count}/3)':
      '文章のスタイルを記憶しました（{count}/3）',
  'Generate captions · {count} credit':
      'キャプションを生成 · {count}クレジット',
  'Generate captions · {count} credits':
      'キャプションを生成 · {count}クレジット',
  'Use all 4 captions':
      '4つのキャプションをすべて使う',
  'Use {count} caption':
      '{count}件のキャプションを使う',
  'Use {count} captions':
      '{count}件のキャプションを使う',
  'Check the captions written without the video ({count} channel)':
      '動画なしで作成されたキャプションを確認（{count}チャンネル）',
  'Check the captions written without the video ({count} channels)':
      '動画なしで作成されたキャプションを確認（{count}チャンネル）',
  'AI captions for {count} channel':
      '{count}チャンネルのAIキャプション',
  'AI captions for {count} channels':
      '{count}チャンネルのAIキャプション',
  'AI could not identify enough content. Try a video with clearer speech or visuals. Your original text is unchanged.':
      'AIが十分な内容を読み取れませんでした。音声や映像がはっきりした動画でお試しください。元のテキストは変更されていません。',
  'AI could not analyze the video. Your original text is unchanged. Please try again later.':
      'AIが動画を分析できませんでした。元のテキストは変更されていません。しばらくしてからもう一度お試しください。',
  'AI could not watch the video. Check the caption written without it before use.':
      'AIが動画を確認できませんでした。動画なしで作成されたキャプションを、使う前に確認してください。',
  'AI could not watch the video. This caption was written without it and may not match. Check and edit it before use.':
      'AIが動画を確認できませんでした。このキャプションは動画なしで作成されたため、内容が合わない場合があります。使う前に確認・編集してください。',
  'Video too long for some channels':
      '一部のチャンネルには長すぎる動画です',
  'This video is {duration} min long':
      'この動画の長さは{duration}分です',
  '{channel} accepts up to {limit} min':
      '{channel}は最大{limit}分までです',
  '{channels} can use the full video':
      '{channels}は動画全体を使えます',
  'Trim automatically':
      '自動でトリミング',
  'Keeps the start. The extra at the end is cut when you post.':
      '冒頭を残します。末尾の超過分は投稿するときにカットされます。',
  'Choose the section yourself':
      '自分で範囲を選ぶ',
  'Your original stays. Only the copy sent to these channels is trimmed.':
      '元の動画はそのまま残ります。これらのチャンネルに送るコピーだけがトリミングされます。',
  'Trim video to fit':
      '動画を長さに合わせてトリミング',
  'How to trim':
      'トリミング方法',
  'Slide to pick the section you want to post.':
      'スライドして投稿したい範囲を選んでください。',
  'This video is too long for 1 channel':
      'この動画は1チャンネルで長すぎます',
  'This video is too long for {count} channels':
      'この動画は{count}チャンネルで長すぎます',
  'Post one section':
      '1つの範囲を投稿',
  'Post the whole video':
      '動画全体を投稿',
  'Video too long? You have two options':
      '動画が長すぎるときは2つの方法があります',
  'Keeps one section that fits the channel.':
      'チャンネルに合う長さの範囲を1つ残します。',
  'Cuts the video into parts and sets up a post for every part in one go.':
      '動画を複数のパートに分け、すべてのパートの投稿を一度に設定します。',
  'Your original video stays as it is.':
      '元の動画はそのまま残ります。',
  'Choose video section':
      '動画の範囲を選択',
  'Start {start} · End {end}':
      '開始 {start} · 終了 {end}',
  'Using {length} of {limit} max':
      '最大{limit}のうち{length}を使用',
  'Start point':
      '開始位置',
  'End point':
      '終了位置',
  'Selected section':
      '選択した範囲',
  'Move start 1 frame earlier':
      '開始を1フレーム前へ',
  'Move start 1 frame later':
      '開始を1フレーム後ろへ',
  'Move end 1 frame earlier':
      '終了を1フレーム前へ',
  'Move end 1 frame later':
      '終了を1フレーム後ろへ',
  'This section does not fit {channel} yet. Adjust it and try again.':
      'この範囲はまだ{channel}に合いません。調整してもう一度お試しください。',
  'Use this section':
      'この範囲を使う',
  'Could not open the preview. You can still choose the section from the frames below.':
      'プレビューを開けませんでした。下のフレームから範囲を選ぶことはできます。',
  'Pause preview':
      'プレビューを一時停止',
  'Play this part':
      'このパートを再生',
  'Play this section':
      'この範囲を再生',
  'Use the same section for every channel':
      'すべてのチャンネルで同じ範囲を使う',
  'These channels cannot share one section.':
      'これらのチャンネルでは同じ範囲を共有できません。',
  'Trimmed to {length}':
      '{length}にトリミング済み',
  'Trimmed to {length} ({start}–{end})':
      '{length}にトリミング済み（{start}–{end}）',
  'Sends {start}–{end}':
      '{start}–{end}を送信',
  'Sends {start}–{end} ({length})':
      '{start}–{end}を送信（{length}）',
  'The cover frame is outside this section; the nearest frame in the section is used.':
      'カバーのフレームがこの範囲の外にあるため、範囲内で最も近いフレームを使用します。',
  'Could not trim the video. Nothing was uploaded. Try again.':
      '動画をトリミングできませんでした。何もアップロードされていません。もう一度お試しください。',
  'Could not prepare the video. Please try again.':
      '動画を準備できませんでした。もう一度お試しください。',
  'The chosen times are invalid. Choose them again.':
      '選択した時間が正しくありません。もう一度選んでください。',
  'The original video has changed. Choose the video again.':
      '元の動画が変更されています。動画をもう一度選んでください。',
  'Could not check the original video. Choose the video again.':
      '元の動画を確認できませんでした。動画をもう一度選んでください。',
  'The cut video came out faulty. Please try again.':
      'カットした動画に不具合がありました。もう一度お試しください。',
  'Choose {label}':
      '{label}を選択',
  'Use theme font':
      'テーマのフォントを使う',
  '{label} color':
      '{label}の色',
  '{label} font':
      '{label}のフォント',
  'Remove {label}':
      '{label}を削除',
  'Effects':
      'エフェクト',
  'Animated background':
      'アニメーション背景',
  'Fade in links':
      'リンクをフェードイン',
  'Gently animate the featured promotion':
      '注目のプロモーションに控えめな動きを付ける',
  'Floating stickers':
      '浮かぶステッカー',
  'None':
      'なし',
  'Hearts':
      'ハート',
  'Flowers':
      '花',
  'Sparkles':
      'キラキラ',
  'Images and background':
      '画像と背景',
  'Store description':
      'ショップの説明',
  'Background style':
      '背景スタイル',
  'Solid color':
      '単色',
  'Gradient':
      'グラデーション',
  'Background color':
      '背景色',
  'Gradient end color':
      'グラデーションの終了色',
  'Add a background image before publishing':
      '公開する前に背景画像を追加してください',
  'Background dimming {percent}%':
      '背景の暗さ {percent}%',
  'Button colors and shape':
      'ボタンの色と形',
  'Content area color':
      'コンテンツ部分の色',
  'Button shape':
      'ボタンの形',
  'Rounded':
      '角丸',
  'Pill':
      'ピル型',
  'Featured promotion':
      '注目のプロモーション',
  'Featured promotion heading':
      '注目のプロモーションの見出し',
  'Set the featured promotion from a link\'s menu':
      '注目のプロモーションはリンクのメニューから設定できます',
  'More customization':
      'その他のカスタマイズ',
  'Your theme is kept. Subscribe to a paid plan to use it again. You can still edit text and images.':
      'テーマは保存されています。もう一度使うには有料プランに登録してください。テキストと画像は引き続き編集できます。',
  'Changing the theme resets colors and fonts. Your text, images and links are kept.':
      'テーマを変更すると色とフォントがリセットされます。テキスト、画像、リンクはそのまま残ります。',
  'Apply to draft':
      '下書きに適用',
  'Choose a color':
      '色を選択',
  'Color #{hex}':
      '色 #{hex}',
  'Hue':
      '色相',
  'Saturation':
      '彩度',
  'Brightness':
      '明るさ',
  'Use this color':
      'この色を使う',
  'Your store':
      'あなたのショップ',
  'Open link':
      'リンクを開く',
  'Choose a channel below':
      '下でチャンネルを選んでください',
  'Add a link to see a preview':
      'リンクを追加するとプレビューが表示されます',
  'Create a store page with PostDee':
      'PostDeeでショップページを作成',
  'Could not save your draft\'s images yet. Please try again later.':
      '下書きの画像をまだ保存できませんでした。しばらくしてからもう一度お試しください。',
  'Could not load the preview image. Open the menu and tap “Check website status” to try again.':
      'プレビュー画像を読み込めませんでした。メニューを開いて「Webサイトのステータスを確認」をタップし、もう一度お試しください。',
  'Could not save your draft\'s images yet. Please try again before changing an image.':
      '下書きの画像をまだ保存できませんでした。画像を変更する前にもう一度お試しください。',
  'You can show up to 20 links.':
      '表示できるリンクは最大20件です。',
  'You can show up to 50 links.':
      '表示できるリンクは最大50件です。',
  'Add a background image or choose a solid background before publishing.':
      '公開する前に、背景画像を追加するか単色の背景を選んでください。',
  'This link is invalid. Please remove it and add it again.':
      'このリンクは無効です。削除してからもう一度追加してください。',
  'Published, but the draft could not be saved on this device. Please save the draft again.':
      '公開しましたが、下書きをこの端末に保存できませんでした。もう一度下書きを保存してください。',
  'Undo':
      '元に戻す',
  'Could not upload the logo. Please try again. Your previous image has been kept.':
      'ロゴをアップロードできませんでした。もう一度お試しください。以前の画像はそのまま残っています。',
  'Enter a button label with 1–80 characters.':
      'ボタンのラベルを1〜80文字で入力してください。',
  'Enter a link starting with https:// or http://, an email, or a phone number (7–15 digits, no spaces or dashes).':
      'https://またはhttp://で始まるリンク、メールアドレス、または電話番号（7〜15桁、スペースやハイフンなし）を入力してください。',
  'Choose an image no larger than 20 MB.':
      '20 MB以下の画像を選んでください。',
  'This image is too detailed. Please choose another.':
      'この画像は細かすぎます。別の画像を選んでください。',
  'Could not upload the image. Please try again. Your previous image has been kept.':
      '画像をアップロードできませんでした。もう一度お試しください。以前の画像はそのまま残っています。',
  'Could not open this image. Please choose another image.':
      'この画像を開けませんでした。別の画像を選んでください。',
  'Could not save the logo. Please try again.':
      'ロゴを保存できませんでした。もう一度お試しください。',
  'Type and fine lines':
      '文字と細い線',
  'Lavender bands':
      'ラベンダーの帯',
  'Simple featured image':
      'シンプルなメイン画像',
  'White paper notebook':
      '白い紙のノート',
  'Fine line rails':
      '細いライン',
  'Pebble grid':
      '小石のグリッド',
  'Airy gallery':
      'ゆったりギャラリー',
  'Daily poster':
      'デイリーポスター',
  'Pocket window':
      'ポケットウィンドウ',
  'Note collage':
      'メモのコラージュ',
  'Side ribbons':
      'サイドリボン',
  'Simple steps':
      'シンプルなステップ',
  'Plain paper ticket':
      'シンプルな紙のチケット',
  'Picture frame arch':
      '額縁のアーチ',
  'Open glass shelves':
      'ガラスのオープン棚',
  'Layered torn paper':
      '重ねた破れ紙',
  'Studio seal':
      'スタジオの印章',
  'Fine branches':
      '繊細な枝',
  'Simple scalloped edge':
      'シンプルなスカラップ',
  'Signature card':
      'サインカード',
  'Minimal':
      'ミニマル',
  'Mint clay':
      'ミントのクレイ',
  'Peach clay':
      'ピーチのクレイ',
  'Soft clouds':
      'やわらかな雲',
  'Sand clay':
      'サンドのクレイ',
  'Folded paper':
      '折り紙',
  'Paper stage':
      '紙のステージ',
  'Paper ribbon':
      '紙のリボン',
  'Lavender glass':
      'ラベンダーガラス',
  'Misty glass':
      'ミストガラス',
  'Sage glass':
      'セージガラス',
  'Night chrome':
      'ナイトクローム',
  'Low-poly dawn':
      'ローポリの夜明け',
  'Zen garden':
      '枯山水',
  'Wooden toy blocks':
      '木の積み木',
  'Parcel stack':
      '積み重ねた小包',
  'Glazed tiles':
      '釉薬タイル',
  'Pop shapes':
      'ポップな図形',
  'Neon night':
      'ネオンナイト',
  'Raw concrete':
      '打ちっぱなしコンクリート',
  'Terrazzo steps':
      'テラゾーのステップ',
  'Cartoon':
      'カートゥーン',
  'Doodle shop':
      '落書きショップ',
  'Comic panels':
      'マンガのコマ',
  'Little tag buddy':
      '小さなタグの相棒',
  'Sticker sheet':
      'ステッカーシート',
  'Chalkboard':
      '黒板',
  'Street shopfront':
      '街の店先',
  'Chat bubbles':
      'チャットの吹き出し',
  'Signposts':
      '道しるべ',
  'Crayon sky':
      'クレヨンの空',
  'Cartoon rocket':
      'カートゥーンロケット',
  'Puppet stage':
      '人形劇の舞台',
  'Corkboard':
      'コルクボード',
  'Treasure map':
      '宝の地図',
  'Party bunting':
      'パーティーガーランド',
  'Jigsaw':
      'ジグソーパズル',
  'Pixel landscape':
      'ピクセルの風景',
  'Rainy day':
      '雨の日',
  'Hot-air balloons':
      '熱気球',
  'Under the sea':
      '海の中',
  'Tiny town':
      '小さな町',
  'Gold leaf':
      '金箔',
  'White marble':
      '白い大理石',
  'Thai gold pattern':
      'タイの金模様',
  'Art Deco':
      'アールデコ',
  'Cut emerald':
      'エメラルドカット',
  'Pearl strands':
      'パールの連なり',
  'Wine velvet':
      'ワインベルベット',
  'Champagne bubbles':
      'シャンパンの泡',
  'Guilloche engraving':
      'ギョーシェ彫り',
  'Rose gold':
      'ローズゴールド',
  'Midnight stars':
      '真夜中の星',
  'Gold-veined onyx':
      '金脈のオニキス',
  'Silk ribbon':
      'シルクのリボン',
  'Crystal':
      'クリスタル',
  'Damask':
      'ダマスク',
  'Golden palms':
      '黄金のヤシ',
  'Spotlight':
      'スポットライト',
  'Colonnade':
      '列柱',
  'Hand-stitched leather':
      '手縫いのレザー',
  'Sapphire waves':
      'サファイアの波',
  'Cute / Pastel':
      'キュート / パステル',
  'Nature / Warm':
      'ナチュラル / ウォーム',
  'Luxury / Premium':
      'ラグジュアリー / プレミアム',
  'Premium':
      'プレミアム',
  'Bright / Creative':
      'ブライト / クリエイティブ',
  'Shop':
      'ショップ',
  'Pastel':
      'パステル',
  'Pastel pink':
      'パステルピンク',
  'Flower garden':
      '花の庭',
  'Shop cards':
      'ショップカード',
  'Cherry scalloped frame':
      'チェリーのスカラップフレーム',
  'Sticker notebook':
      'ステッカーノート',
  'Candy window':
      'キャンディウィンドウ',
  'Heart letter':
      'ハートの手紙',
  'Marshmallow steps':
      'マシュマロのステップ',
  'Pink notebook':
      'ピンクのノート',
  'Thin ribbons':
      '細いリボン',
  'Pastel picnic grid':
      'パステルのピクニックグリッド',
  'Color pair friends':
      '仲良しカラーペア',
  'Torn edge letter':
      '破れた縁の手紙',
  'Bow gift card':
      'リボンのギフトカード',
  'Bakery ticket':
      'ベーカリーのチケット',
  'Cotton cloud mirror':
      '綿雲のミラー',
  'Sweet postcard':
      'スイートなポストカード',
  'Doll gallery':
      'ドールギャラリー',
  'Candy poster':
      'キャンディポスター',
  'Heart seal':
      'ハートの印章',
  'Flower petal garden':
      '花びらの庭',
  'Sugar gem arch':
      'シュガージェムのアーチ',
  'Gift card rails':
      'ギフトカードのライン',
  'Olive garden':
      'オリーブの庭',
  'Greenhouse':
      '温室',
  'Fiber paper':
      '繊維紙',
  'Morning garden picture':
      '朝の庭の絵',
  'Clay pot card':
      '植木鉢のカード',
  'Leaf gallery':
      '葉のギャラリー',
  'Craft journal':
      'クラフトジャーナル',
  'Wooden desk colors':
      '木の机の色',
  'Pressed leaf notebook':
      '押し葉のノート',
  'Leaf collage':
      '葉のコラージュ',
  'Grass stem rails':
      '草の茎のライン',
  'Garden basket scallops':
      'ガーデンバスケットのスカラップ',
  'Layered wooden steps':
      '重なる木のステップ',
  'Garden veranda arch':
      '庭のベランダアーチ',
  'Linen window':
      'リネンのウィンドウ',
  'Flower shelf grid':
      '花棚のグリッド',
  'Forest poster':
      '森のポスター',
  'Leaf seal':
      '葉の印章',
  'Wreath ribbon':
      'リースのリボン',
  'Herbal tea ticket':
      'ハーブティーのチケット',
  'Gold seal':
      '金の印章',
  'Silver signature card':
      'シルバーのサインカード',
  'Monochrome gallery':
      'モノクロギャラリー',
  'Emerald room picture':
      'エメラルドの部屋の絵',
  'Gold editorial':
      'ゴールドのエディトリアル',
  'Jewel box grid':
      '宝石箱のグリッド',
  'Velvet steps':
      'ベルベットのステップ',
  'Black studio poster':
      '黒いスタジオのポスター',
  'Wine color pair':
      'ワインカラーのペア',
  'Ink collage':
      'インクのコラージュ',
  'Monogram rails':
      'モノグラムのライン',
  'Champagne ribbons':
      'シャンパンのリボン',
  'Pearl scallops':
      'パールのスカラップ',
  'Torn marble paper':
      '破れたマーブル紙',
  'Brass arch':
      '真鍮のアーチ',
  'Jewelry window':
      'ジュエリーウィンドウ',
  'Premium album mirror':
      'プレミアムアルバムのミラー',
  'Premium notebook':
      'プレミアムノート',
  'Onyx night garden':
      'オニキスの夜の庭',
  'Platinum ticket':
      'プラチナチケット',
  'Yellow pop poster':
      'イエローのポップポスター',
  'Color block window':
      'カラーブロックのウィンドウ',
  'Retro ticket':
      'レトロチケット',
  'Sunday pop colors':
      '日曜日のポップカラー',
  'Vivid typography':
      '鮮やかなタイポグラフィ',
  'Stacked poster steps':
      '積み重ねポスターのステップ',
  'Yellow studio rails':
      'イエロースタジオのライン',
  'Marker notebook':
      'マーカーのノート',
  'Playful color collage':
      '遊び心あるカラーコラージュ',
  'Blue featured image':
      'ブルーのメイン画像',
  'Torn paper ink frame':
      '破れ紙とインクのフレーム',
  'Comic window':
      'マンガのウィンドウ',
  'Neon mirror':
      'ネオンミラー',
  'Playful color arch':
      '遊び心あるカラーアーチ',
  'Vivid color gallery':
      '鮮やかなカラーギャラリー',
  'Modern scalloped edge':
      'モダンなスカラップ',
  'Orange seal':
      'オレンジの印章',
  'Pop ring garden':
      'ポップなリングの庭',
  'Color patch ribbon':
      'カラーパッチのリボン',
  'Contrast color card':
      'コントラストカラーのカード',
  'Drag the image to position your logo in the circle':
      '画像をドラッグして、円の中にロゴを配置してください',
  'Adjust logo':
      'ロゴを調整',
  'Drag to reposition. Pinch or use the slider to zoom.':
      'ドラッグして位置を調整します。ピンチ操作またはスライダーで拡大・縮小できます。',
  'Zoom {scale}×':
      'ズーム {scale}×',
  'Saving…':
      '保存中…',
  'Use this logo':
      'このロゴを使う',
  'Choose a logo':
      'ロゴを選択',
  'Search app or country':
      'アプリまたは国を検索',
  'No matching logos':
      '一致するロゴがありません',
  'Page preview. Scroll to see more.':
      'ページのプレビュー。スクロールすると続きが見られます。',
  'Removed “{label}” from the draft.':
      '「{label}」を下書きから削除しました。',
  '{count}/{limit} links shown • Hidden links also count toward your plan\'s limit.':
      '{count}/{limit}件のリンクを表示中 • 非表示のリンクもプランの上限に含まれます。',
  '{count}/{limit} links shown. Hidden links also count toward your plan\'s limit.':
      '{count}/{limit}件のリンクを表示中。非表示のリンクもプランの上限に含まれます。',
  'All your links are kept. Your plan shows up to {limit} links: hide the extra ones before you publish again. Your live website stays as it is.':
      'リンクはすべて保存されています。現在のプランで表示できるリンクは最大{limit}件です。もう一度公開する前に、超過分を非表示にしてください。公開中のウェブサイトはそのままです。',
  'Reorder {label}':
      '{label}を並べ替え',
  'Show link {label}':
      'リンク{label}を表示',
  'This theme needs a paid plan':
      'このテーマには有料プランが必要です',
  'Preview this theme. Subscribe to Starter, Pro or Business to apply it.':
      'このテーマをプレビューできます。適用するにはStarter、Pro、またはBusinessに登録してください。',
  'Check my plan again':
      'プランをもう一度確認',
  'View plans':
      'プランを見る',
  '{name} · {count} themes':
      '{name} · {count}テーマ',
  '{theme} is kept · Using Minimal until you subscribe.':
      '{theme}は保存されています · 登録するまではミニマルを使用します。',
  'Currently using {theme}':
      '現在{theme}を使用中',
  'Preview before applying':
      '適用前にプレビュー',
  'Update':
      '更新',
  'Publish':
      '公開',
  'TikTok Direct Post is not available right now. No video was sent to TikTok. Send it to TikTok as a draft instead.':
      '現在TikTokの直接投稿は利用できません。TikTokに動画は送信されていません。代わりにTikTokの下書きとして送信してください。',
  'Could not load your posts. Please try again.':
      '投稿を読み込めませんでした。もう一度お試しください。',
  'Search caption or post ID':
      'キャプションまたは投稿IDで検索',
  'Status':
      'ステータス',
  'All statuses':
      'すべてのステータス',
  'Waiting / Sending':
      '待機中 / 送信中',
  'Result unknown':
      '結果不明',
  'Channel':
      'チャンネル',
  'Created date':
      '作成日',
  'All dates':
      'すべての日付',
  'Last 7 days':
      '過去7日間',
  'Last 30 days':
      '過去30日間',
  'No posts match your filters':
      '条件に一致する投稿はありません',
  'Loading posts':
      '投稿を読み込み中',
  'Loading older posts':
      '以前の投稿を読み込み中',
  'Could not load older posts.':
      '以前の投稿を読み込めませんでした。',
  'Loading post details':
      '投稿の詳細を読み込み中',
  'Post details':
      '投稿の詳細',
  'Could not load this post. Please try again when you are online.':
      'この投稿を読み込めませんでした。オンラインのときにもう一度お試しください。',
  'This post was not found in your account. It may have been canceled or removed.':
      'この投稿はアカウント内に見つかりませんでした。キャンセルまたは削除された可能性があります。',
  'This post is not available in your account. It may have been canceled or removed.':
      'この投稿はアカウントで利用できません。キャンセルまたは削除された可能性があります。',
  'Could not refresh. Showing previous information.':
      '更新できませんでした。以前の情報を表示しています。',
  'Created':
      '作成日時',
  'Waiting to send':
      '送信待ち',
  'Post again to failed channels':
      '失敗したチャンネルにもう一度投稿',
  'Keeps your caption. Choose the video again.':
      'キャプションはそのまま残ります。動画をもう一度選んでください。',
  'Your paid plan expired before the scheduled time, so this post was not sent. Renew your plan and create a new post.':
      '予約時刻より前に有料プランの期限が切れたため、この投稿は送信されませんでした。プランを更新して、新しい投稿を作成してください。',
  'Could not post to this channel. Please try again later.':
      'このチャンネルに投稿できませんでした。しばらくしてからもう一度お試しください。',
  'TikTok did not accept this video file (frame rate). Save it again from your editing app, then try again.':
      'TikTokがこの動画ファイルを受け付けませんでした（フレームレート）。編集アプリで保存し直してから、もう一度お試しください。',
  'TikTok publishing options changed. Review the account and publishing settings before trying again.':
      'TikTokの投稿オプションが変更されました。もう一度試す前に、アカウントと投稿設定を確認してください。',
  'TikTok publishing options could not be checked. No video was sent to TikTok. Review the settings before trying again.':
      'TikTokの投稿オプションを確認できませんでした。TikTokに動画は送信されていません。もう一度試す前に設定を確認してください。',
  'The result could not be confirmed. Check the channel before trying again.':
      '結果を確認できませんでした。もう一度試す前にチャンネルを確認してください。',
  'Could not prepare the video. Please try again later.':
      '動画を準備できませんでした。しばらくしてからもう一度お試しください。',
  'YouTube descriptions cannot contain < or >. Edit the caption before posting.':
      'YouTubeの説明には < や > を使えません。投稿する前にキャプションを編集してください。',
  'The caption is too long for YouTube. Shorten it before posting.':
      'キャプションがYouTubeには長すぎます。投稿する前に短くしてください。',
  'Instagram captions must not exceed 2200 characters. Shorten the caption before posting.':
      'Instagramのキャプションは2200文字以内にしてください。投稿する前に短くしてください。',
  'Facebook captions must not exceed 63206 characters. Shorten the caption before posting.':
      'Facebookのキャプションは63206文字以内にしてください。投稿する前に短くしてください。',
  'Captions must not exceed {count} characters. Shorten the caption before posting.':
      'キャプションは{count}文字以内にしてください。投稿する前に短くしてください。',
  'Could not open the post link.':
      '投稿のリンクを開けませんでした。',
  'Open in {platform}':
      '{platform}で開く',
  'Reason':
      '理由',
  'How to check this channel':
      'このチャンネルの確認方法',
  'Post link':
      '投稿のリンク',
  'Post ID':
      '投稿ID',
  'Could not post now. Please try again.':
      '今すぐ投稿できませんでした。もう一度お試しください。',
  'Scheduled post not found. Return to All posts to check.':
      '予約投稿が見つかりません。「すべての投稿」に戻って確認してください。',
  'Posting is temporarily unavailable. Please try again later.':
      '現在、投稿を一時的に利用できません。しばらくしてからもう一度お試しください。',
  'Post now?':
      '今すぐ投稿しますか？',
  'This post will be sent to all selected channels immediately.':
      'この投稿は、選択したすべてのチャンネルにすぐに送信されます。',
  'This post will not be sent and will leave your calendar.':
      'この投稿は送信されず、カレンダーから削除されます。',
  'Could not check if this post was canceled. It may still be sent. Refresh when you are online.':
      'この投稿がキャンセルされたか確認できませんでした。まだ送信される可能性があります。オンラインのときに更新してください。',
  'The post status has changed. Showing the latest information.':
      '投稿のステータスが変わりました。最新の情報を表示しています。',
  'Not canceled. This post is still scheduled and will be sent. Please try again.':
      'キャンセルされていません。この投稿はまだ予約済みで、送信されます。もう一度お試しください。',
  'Check {platform} before posting again':
      'もう一度投稿する前に{platform}を確認',
  'Check this channel before posting again.\n\n1. Open this channel\'s app and see if the video is already there.\n2. Check that the account is still connected. If there is a warning about the video, save it again from your editing app.\n3. If you post again, choose only the channels that failed.\n\nNothing is sent from this screen. Choosing a channel that already succeeded creates a duplicate.':
      'もう一度投稿する前に、このチャンネルを確認してください。\n\n1. このチャンネルのアプリを開き、動画がすでに投稿されていないか確認してください。\n2. アカウントがまだ連携済みか確認してください。動画について警告が出ている場合は、編集アプリで保存し直してください。\n3. もう一度投稿する場合は、失敗したチャンネルだけを選んでください。\n\nこの画面からは何も送信されません。すでに成功したチャンネルを選ぶと、重複して投稿されます。',
  'Check connections':
      '連携を確認',
  'The video preview is not ready. Please refresh the status and try again.':
      '動画のプレビューの準備ができていません。ステータスを更新してもう一度お試しください。',
  'This post\'s video':
      'この投稿の動画',
  'Preview unavailable':
      'プレビューを表示できません',
  'App copy removed':
      'アプリ内のコピーは削除済み',
  'Video and cover files were removed from PostDee (kept for 7 days after the post finished).':
      '動画とカバー画像のファイルはPostDeeから削除されました（投稿完了後7日間保存）。',
  'Watch it on the posted channels below.':
      '下記の投稿先チャンネルで視聴できます。',
  'View this post\'s video':
      'この投稿の動画を見る',
  'Refresh status':
      'ステータスを更新',
  'Last checked':
      '最終確認',
  'No caption':
      'キャプションなし',
  'Posting channels':
      '投稿先チャンネル',
  'No channel information':
      'チャンネル情報がありません',
  'You switched PostDee accounts. Please reopen Templates.':
      'PostDeeアカウントが切り替わりました。テンプレートを開き直してください。',
  'Template not saved':
      'テンプレートは保存されていません',
  'Save this text before you leave?':
      '移動する前にこのテキストを保存しますか？',
  'Save and leave':
      '保存して移動',
  'Templates are still loading. Please wait before saving.':
      'テンプレートを読み込み中です。保存する前にお待ちください。',
  'Enter a template name and text before saving.':
      '保存する前にテンプレート名とテキストを入力してください。',
  'Could not save the template. Please try again.':
      'テンプレートを保存できませんでした。もう一度お試しください。',
  'Delete this template?':
      'このテンプレートを削除しますか？',
  'Could not delete the template. Please try again.':
      'テンプレートを削除できませんでした。もう一度お試しください。',
  'Check again':
      'もう一度確認',
  'Sending...':
      '送信中...',
  'New template':
      '新しいテンプレート',
  'Template name':
      'テンプレート名',
  'e.g. Free shipping promo':
      '例：送料無料キャンペーン',
  'Template text':
      'テンプレートのテキスト',
  'Text you reuse in captions':
      'キャプションで繰り返し使うテキスト',
  'Save template':
      'テンプレートを保存',
  'Saved templates':
      '保存済みテンプレート',
  'No saved templates yet':
      '保存済みのテンプレートはまだありません',
  'Save text you use often above,\nthen add it when you create a post.':
      'よく使うテキストを上で保存しておくと、\n投稿の作成時に追加できます。',
  'Delete template':
      'テンプレートを削除',
  'Save caption':
      'キャプションを保存',
  'Caption saved':
      'キャプションを保存しました',
  'You can edit the caption until 1 minute before the posting time. Editing uses no credits.':
      'キャプションは投稿時刻の1分前まで編集できます。編集にクレジットは使いません。',
  'You can edit the caption until {minutes} minutes before the posting time. Editing uses no credits.':
      'キャプションは投稿時刻の{minutes}分前まで編集できます。編集にクレジットは使いません。',
  'The post credit for this channel was returned.':
      'このチャンネルの投稿クレジットは返却されました。',
  'It is too close to the scheduled time to edit the caption.':
      '予約時刻が近すぎるため、キャプションを編集できません。',
  'This post has started sending or was canceled. Its caption cannot be edited.':
      'この投稿は送信が始まったか、キャンセルされました。キャプションは編集できません。',
  'The post changed. Load its latest information before editing again.':
      '投稿が変更されました。最新の情報を読み込んでから、もう一度編集してください。',
  'The caption does not meet the channel rules. Check the text and try again.':
      'キャプションがチャンネルのルールに合っていません。テキストを確認して、もう一度お試しください。',
  'Could not save the caption. Please try again.':
      'キャプションを保存できませんでした。もう一度お試しください。',
  'Could not load the post. Please try again.':
      '投稿を読み込めませんでした。もう一度お試しください。',
  'Load latest':
      '最新を読み込む',
  'Discard changes?':
      '変更を破棄しますか？',
  'Your caption changes have not been saved.':
      'キャプションの変更は保存されていません。',
  'Discard changes':
      '変更を破棄',
  'Use title from caption':
      'キャプションからタイトルを使う',
  'Title from caption':
      'キャプションからのタイトル',
  'Add a caption for this channel.':
      'このチャンネルのキャプションを追加してください。',
  'Not sent: your plan does not cover this account. Upgrade, or switch to this account on the Connect channels screen, then post again.':
      '未送信：ご利用のプランはこのアカウントに対応していません。アップグレードするか、「チャンネルを連携」画面でこのアカウントに切り替えてから、もう一度投稿してください。',
  'Notifications':
      '通知',
  'Notification':
      '通知',
  'Mark all as read':
      'すべて既読にする',
  'View all posts':
      'すべての投稿を見る',
  'Notifications this phone received in the last 30 days':
      'このスマートフォンが過去30日間に受信した通知',
  'No notifications':
      '通知はありません',
  'Post delivery results received on this device will appear here.':
      'このデバイスで受信した投稿の配信結果がここに表示されます。',
  'Video delivered':
      '動画を配信しました',
  'Your video was sent to the selected channels. Tap to view the result.':
      '選択したチャンネルに動画を送信しました。タップして結果を確認してください。',
  'Video partially delivered':
      '一部のチャンネルに動画を配信しました',
  'Your video could not be sent to some channels. Tap for details.':
      '一部のチャンネルに動画を送信できませんでした。タップして詳細を確認してください。',
  'Video delivery failed':
      '動画の配信に失敗しました',
  'Your video could not be sent to the selected channels. Tap for details.':
      '選択したチャンネルに動画を送信できませんでした。タップして詳細を確認してください。',
  'The PostDee team replied':
      'PostDeeチームから返信がありました',
  'Tap to read the reply in your support chat.':
      'タップしてサポートチャットで返信を確認してください。',
  'New message for the PostDee team':
      'PostDeeチーム宛ての新しいメッセージ',
  'Open the admin console to read and reply.':
      '管理コンソールを開いて確認・返信してください。',
  'Home':
      'ホーム',
  'Calendar':
      'カレンダー',
  'Store link':
      'ストアリンク',
  'Account':
      'アカウント',
  'Profile':
      'プロフィール',
  'Profile link':
      'プロフィールリンク',
  'Upload':
      'アップロード',
  'User account':
      'ユーザーアカウント',
  'Language':
      '言語',
  'Change language':
      '言語を変更',
  'Choose the app language':
      'アプリの言語を選択',
  'Hello':
      'こんにちは',
  'Loading...':
      '読み込み中...',
  'Loading':
      '読み込み中',
  'Try again':
      'もう一度試す',
  'Retry':
      '再試行',
  'Next':
      '次へ',
  'Skip':
      'スキップ',
  'Get started':
      'はじめる',
  'Save':
      '保存',
  'Done':
      '完了',
  'Continue':
      '続ける',
  'Confirm':
      '確認',
  'Delete':
      '削除',
  'Open':
      '開く',
  'Copy':
      'コピー',
  'Copied':
      'コピーしました',
  'View all':
      'すべて見る',
  'Sign in to PostDee':
      'PostDeeにログイン',
  'Sign in with Google':
      'Googleでログイン',
  'Sign in with Apple':
      'Appleでログイン',
  'Sign in with email':
      'メールでログイン',
  'Signing in...':
      'ログイン中...',
  'Sign out':
      'ログアウト',
  'PostDee is temporarily unavailable. Please try again later.':
      'PostDeeは一時的に利用できません。しばらくしてからもう一度お試しください。',
  'The request took too long. Please try again.':
      'リクエストに時間がかかりすぎました。もう一度お試しください。',
  'Cannot connect to PostDee. Check your internet connection and try again.':
      'PostDeeに接続できません。インターネット接続を確認して、もう一度お試しください。',
  'Please sign in again and retry.':
      'もう一度ログインしてから再試行してください。',
  'Too many requests. Wait a moment and try again.':
      'リクエストが多すぎます。少し待ってから、もう一度お試しください。',
  'Could not complete the action. Please try again.':
      '操作を完了できませんでした。もう一度お試しください。',
  'Not enough post credits for the selected channels. Each channel uses 1 credit. Choose fewer channels or check your plan on the Account tab.':
      '選択したチャンネルに対して投稿クレジットが足りません。1チャンネルにつき1クレジットを使います。チャンネルを減らすか、「アカウント」タブでプランを確認してください。',
  'Step {current} of {total}':
      'ステップ{current}/{total}',
  'Connect your channels once':
      'チャンネルの連携は一度だけ',
  'Connect TikTok, YouTube Shorts, Instagram Reels, and Facebook Page Reels without switching between apps.':
      'アプリを切り替えずに、TikTok、YouTube Shorts、Instagram Reels、Facebookページのリールを連携できます。',
  'One video. Every channel.':
      '動画は1本、投稿先はすべて',
  'Choose one video and send it to all your channels, with AI to help write captions.':
      '動画を1本選んで、すべてのチャンネルに送信。キャプション作成はAIがお手伝いします。',
  'Plan posts in one place':
      '投稿の計画をひとつの場所で',
  'Plan posts in your calendar and check delivery status for each channel in one place.':
      'カレンダーで投稿を計画し、チャンネルごとの配信状況をひとつの場所で確認できます。',
  'Post once. Sell everywhere.':
      '一度の投稿で、どこでも販売',
  'Post one video to TikTok, Shorts,\nReels and Facebook at once.':
      '1本の動画をTikTok、Shorts、\nReels、Facebookへ一度に投稿。',
  'One account works on the web and in the mobile app.':
      '1つのアカウントで、ウェブとモバイルアプリの両方を使えます。',
  'New to PostDee? Use the buttons above. It is free to start.':
      'アカウントをお持ちでない方も、上のボタンから始められます。無料で使い始められます。',
  'Sign in or sign up for free':
      'ログインまたは無料登録',
  'Back to home page':
      'トップページへ戻る',
  'Post one video to TikTok, Shorts, Reels, Facebook and Threads at once.':
      '1本の動画をTikTok、Shorts、Reels、Facebook、Threadsへ一度に投稿。',
  'Trouble signing in? Write to us at ':
      'ログインできない場合のお問い合わせ先：',
  'Could not open your mail app. Write to us at {email}.':
      'メールアプリを開けませんでした。{email} までご連絡ください。',
  'Trimming clips and buying plans happen in the mobile app.':
      'クリップの編集とプランの購入はモバイルアプリで行えます。',
  'Get the app on Google Play':
      'Google Playでアプリを入手',
  'By continuing you accept our ':
      '続行すると、次に同意したものとみなされます：',
  '\nand ':
      '\nおよび',
  'Email':
      'メールアドレス',
  'Password':
      'パスワード',
  'At least 6 characters':
      '6文字以上',
  'Create an account with email':
      'メールでアカウントを作成',
  'Create account':
      'アカウントを作成',
  'Sign in':
      'ログイン',
  'Forgot password?':
      'パスワードをお忘れですか？',
  'Show password':
      'パスワードを表示',
  'Hide password':
      'パスワードを隠す',
  'Press back again to exit':
      'もう一度戻るを押すとアプリを終了します',
  'Already have an account? Sign in':
      'アカウントをお持ちの方はログイン',
  'New to PostDee? Create an account':
      'PostDeeを初めてご利用ですか？アカウントを作成',
  'Google sign-in is not supported on this device. Please sign in with email.':
      'このデバイスはGoogleでのログインに対応していません。メールでログインしてください。',
  'Enter a valid email address.':
      '有効なメールアドレスを入力してください。',
  'Your password must have at least 6 characters.':
      'パスワードは6文字以上にしてください。',
  'This is taking too long. Please try again.':
      '時間がかかりすぎています。もう一度お試しください。',
  'Could not complete the request. Check your internet connection and try again.':
      'リクエストを完了できませんでした。インターネット接続を確認して、もう一度お試しください。',
  'Google is taking too long to respond. Please try again or sign in with email.':
      'Googleからの応答に時間がかかっています。もう一度試すか、メールでログインしてください。',
  'Sign-in is taking too long. Check your internet connection and try again.':
      'ログインに時間がかかっています。インターネット接続を確認して、もう一度お試しください。',
  'Could not sign in. Please try again.':
      'ログインできませんでした。もう一度お試しください。',
  'Incorrect email or password. New to PostDee? Tap Create an account below.':
      'メールアドレスまたはパスワードが正しくありません。PostDeeを初めてご利用の場合は、下の「アカウントを作成」をタップしてください。',
  'This email already has an account. Sign in instead, or tap Forgot password if you do not remember it.':
      'このメールアドレスのアカウントはすでにあります。ログインするか、パスワードを忘れた場合は「パスワードをお忘れですか？」をタップしてください。',
  'This password is too weak. Choose a longer password.':
      'このパスワードは弱すぎます。もっと長いパスワードを選んでください。',
  'This account has been disabled. Please contact support.':
      'このアカウントは無効になっています。サポートにお問い合わせください。',
  'Too many attempts. Wait a moment and try again.':
      '試行回数が多すぎます。少し待ってから、もう一度お試しください。',
  'Could not send the password reset email. Please try again.':
      'パスワード再設定メールを送信できませんでした。もう一度お試しください。',
  'If an account exists for this email, you will receive a password reset link. Check your inbox and spam folder.':
      'このメールアドレスのアカウントがある場合は、パスワード再設定リンクが届きます。受信トレイと迷惑メールフォルダを確認してください。',
  'Google sign-in is not working yet. Sign in with email or contact support.':
      'Googleでのログインはまだ利用できません。メールでログインするか、サポートにお問い合わせください。',
  'This device needs you to sign in to your Google account again. Open Google Play or Android Settings, check the Google account, then try again.':
      'このデバイスでGoogleアカウントへの再ログインが必要です。Google PlayまたはAndroidの設定を開いてGoogleアカウントを確認してから、もう一度お試しください。',
  'Google sign-in did not work on this device. Please try again, check your Google account in Android Settings, or sign in with email.':
      'このデバイスではGoogleでのログインができませんでした。もう一度試すか、Androidの設定でGoogleアカウントを確認するか、メールでログインしてください。',
  'Google sign-in is not available right now. Please try again.':
      '現在Googleでのログインは利用できません。もう一度お試しください。',
  'Verify phone number':
      '電話番号を認証',
  'Phone number':
      '電話番号',
  'OTP code':
      'OTPコード',
  'Sending code...':
      'コードを送信中...',
  'Send OTP':
      'OTPを送信',
  'Enter OTP':
      'OTPを入力',
  'Verifying...':
      '認証中...',
  'Resend code':
      'コードを再送信',
  'Change number':
      '番号を変更',
  'Phone number verified':
      '電話番号を認証しました',
  'Check the mobile number and the selected country, then try again.':
      '携帯電話番号と選択した国を確認して、もう一度お試しください。',
  'Numbers from this country are not supported yet. Choose a country from the list.':
      'この国の番号にはまだ対応していません。リストから国を選んでください。',
  'Tap the country code to change it':
      '国番号をタップして変更',
  'Change country':
      '国を変更',
  'Choose a country':
      '国を選択',
  'The signed-in account has changed. Please reopen phone verification.':
      'ログイン中のアカウントが変わりました。電話番号認証を開き直してください。',
  'Could not send OTP.':
      'OTPを送信できませんでした。',
  'Could not verify the code.':
      'コードを認証できませんでした。',
  'Invalid OTP (test mode uses 123456).':
      'OTPが正しくありません（テストモードでは123456を使用）。',
  'Invalid OTP. Enter the latest code from your SMS.':
      'OTPが正しくありません。SMSで届いた最新のコードを入力してください。',
  'Your OTP has expired. Please request a new code.':
      'OTPの有効期限が切れました。新しいコードをリクエストしてください。',
  'Too many requests. Please wait a moment and try again.':
      'リクエストが多すぎます。少し待ってから、もう一度お試しください。',
  'SMS delivery is temporarily unavailable. Please try again later.':
      'SMSの送信が一時的に利用できません。しばらくしてからもう一度お試しください。',
  'Could not connect. Check your internet connection and try again.':
      '接続できませんでした。インターネット接続を確認して、もう一度お試しください。',
  'This number is linked to another account. Use another number or sign in to the original account.':
      'この番号は別のアカウントに紐付いています。別の番号を使うか、元のアカウントにログインしてください。',
  'Could not verify your phone number. Please try again.':
      '電話番号を認証できませんでした。もう一度お試しください。',
  'A 6-digit code was sent to {phone}':
      '6桁のコードを{phone}に送信しました',
  'Test mode: use code ':
      'テストモード：使用するコード ',
  'Send OTP (wait {seconds} seconds)':
      'OTPを送信（{seconds}秒待機）',
  'Send OTP (wait {seconds} second)':
      'OTPを送信（{seconds}秒待機）',
  'Resend code (wait {seconds} seconds)':
      'コードを再送信（{seconds}秒待機）',
  'Resend code (wait {seconds} second)':
      'コードを再送信（{seconds}秒待機）',
  'Could not delete your account. Please try again.':
      'アカウントを削除できませんでした。もう一度お試しください。',
  'Account deleted, but some data is still on this phone. Uninstall the app to remove it.':
      'アカウントは削除されましたが、一部のデータがこのスマートフォンに残っています。削除するにはアプリをアンインストールしてください。',
  'Account deleted and signed out':
      'アカウントを削除してログアウトしました',
  'Deleting your account':
      'アカウントを削除中',
  'This may take a while. Please keep the app open until it finishes.':
      'しばらく時間がかかる場合があります。完了するまでアプリを開いたままにしてください。',
  'Your account may still be being deleted. Please wait a minute, then tap Delete account again to check.':
      'アカウントはまだ削除処理中の可能性があります。1分ほど待ってから、もう一度「アカウントを削除」をタップして確認してください。',
  'Signing in. The internet may be slow.':
      'ログイン中です。インターネットが遅い可能性があります。',
  'Still signing in. You can keep waiting or go to the sign-in screen.':
      'まだログイン中です。このまま待つか、ログイン画面に移動できます。',
  'Go to sign-in':
      'ログイン画面へ',
  'Could not revoke Sign in with Apple access. Your account has not been deleted. Please try again.':
      'Appleでサインインのアクセスを取り消せませんでした。アカウントは削除されていません。もう一度お試しください。',
  'Account deletion is unavailable. Please try again later.':
      'アカウントの削除は利用できません。しばらくしてからもう一度お試しください。',
  'Our team needs to check your account before it can be deleted. Nothing has been deleted yet. Please contact the team and we will finish the deletion for you.':
      'アカウントを削除する前に、チームによる確認が必要です。まだ何も削除されていません。チームに問い合わせていただければ、削除を完了します。',
  'Video deletion is unavailable. Please try again later.':
      '動画の削除は利用できません。しばらくしてからもう一度お試しください。',
  'Could not delete your videos. Your account still exists. Please try again.':
      '動画を削除できませんでした。アカウントはまだ残っています。もう一度お試しください。',
  'Channel disconnection is unavailable. Please try again later.':
      'チャンネルの連携解除は利用できません。しばらくしてからもう一度お試しください。',
  'Could not disconnect all channels. Your account has not been deleted. Please try again.':
      'すべてのチャンネルの連携を解除できませんでした。アカウントは削除されていません。もう一度お試しください。',
  'For your safety, sign in again before deleting: sign out, sign in, then tap Delete account within 5 minutes.':
      '安全のため、削除の前にもう一度ログインしてください：ログアウトしてログインし直し、5分以内に「アカウントを削除」をタップします。',
  'Please sign in again to check your channels.':
      'チャンネルを確認するには、もう一度ログインしてください。',
  'Could not load channel status. Please try again.':
      'チャンネルの状態を読み込めませんでした。もう一度お試しください。',
  'This social account is linked to another PostDee account. Disconnect it there first, or choose a different social account.':
      'このSNSアカウントは別のPostDeeアカウントに紐付いています。先にそちらで連携を解除するか、別のSNSアカウントを選んでください。',
  'This connection request has expired or has already been used. Connect the channel again.':
      'この連携リクエストは有効期限が切れたか、すでに使用されています。もう一度チャンネルを連携してください。',
  'More than one account was recently connected. Connect one account at a time.':
      '最近、複数のアカウントが連携されました。アカウントは1つずつ連携してください。',
  'The connection changed. Please connect again.':
      '連携内容が変わりました。もう一度連携してください。',
  'This account cannot be moved here. Please contact support.':
      'このアカウントはここに移動できません。サポートにお問い合わせください。',
  'Could not verify this connection. Connect the channel again.':
      'この連携を確認できませんでした。もう一度チャンネルを連携してください。',
  'Could not open the connection page. Please try again.':
      '連携ページを開けませんでした。もう一度お試しください。',
  'Could not start the connection. Try again or contact support.':
      '連携を開始できませんでした。もう一度試すか、サポートにお問い合わせください。',
  'Connect your {platform} account':
      '{platform}アカウントを連携',
  'A connection page opens':
      '連携ページが開きます',
  'Sign in to {platform} and allow PostDee':
      '{platform}にログインしてPostDeeを許可します',
  'Choose the Google account of your channel and allow PostDee':
      'チャンネルのGoogleアカウントを選んでPostDeeを許可します',
  'Sign in to Instagram with a business or creator account and allow PostDee':
      'ビジネスまたはクリエイターアカウントでInstagramにログインしてPostDeeを許可します',
  'Sign in to Facebook and choose the Page PostDee posts to':
      'Facebookにログインして、PostDeeが投稿するページを選びます',
  'PostDee comes back on its own when you are done':
      '完了するとPostDeeに自動で戻ります',
  'When you are done, come back to PostDee':
      '完了したらPostDeeに戻ってください',
  'A connection page opens in a new tab':
      '連携ページが新しいタブで開きます',
  'When you are done, come back to this tab':
      '完了したら、このタブに戻ってください',
  'Open the connection page':
      '連携ページを開く',
  'Finish the steps in the new tab, then come back to this tab. PostDee checks the connection for you.':
      '新しいタブで手順を完了してから、このタブに戻ってください。連携はPostDeeが自動で確認します。',
  'Waiting for {platform} to connect':
      '{platform}の連携を待っています',
  'Done connecting':
      '連携が完了しました',
  '{platform} is now connected':
      '{platform}を連携しました',
  'Could not connect your account. Please try again.':
      'アカウントを連携できませんでした。もう一度お試しください。',
  'Connecting accounts is temporarily unavailable. Please try again later.':
      'アカウントの連携は一時的に利用できません。しばらくしてからもう一度お試しください。',
  'This connection request has expired. Connect the channel again.':
      'この連携リクエストは有効期限が切れました。もう一度チャンネルを連携してください。',
  'Move {platform} to this PostDee account?':
      '{platform}をこのPostDeeアカウントに移動しますか？',
  'Move here':
      'ここに移動',
  'Moved {platform} to this PostDee account.':
      '{platform}をこのPostDeeアカウントに移動しました。',
  'Could not move the account. Please try again.':
      'アカウントを移動できませんでした。もう一度お試しください。',
  'Disconnect {platform}?':
      '{platform}の連携を解除しますか？',
  'PostDee cannot send new posts to this channel until you reconnect. Scheduled posts may fail. Review the calendar and cancel any posts you no longer need. Disconnecting does not cancel jobs already submitted.':
      '再連携するまで、PostDeeはこのチャンネルに新しい投稿を送信できません。予約投稿は失敗する可能性があります。カレンダーを確認し、不要になった投稿はキャンセルしてください。連携を解除しても、送信済みのジョブはキャンセルされません。',
  'Disconnect':
      '連携を解除',
  'Could not disconnect. Please try again.':
      '連携を解除できませんでした。もう一度お試しください。',
  'Coming soon':
      '近日公開',
  'Awaiting status':
      'ステータス待ち',
  'Connecting':
      '連携中',
  'Reconnect':
      '再連携',
  'Reconnect before posting':
      '投稿前に再連携してください',
  'Moved to another PostDee account on {date}':
      '{date}に別のPostDeeアカウントへ移動しました',
  'Could not verify channels':
      'チャンネルを確認できませんでした',
  'Connected {count}/{total} channels':
      '{count}/{total}チャンネル連携済み',
  'Refresh connection status':
      '連携状況を更新',
  'Social channels':
      'SNSチャンネル',
  'Secure sign-in':
      '安全なログイン',
  'Choose a Facebook Page':
      'Facebookページを選択',
  'This Facebook account manages several Pages. Choose the Page PostDee should post to.':
      'このFacebookアカウントは複数のページを管理しています。PostDeeが投稿するページを選んでください。',
  'Setting up your Facebook Page...':
      'Facebookページを設定中...',
  'Your Facebook Page is still being set up. Wait a moment, then tap refresh.':
      'Facebookページはまだ設定中です。少し待ってから更新をタップしてください。',
  'Finishing the connection...':
      '連携を完了しています...',
  'The connection is not finished yet. Wait a moment, then tap refresh.':
      '連携はまだ完了していません。少し待ってから更新をタップしてください。',
  'No Facebook Page was shared. Connect again and choose a Page.':
      'Facebookページが共有されませんでした。もう一度連携してページを選んでください。',
  'This Page cannot be used. Please choose again.':
      'このページは使用できません。もう一度選んでください。',
  'Could not choose the Page. Please try again.':
      'ページを選択できませんでした。もう一度お試しください。',
  'You sign in on the platform\'s own page. PostDee never sees your password.':
      'ログインは各プラットフォームの公式ページで行います。PostDeeがパスワードを見ることはありません。',
  '{count} AI credit left':
      'AIクレジット残り{count}',
  '{count} AI credits left':
      'AIクレジット残り{count}',
  'Monthly ':
      '月間 ',
  '{count} credit used':
      '{count}クレジット使用',
  '{count} credits used':
      '{count}クレジット使用',
  ' / {count} credit':
      ' / {count}クレジット',
  ' / {count} credits':
      ' / {count}クレジット',
  '{count} AI credits left for captions · Monthly credits remaining: {remaining} of {limit}':
      'キャプション用のAIクレジット残り{count} · 今月の残りクレジット：{remaining}/{limit}',
  '+ {count} purchased credit':
      '+ 購入クレジット{count}',
  '+ {count} purchased credits':
      '+ 購入クレジット{count}',
  'Verify your phone to get {count} free post unit per month':
      '電話番号を認証すると、毎月{count}回分の無料投稿クレジットがもらえます',
  'Verify your phone to get {count} free post credit per month':
      '電話番号を認証すると、毎月{count}回分の無料投稿クレジットがもらえます',
  'Verify your phone to get {count} free post units per month':
      '電話番号を認証すると、毎月{count}回分の無料投稿クレジットがもらえます',
  '{count} post unit left':
      '投稿クレジット残り{count}',
  '{count} post credit left':
      '投稿クレジット残り{count}',
  'today':
      '今日',
  'Clip set from {time}':
      '{time}のクリップセット',
  'Draft from {time}':
      '{time}の下書き',
  'Direct post: account check pending':
      '直接投稿：アカウント確認待ち',
  'Direct post: up to {seconds} seconds':
      '直接投稿：最大{seconds}秒',
  'Send as draft':
      '下書きとして送信',
  'Send as TikTok draft':
      'TikTokの下書きとして送信',
  '{min}–{max} seconds':
      '{min}〜{max}秒',
  'Up to {seconds} seconds':
      '最大{seconds}秒',
  '{seconds} seconds too long':
      '{seconds}秒オーバー',
  'Account check pending':
      'アカウント確認待ち',
  'Within time limit':
      '制限時間内',
  'Checking TikTok account...':
      'TikTokアカウントを確認中...',
  'Could not check the account limit':
      'アカウントの上限を確認できませんでした',
  'This clip: {seconds} seconds · Via PostDee':
      'このクリップ：{seconds}秒 · PostDee経由',
  'This clip: {seconds} seconds':
      'このクリップ：{seconds}秒',
  'Limits when sending through PostDee':
      'PostDee経由で送信する場合の制限',
  'Finish TikTok drafts in the TikTok app.':
      'TikTokの下書きはTikTokアプリで仕上げてください。',
  'Landscape clips get black bars to post as Shorts.':
      '横向きのクリップには黒帯が付き、Shortsとして投稿されます。',
  'TikTok requires a video no longer than {limit}':
      'TikTokでは{limit}以内の動画が必要です',
  '{count} minute':
      '{count}分',
  '{count} minutes':
      '{count}分',
  '{count} second':
      '{count}秒',
  '{count} seconds':
      '{count}秒',
  '{value} min':
      '{value}分',
  'YouTube Shorts requires a video no longer than 3 minutes':
      'YouTube Shortsでは3分以内の動画が必要です',
  'Instagram Reels requires a video from 3 seconds to 15 minutes long':
      'Instagram Reelsでは3秒〜15分の動画が必要です',
  'Facebook Reels requires a video from 3 seconds to 1 minute 30 seconds long':
      'Facebook Reelsでは3秒〜1分30秒の動画が必要です',
  '. This video cannot be posted to this channel.':
      '。この動画はこのチャンネルに投稿できません。',
  '. Deselect this channel or choose another video.':
      '。このチャンネルの選択を外すか、別の動画を選んでください。',
  '. Choose “Trim video to fit” or “Split into parts” below, or choose another video.':
      '。下の「動画を長さに合わせてトリミング」か「パートに分割」を選ぶか、別の動画を選んでください。',
  '. Choose “Trim video to fit” below, or choose another video.':
      '。下の「動画を長さに合わせてトリミング」を選ぶか、別の動画を選んでください。',
  '. Choose “Split into parts” below, or choose another video.':
      '。下の「パートに分割」を選ぶか、別の動画を選んでください。',
  '. Check the original submission before starting a new post request.':
      '。新しい投稿リクエストを始める前に、最初の送信内容を確認してください。',
  '. Check the earlier post before sending again.':
      '。もう一度送信する前に、前回の投稿を確認してください。',
  'Account {number}':
      'アカウント{number}',
  'Rename account':
      'アカウント名を変更',
  'Pick a name that is easy to recognise, such as a shop or brand name.':
      'ショップ名やブランド名など、わかりやすい名前を付けてください。',
  'Account name':
      'アカウント名',
  'Use the default name':
      'デフォルトの名前を使う',
  'This name cannot be used. Use plain text up to {count} characters.':
      'この名前は使用できません。{count}文字以内の通常のテキストにしてください。',
  'Could not rename. Please try again.':
      '名前を変更できませんでした。もう一度お試しください。',
  'This set is over your plan':
      'このセットはプランの上限を超えています',
  'Its accounts stay connected but cannot post until you upgrade or use this set instead of another.':
      'このセットのアカウントは連携されたままですが、アップグレードするか、別のセットの代わりにこのセットを使うまで投稿できません。',
  'Use this set instead':
      '代わりにこのセットを使う',
  'See plans':
      'プランを見る',
  'Available on the {plan} plan':
      '{plan}プランで利用可能',
  'Upgrade your plan to use this account':
      'このアカウントを使うにはプランをアップグレードしてください',
  'Upgrade to connect another set of TikTok, YouTube, Instagram and Facebook.':
      'アップグレードすると、TikTok、YouTube、Instagram、Facebookのセットをもう1つ連携できます。',
  'Choose which set to swap out':
      '入れ替えるセットを選択',
  'The swapped-out set stays connected but cannot post until you choose it again.':
      '入れ替えたセットは連携されたままですが、もう一度選ぶまで投稿できません。',
  '{name} can post now.':
      '{name}で投稿できるようになりました。',
  'Could not change the account set. Please try again.':
      'アカウントセットを変更できませんでした。もう一度お試しください。',
  'Locked':
      'ロック中',
  'Add a set':
      'セットを追加',
  'Add a set to use this account':
      'このアカウントを使うにはセットを追加してください',
  'Its accounts stay connected but cannot post until you add a set, upgrade or use this set instead of another.':
      'このセットのアカウントは連携されたままですが、セットを追加する、アップグレードする、または別のセットの代わりにこのセットを使うまで投稿できません。',
  'Add a set or upgrade to connect another set of TikTok, YouTube, Instagram and Facebook.':
      'セットを追加するかアップグレードすると、TikTok、YouTube、Instagram、Facebookのセットをもう1つ連携できます。',
  'Channels in {set} will be disconnected from {date} because the extra set you bought has ended. Add the set again to keep them.':
      '購入した追加セットの期間が終了したため、{set}のチャンネルは{date}から連携が解除されます。残すにはセットをもう一度追加してください。',
  'The new number of sets starts at your next renewal.':
      '新しいセット数は次回の更新時から適用されます。',
  'You now have {count} sets.':
      'セット数が{count}になりました。',
  'The store could not take the payment for your extra sets. Update your payment method in the store to keep them.':
      'ストアで追加セットの支払いができませんでした。追加セットを残すには、ストアで支払い方法を更新してください。',
  'You still pay for {count} extra sets, but the Basic plan cannot use them. Subscribe to a plan to use them, or cancel in the store.':
      '{count}個の追加セットの支払いが続いていますが、Basicプランでは使用できません。使うにはプランに登録するか、ストアで解約してください。',
  'You pay for {paid} extra sets but can use {usable}, because the most is {max} sets. You can lower the number in the store.':
      '{paid}個の追加セットの支払いをしていますが、上限が{max}セットのため、使えるのは{usable}個です。ストアで数を減らせます。',
  'Your extra sets will not renew. They stay available until {date}.':
      '追加セットは更新されません。{date}まで利用できます。',
  '{total} sets: {included} in plan + {bought} extra':
      '{total}セット：プラン内{included} + 追加{bought}',
  'Could not open subscription management. Open it from your app store settings.':
      'サブスクリプションの管理画面を開けませんでした。アプリストアの設定から開いてください。',
  'Add account sets':
      'アカウントセットを追加',
  'Each set connects one TikTok, YouTube, Instagram and Facebook account.':
      '各セットでTikTok、YouTube、Instagram、Facebookのアカウントを1つずつ連携できます。',
  'Could not load account sets. Please try again.':
      'アカウントセットを読み込めませんでした。もう一度お試しください。',
  'This option is no longer available. Please choose again.':
      'このオプションは利用できなくなりました。もう一度選んでください。',
  'You already have this number of sets.':
      'すでにこのセット数になっています。',
  'Could not load the price. Please try again.':
      '価格を読み込めませんでした。もう一度お試しください。',
  'PostDee has not received your latest purchase details yet. Tap "Check again" before buying.':
      'PostDeeはまだ最新の購入情報を受け取っていません。購入する前に「もう一度確認」をタップしてください。',
  'More than one extra set subscription is active in the store. Cancel the one you do not use in the store first.':
      'ストアで複数の追加セットのサブスクリプションが有効になっています。先に使っていないほうをストアで解約してください。',
  'A purchase is starting. Please wait.':
      '購入を開始しています。お待ちください。',
  'The app store received your purchase, but PostDee has not confirmed it yet. Check again without buying again.':
      'アプリストアは購入を受け付けましたが、PostDeeではまだ確認できていません。再購入せずに再確認してください。',
  'Extra sets cannot be bought right now. Please try again later.':
      '現在、追加セットは購入できません。しばらくしてからもう一度お試しください。',
  'This PostDee account is being deleted, so nothing can be bought.':
      'このPostDeeアカウントは削除処理中のため、購入できません。',
  'The Basic plan cannot add sets. Subscribe to a plan first, then add sets.':
      'Basicプランではセットを追加できません。先にプランに登録してから、セットを追加してください。',
  'Sets cannot be added during a trial. Subscribe to a plan first, then add sets.':
      'トライアル中はセットを追加できません。先にプランに登録してから、セットを追加してください。',
  'You already have the most sets: {count}.':
      'セット数はすでに上限です：{count}',
  '1 extra set':
      '追加セット1個',
  '{count} extra sets':
      '追加セット{count}個',
  'Loading account sets':
      'アカウントセットを読み込み中',
  'Total {count} sets':
      '合計{count}セット',
  'No store price yet':
      'ストア価格はまだありません',
  'Current':
      '現在',
  'Starts at your next renewal':
      '次回の更新時から',
  'Could not load prices. Please try again.':
      '価格を読み込めませんでした。もう一度お試しください。',
  'Subscribe':
      '登録する',
  'Change number of sets':
      'セット数を変更',
  'Renews every month until you cancel. Cancel any time in the store. More sets start now and the store charges only the difference; fewer sets start at your next renewal.':
      '解約するまで毎月更新されます。解約はストアでいつでもできます。セットを増やす場合はすぐに適用され、ストアは差額のみを請求します。減らす場合は次回の更新時から適用されます。',
  'Manage in the app store':
      'アプリストアで管理',
  'This set is over your plan, so you cannot connect accounts to it. Use this set instead or upgrade first.':
      'このセットはプランの上限を超えているため、アカウントを連携できません。代わりにこのセットを使うか、先にアップグレードしてください。',
  'Your account sets have changed. Refresh and try again.':
      'アカウントセットが変更されました。更新して、もう一度お試しください。',
  'This account set is over your plan, so it cannot post. Choose another account or upgrade.':
      'このアカウントセットはプランの上限を超えているため、投稿できません。別のアカウントを選ぶか、アップグレードしてください。',
  'The chosen account has changed. Choose the account to post to again.':
      '選択したアカウントが変更されました。投稿先のアカウントをもう一度選んでください。',
  'A selected channel has no account to post to any more. Check your channels and try again.':
      '選択したチャンネルに投稿先のアカウントがなくなりました。チャンネルを確認して、もう一度お試しください。',
  'It is too close to the posting time to reschedule.':
      '投稿時刻が近すぎるため、予約を変更できません。',
  'This post is about to go out, so it can no longer be canceled.':
      'この投稿はまもなく送信されるため、キャンセルできなくなりました。',
  'This post is already live on at least one channel, so it was kept.':
      'この投稿はすでに1つ以上のチャンネルで公開されているため、削除せずに残しました。',
  'The uploaded clip file expired and was deleted. This post was not sent and used no post credits. Send again and the clip will be uploaded again.':
      'アップロード済みのクリップファイルは期限切れのため削除されました。この投稿は送信されておらず、投稿クレジットも使われていません。もう一度送信すると、クリップをアップロードし直します。',
  'This post is about to go out, so it can no longer be edited or canceled.':
      'この投稿はまもなく送信されるため、編集やキャンセルができなくなりました。',
  'Saving as a Facebook Page draft is not available right now, so this post was not sent. Choose Publish to Page and try again.':
      '現在Facebookページの下書きとして保存できないため、この投稿は送信されませんでした。「ページに投稿」を選んで、もう一度お試しください。',
  'Saving as a Page draft is not available right now. This video will be published to the Page.':
      '現在ページの下書きとして保存できません。この動画はページに公開されます。',
  'Saving as a Page draft is not available right now.':
      '現在ページの下書きとして保存できません。',
  'Choose Publish to Page before saving.':
      '保存する前に「ページに投稿」を選んでください。',
  'The chosen account must be connected again before posting. Reconnect it on the Connect channels screen, then try again.':
      '選択したアカウントは投稿前に再連携が必要です。「チャンネルを連携」画面で再連携してから、もう一度お試しください。',
  'Not sent: this account needs to be connected again. Reconnect it on the Connect channels screen, then post again.':
      '未送信：このアカウントは再連携が必要です。「チャンネルを連携」画面で再連携してから、もう一度投稿してください。',
  'Reconnect account':
      'アカウントを再連携',
  'This copy of PostDee can\'t be verified. Install it from Google Play or the App Store.':
      'このPostDeeは正規版であることを確認できません。Google PlayまたはApp Storeからインストールしてください。',
  'TikTok did not accept this post. Check the TikTok account and the video before trying again.':
      'TikTokがこの投稿を受け付けませんでした。TikTokアカウントと動画を確認してから、もう一度お試しください。',
  'YouTube did not accept this post. Check the YouTube channel and the video before trying again.':
      'YouTubeがこの投稿を受け付けませんでした。YouTubeチャンネルと動画を確認してから、もう一度お試しください。',
  'Instagram did not accept this post. Check the Instagram account and the video before trying again.':
      'Instagramがこの投稿を受け付けませんでした。Instagramアカウントと動画を確認してから、もう一度お試しください。',
  'Facebook did not accept this post. Check the Facebook Page and the video before trying again.':
      'Facebookがこの投稿を受け付けませんでした。Facebookページと動画を確認してから、もう一度お試しください。',
  'This post could not be prepared for publishing. Check the video and the post settings before trying again.':
      'この投稿を公開用に準備できませんでした。動画と投稿設定を確認してから、もう一度お試しください。',
  'The YouTube upload limit was reached, so this video was not posted. This is not a problem with your video. Try again later.':
      'YouTubeのアップロード上限に達したため、この動画は投稿されませんでした。動画に問題があるわけではありません。しばらくしてからもう一度お試しください。',
  'PostDee could not prepare this video for posting. Save it again from your editing app, then try again.':
      'PostDeeはこの動画を投稿用に準備できませんでした。編集アプリから保存し直してから、もう一度お試しください。',
  'Your connected channels will be disconnected on {date} because PostDee wasn\'t used for a while. Keep using the app to keep them.':
      'しばらくPostDeeが使われていなかったため、連携済みのチャンネルは{date}に連携が解除されます。連携を維持するには、引き続きアプリをご利用ください。',
  'Channels in {set} will be disconnected from {date} because the set is beyond what your plan includes. Renew your plan to keep them.':
      'プランに含まれる範囲を超えているため、{set}のチャンネルは{date}から連携が解除されます。残すにはプランを更新してください。',
  'Channels in {set} lost their connection and will be removed from {date}. Reconnect them to keep this set.':
      '{set}のチャンネルは連携が切れたため、{date}から削除されます。このセットを残すには再連携してください。',
  'This post was not sent. Post it again.':
      'この投稿は送信されませんでした。もう一度投稿してください。',
  'Direct posts to TikTok are always public.':
      'TikTokへの直接投稿は常に公開になります。',
  'By posting, you agree to TikTok’s Music Usage Confirmation.':
      '投稿すると、TikTokの音楽使用に関する確認事項に同意したことになります。',
  'The caption is not sent with the TikTok draft. Write it in the TikTok app when you post.':
      'キャプションはTikTokの下書きと一緒に送信されません。投稿時にTikTokアプリで入力してください。',
  'Unlimited posts':
      '投稿数無制限',
  'On every plan, each social account can post up to 15 times a day per channel.':
      'すべてのプランで、各SNSアカウントはチャンネルごとに1日最大15回まで投稿できます。',
  '{platform} allows up to {limit} posts per account each day. Choose another time.':
      '{platform}では1アカウントあたり1日{limit}件まで投稿できます。別の時刻を選んでください。',
  '{platform} accepts up to {limit} drafts per account each day. Choose another time.':
      '{platform}では1アカウントあたり1日{limit}件まで下書きを受け付けます。別の時刻を選んでください。',
  '{platform} has reached its daily post limit for this account. Choose another time.':
      'このアカウントは{platform}の1日の投稿上限に達しました。別の時刻を選んでください。',
  '{platform} has reached its daily draft limit for this account. Choose another time.':
      'このアカウントは{platform}の1日の下書き上限に達しました。別の時刻を選んでください。',
  'A selected channel has reached its daily post limit. Choose another time.':
      '選択したチャンネルが1日の投稿上限に達しました。別の時刻を選んでください。',
  'Creating posts on the web is not available yet':
      'Webでの投稿作成はまだ利用できません',
  'For now, create and schedule posts in the mobile app. You can view your posts and channels on this website.':
      '現在、投稿の作成と予約はモバイルアプリで行ってください。このWebサイトでは投稿とチャンネルを確認できます。',
  'PostDee deletes its copy of a post\'s video and cover about 7 days after the post finished. The video on the channels you posted to stays there. To post again, choose the video from your phone.':
      'PostDeeは、投稿が完了してから約7日後に、その投稿の動画とカバー画像のコピーを削除します。投稿先のチャンネル上の動画はそのまま残ります。もう一度投稿するには、スマートフォンから動画を選んでください。',
  'The app does not store your password. Email and Google sign-in run through a dedicated sign-in service.':
      'アプリがパスワードを保存することはありません。メールとGoogleでのログインは専用のログインサービスで処理されます。',
  'Social account connections are stored securely.':
      'SNSアカウントの連携情報は安全に保存されます。',
  'I\'ve opened the link':
      'リンクを開きました',
  'If this opens a website, open the TikTok app yourself. It does not send your video again.':
      'Webサイトが開いた場合は、TikTokアプリをご自身で開いてください。動画が再送信されることはありません。',
  'Added {posts} post credits and {ai} AI credits. Purchased credits do not expire. Your monthly credits are used first.':
      '投稿クレジット{posts}件とAIクレジット{ai}件を追加しました。購入クレジットに有効期限はありません。月間クレジットから先に使われます。',
  'Updating…':
      '更新中…',
  'Sign in to see your posts':
      'ログインして投稿を確認',
  'Checking...':
      '確認中...',
  'Visibility differs':
      '公開設定が異なる',
  'Customers see this page after you publish.':
      '公開すると、お客様がこのページを見られるようになります。',
  'Switching between monthly and yearly, or to a lower plan, starts when your paid period ends · Upgrades apply at once':
      '月額と年額の切り替えや下位プランへの変更は、支払い済み期間の終了時に適用されます · アップグレードはすぐに適用されます',
  'You have the maximum: {count} accounts.':
      'アカウント数は上限の{count}に達しています。',
  'Direct Post to TikTok is not available yet. Send this video to TikTok as a draft instead.':
      'TikTokへの直接投稿はまだ利用できません。代わりにこの動画をTikTokの下書きとして送信してください。',
  'Direct Post to TikTok is not available yet. This video will be sent to TikTok as a draft.':
      'TikTokへの直接投稿はまだ利用できません。この動画はTikTokの下書きとして送信されます。',
  'Direct Post to TikTok is not available yet, so this post was not sent. Send it to TikTok as a draft instead and try again.':
      'TikTokへの直接投稿はまだ利用できないため、この投稿は送信されませんでした。代わりにTikTokの下書きとして送信し、もう一度お試しください。',
  'Could not load remembered settings. You can still choose settings for this video.':
      '記憶した設定を読み込めませんでした。この動画の設定はこのまま選べます。',
  'Choose the accounts to post to and set up each channel.':
      '投稿先のアカウントを選び、各チャンネルを設定してください。',
  'Select all that fit this clip':
      'このクリップに合うものをすべて選択',
  'Change the cover in the “Choose video” step.':
      'カバー画像は「動画を選択」のステップで変更できます。',
  'No cover selected · This channel will pick a picture from the video.':
      'カバー未選択 · このチャンネルが動画から画像を選びます。',
  'Using your selected cover':
      '選択したカバー画像を使用中',
  'YouTube does not use this cover. Choose the cover in the YouTube app.':
      'YouTubeではこのカバー画像は使われません。カバー画像はYouTubeアプリで選んでください。',
  'Covers on each channel':
      'チャンネルごとのカバー画像',
  'Facebook Reels: Facebook may use a different frame as the cover':
      'Facebook Reels：Facebookが別のフレームをカバー画像に使う場合があります',
  'Video preview is unavailable. You can still choose a frame and create a cover.':
      '動画のプレビューを表示できません。フレームの選択とカバー画像の作成はこのまま行えます。',
  'Could not create the cover. Please try again.':
      'カバー画像を作成できませんでした。もう一度お試しください。',
  'You switched PostDee accounts. Please reopen the post list.':
      'PostDeeアカウントが切り替わりました。投稿一覧を開き直してください。',
  'TikTok cannot take a video this wide or tall':
      'TikTokはこの縦横比の動画に対応していません',
  'Not enough post credits yet. You can still prepare and save drafts for free.':
      '投稿クレジットがまだ足りません。下書きの準備と保存は無料でできます。',
  'You switched PostDee accounts. Please reopen this set.':
      'PostDeeアカウントが切り替わりました。このセットを開き直してください。',
  'Fills {count} parts. You can change any part later.':
      '{count}パートに入力します。各パートはあとから変更できます。',
  'This video file can\'t be used. Choose another video.':
      'この動画ファイルは使えません。別の動画を選んでください。',
  'Choose a video from your phone before choosing the cover.':
      'カバー画像を選ぶ前に、スマートフォンから動画を選んでください。',
  'Could not read this video. Choose another video.':
      'この動画を読み込めませんでした。別の動画を選んでください。',
  'Preparation failed. Your original is safe. Check free space on your phone and try again.':
      '準備に失敗しました。元の動画は無事です。スマートフォンの空き容量を確認して、もう一度お試しください。',
  'Choose the language and writing style, and tell AI what kind of caption you want.':
      '言語や文体を選び、どんなキャプションにしたいかをAIに伝えてください。',
  'Search languages':
      '言語を検索',
  'No languages found. Try another name.':
      '言語が見つかりません。別の名前でお試しください。',
  'You can still edit after you tap Use. Your original text stays until then.':
      '「使う」をタップしたあとも編集できます。それまでは元のテキストがそのまま残ります。',
  'Nothing is left to use as an example after removing hashtags, links, emails and phone numbers.':
      'ハッシュタグ、リンク、メールアドレス、電話番号を削除すると、例として使える内容が残りません。',
  'Please wait':
      'お待ちください',
  'First choose which channels AI should write for.':
      '先にAIに書いてもらうチャンネルを選んでください。',
  'Could not upload the video for AI. Try a smaller MP4 video.':
      'AI用の動画をアップロードできませんでした。もっと小さいMP4動画でお試しください。',
  'Choose a video from your phone before asking AI to write a caption.':
      'AIにキャプションを書いてもらう前に、スマートフォンから動画を選んでください。',
  'Retrying the upload...':
      'アップロードを再試行中...',
  'Preparing your clip for the AI to watch':
      'AIが見られるようにクリップを準備中',
  '{count} / 5,000 used · Set the video title in Channels':
      '{count} / 5,000使用 · 動画タイトルは「チャンネル」で設定してください',
  'Writing style examples {count}/3':
      '文体の例 {count}/3',
  'You switched PostDee accounts. Please reopen the video.':
      'PostDeeアカウントが切り替わりました。動画を開き直してください。',
  'Edit trim':
      'トリミングを編集',
  'Enter a color code, e.g. #1A2B3C':
      '色コードを入力してください（例：#1A2B3C）',
  'See each effect in the preview above.':
      '各エフェクトは上のプレビューで確認できます。',
  'Image':
      '画像',
  'Square corners':
      '角丸なし',
  'Promotion heading: 40 characters max.':
      'プロモーションの見出しは40文字以内です。',
  'Category: 60 characters max.':
      'カテゴリは60文字以内です。',
  'Reset':
      'リセット',
  'Auto-detect from link':
      'リンクから自動判別',
  'Link':
      'リンク',
  'Website':
      'Webサイト',
  'Phone':
      '電話',
  'Tap a theme to preview it with your store.':
      'テーマをタップすると、ショップでの見え方をプレビューできます。',
  'Partly delivered':
      '一部投稿完了',
  'Post (no caption)':
      '投稿（キャプションなし）',
  'Instagram captions can have up to 2,200 characters. Shorten the caption before posting.':
      'Instagramのキャプションは最大2,200文字です。投稿する前にキャプションを短くしてください。',
  'Facebook captions can have up to 63,206 characters. Shorten the caption before posting.':
      'Facebookのキャプションは最大63,206文字です。投稿する前にキャプションを短くしてください。',
  'Watch the original video on the phone you sent it from.':
      '元の動画は、送信に使ったスマートフォンで視聴できます。',
  'You can post again by choosing the original video from your phone.':
      'スマートフォンから元の動画を選ぶと、もう一度投稿できます。',
  'PostDee keeps its copy of this video for 7 days after posting. Your posted videos stay up. Keep the original video on your phone.':
      'PostDeeはこの動画のコピーを投稿後7日間保存します。投稿済みの動画は消えません。元の動画はスマートフォンに残しておいてください。',
  'PostDee keeps its copy of this video until about {date} (7 days after posting). Your posted videos stay up. Keep the original video on your phone.':
      'PostDeeはこの動画のコピーを{date}ごろまで保存します（投稿後7日間）。投稿済みの動画は消えません。元の動画はスマートフォンに残しておいてください。',
  'Something went wrong. Please try again.':
      '問題が発生しました。もう一度お試しください。',
  'Caption editing is not available right now. Please try again later.':
      'キャプションの編集は現在利用できません。しばらくしてからもう一度お試しください。',
  'You are now signed in with another account. Open this screen again.':
      '別のアカウントでログインしています。この画面を開き直してください。',
  'Sign-in is not available right now. Please try again later.':
      'ログインは現在利用できません。しばらくしてからもう一度お試しください。',
  'Apple sign-in is not available right now. Please try again later.':
      'Appleでのログインは現在利用できません。しばらくしてからもう一度お試しください。',
  'Email sign-in is not available right now. Please try again later.':
      'メールでのログインは現在利用できません。しばらくしてからもう一度お試しください。',
  'Google sign-in was canceled.':
      'Googleでのログインがキャンセルされました。',
  'Could not turn on notifications. Please try again.':
      '通知をオンにできませんでした。もう一度お試しください。',
  'The verification request has expired. Please request a new code.':
      '認証リクエストの有効期限が切れました。新しいコードをリクエストしてください。',
  'Could not confirm with Apple. Please try deleting your account again.':
      'Appleで確認できませんでした。もう一度アカウントの削除をお試しください。',
  'Your data was deleted, but your sign-in could not be removed. Please tap Delete account again.':
      'データは削除されましたが、ログイン情報を削除できませんでした。もう一度「アカウントを削除」をタップしてください。',
  'This {platform} account is connected to another PostDee account. If you move it here, that account can no longer post to it, and its scheduled {platform} posts will be canceled.':
      'この{platform}アカウントは別のPostDeeアカウントに連携されています。ここに移動すると、そのアカウントからは投稿できなくなり、予約済みの{platform}投稿はキャンセルされます。',
  'PostDee limit: {seconds} seconds':
      'PostDeeの上限：{seconds}秒',
  // Website pages (web-native layout, 2026-11-29).
  'Account and settings':
      'アカウントと設定',
  'All channels connected':
      'すべてのチャンネルを連携済み',
  'Buy extra account sets in the mobile app. Sets you buy there work on this website too.':
      '追加のアカウントセットはモバイルアプリで購入してください。購入したセットはこのWebサイトでも使えます。',
  'Connect {platform}':
      '{platform}と連携',
  'Connected':
      '連携済み',
  'Connected channels':
      '連携中のチャンネル',
  'Connected on {date}':
      '{date}に連携',
  'Could not load your post summary':
      '投稿の概要を読み込めませんでした',
  'Could not update your post summary. Showing earlier numbers.':
      '投稿の概要を更新できませんでした。以前の数値を表示しています。',
  'Deleting your account cannot be undone. Your PostDee account data is permanently deleted.':
      'アカウントの削除は取り消せません。PostDeeのアカウントデータは完全に削除されます。',
  'Delivered in the last 7 days':
      '過去7日間の投稿完了',
  'Drag to reorder. Links that are off don\'t show on your store page.':
      'ドラッグで並べ替えます。オフにしたリンクはショップページに表示されません。',
  'Edit store link':
      'ストアリンクを編集',
  'Edit your store link':
      'ストアリンクを編集',
  'Failed in the last 7 days':
      '過去7日間の失敗',
  'Friday':
      '金曜日',
  'Language and display':
      '言語と表示',
  'Links ({count})':
      'リンク（{count}）',
  'Load older posts':
      '以前の投稿を読み込む',
  'Loading latest posts':
      '最新の投稿を読み込んでいます',
  'Manage your plan in the mobile app':
      'プランはモバイルアプリで管理します',
  'Monday':
      '月曜日',
  'Next: {time}':
      '次回：{time}',
  'No failed posts':
      '失敗した投稿はありません',
  'No posts waiting':
      '待機中の投稿はありません',
  'No scheduled posts yet':
      '予約済みの投稿はまだありません',
  'Not created yet':
      'まだ作成されていません',
  'On 1 channel':
      '1チャンネルで',
  'On {count} channels':
      '{count}チャンネルで',
  'Open to see why':
      '開くと理由を確認できます',
  'Plan and credits':
      'プランとクレジット',
  'Plans':
      'プラン',
  'Posts Reels to a Facebook Page you manage':
      '管理しているFacebookページにリールを投稿します',
  'Posts Reels to a business or creator account':
      'ビジネスまたはクリエイターアカウントにリールを投稿します',
  'Posts Shorts to your YouTube channel':
      'YouTubeチャンネルにショートを投稿します',
  'Posts videos to your TikTok account':
      'TikTokアカウントに動画を投稿します',
  'Privacy and terms':
      'プライバシーと規約',
  'Publish changes':
      '変更を公開',
  'Reconnect needed':
      '再連携が必要です',
  'Saturday':
      '土曜日',
  'Settings sections':
      '設定の項目',
  'Sign out or delete account':
      'ログアウトまたはアカウント削除',
  'Store page preview on a phone':
      'スマートフォンでのショップページのプレビュー',
  'Sunday':
      '日曜日',
  'The connection page opens in a new tab.':
      '連携ページは新しいタブで開きます。',
  'Theme and decoration':
      'テーマと装飾',
  'Thursday':
      '木曜日',
  'Tuesday':
      '火曜日',
  'Up next':
      '次の予定',
  'Upload clips straight from your computer':
      'パソコンから直接動画をアップロード',
  'Use the same account as the mobile app':
      'モバイルアプリと同じアカウントを使えます',
  'Verify your phone number in the mobile app':
      '電話番号の確認はモバイルアプリで行います',
  'Wednesday':
      '水曜日',
  'You\'ll need to sign in again to use PostDee in this browser.':
      'このブラウザでPostDeeを使うには、もう一度ログインする必要があります。',
  'Your channels and posts are all here':
      'チャンネルも投稿もすべてここにあります',
  'Your store link is not published yet':
      'ストアリンクはまだ公開されていません',
  // Clip editor.
  'Edit clip': 'クリップを編集',
  "Too close to the clip's edge to split": 'クリップの端に近すぎるため分割できません',
  'Clip split': 'クリップを分割しました',
  'Clip deleted': 'クリップを削除しました',
  'Could not read the clip size, so it cannot be cropped':
      'クリップのサイズを読み取れないため、切り抜きできません',
  'Crop · clip {number}': '切り抜き · クリップ{number}',
  'Full frame restored': '元の画角に戻しました',
  'Crop applied': '切り抜きました',
  'You can add up to {count} clips': 'クリップは最大{count}本まで追加できます',
  'Could not add the clip. Try another clip.':
      'クリップを追加できませんでした。別のクリップをお試しください。',
  'Clip added': 'クリップを追加しました',
  'Discard these edits?': 'この編集を破棄しますか？',
  'The clip stays as it was.': 'クリップは元のままになります。',
  'Discard': '破棄',
  'Could not read the clip length. Try choosing it again.':
      'クリップの長さを読み取れませんでした。もう一度選んでください。',
  'Use the edited clip': '編集したクリップを使う',
  'Redo': 'やり直す',
  'Add clip': 'クリップを追加',
  'Clip {number}, {length} long': 'クリップ{number}、長さ{length}',
  'Start of clip {number}': 'クリップ{number}の開始点',
  'End of clip {number}': 'クリップ{number}の終了点',
  'Tap a clip in the strip to trim, split, crop or delete it':
      '下のクリップをタップすると、前後のカット、分割、切り抜き、削除ができます',
  'Slide the strip to see any moment': '下の帯をスライドすると好きな場面を見られます',
  'Clip {number} · {length} long': 'クリップ{number} · 長さ{length}',
  'Drag the clip edges to trim the start or end': 'クリップの端をドラッグして前後をカット',
  'Move the middle line onto this clip to split it': '中央の線をこのクリップに合わせると分割できます',
  'Deselect': '選択を解除',
  'Split': '分割',
  'Crop': '切り抜き',
  'Could not prepare the clip. Please try again.':
      'クリップを準備できませんでした。もう一度お試しください。',
  'Preparing your clip {percent}%': 'クリップを準備中 {percent}%',
  'Keep the app open meanwhile': 'その間アプリを開いたままにしてください',
  'Drag the frame to choose what to keep': '枠をドラッグして残す部分を選びます',
  'Original': '元のサイズ',
  'Crop frame': '切り抜き枠',
  'A part keeps only one section. Delete the extra piece first.':
      'パートに残せる区間は1つだけです。余分な部分を先に削除してください。',
  'Fits {channels} (up to {limit})': '{channels}に収まります（最大{limit}）',
  '{over} too long · {channels} takes up to {limit}':
      '{over}長すぎます · {channels}は最大{limit}',
  'Too short · needs at least {minimum}': '短すぎます · {minimum}以上必要です',
  '{over} too long. Trim a little more.': '{over}長すぎます。もう少しカットしてください。',
  'Too short. It needs at least {minimum}.': '短すぎます。{minimum}以上必要です。',
  'With these edits, the new clip goes to every channel':
      'この編集では、新しいクリップがすべてのチャンネルで使われます',
  'Use this clip on every channel?': 'このクリップをすべてのチャンネルで使いますか？',
  'Splitting, deleting, cropping or adding clips makes a new clip. It replaces the original on every channel in this post, not only {channels}.':
      '分割・削除・切り抜き・クリップの追加をすると新しいクリップになります。{channels}だけでなく、この投稿のすべてのチャンネルで元のクリップと置き換わります。',
  'Use on every channel': 'すべてのチャンネルで使う',
  'Available with a paid plan':
      '有料プランで利用できます',
  'This channel needs a paid plan':
      'このチャンネルには有料プランが必要です',
  'Your plan changed. Connect again to keep posting.':
      'プランが変わりました。投稿を続けるには再連携してください。',
  'Connect your channels again':
      'チャンネルを再連携してください',
  'Your new plan posts through a service that supports every channel. Connect your channels again. It only takes a few seconds.':
      '新しいプランは、すべてのチャンネルに対応した投稿サービスを使います。チャンネルをもう一度連携してください。数秒で終わります。',
  'A selected channel needs a paid plan. Upgrade to post there, or remove that channel.':
      '選択したチャンネルには有料プランが必要です。アップグレードして投稿するか、そのチャンネルを外してください。',
  'Needs a paid plan: {platforms}':
      '有料プランが必要: {platforms}',
  'Posts to {platforms} only':
      '{platforms}のみ投稿できます',
  'Paid plan':
      '有料プラン',
  'Choose a channel':
      'チャンネルを選択',
  'Each channel is its own post. Tap one to see its details.':
      'チャンネルごとに別の投稿です。タップすると詳細を表示します。',
};
