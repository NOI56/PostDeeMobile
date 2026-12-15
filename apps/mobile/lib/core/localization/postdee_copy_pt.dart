// Brazilian Portuguese (informal "você") app copy, keyed by the English source message
// (see `postDeeUiTranslations` in postdee_text.dart for the master list).
// First translated 2026-12-03; edit entries in place. Keep every
// {placeholder} exactly as in the English key.
//
// The whole Portuguese catalog is [portugueseUiTranslations]: the
// shared messages below plus the parts it spreads in (the plan sales
// copy lives with the other languages in postdee_copy_plan_sales.dart).
import 'postdee_copy_background_send.dart';
import 'postdee_copy_business_credits.dart';
import 'postdee_copy_catalog_gaps.dart';
import 'postdee_copy_clip_file_gone.dart';
import 'postdee_copy_facebook_page.dart';
import 'postdee_copy_tiktok_agreement_at_review.dart';
import 'postdee_copy_clip_gallery.dart';
import 'postdee_copy_cloud_clip.dart';
import 'postdee_copy_extra_set_lowering.dart';
import 'postdee_copy_pt_account.dart';
import 'postdee_copy_pt_create.dart';
import 'postdee_copy_free_welcome.dart';
import 'postdee_copy_payment_pending.dart';
import 'postdee_copy_plan_cards.dart';
import 'postdee_copy_plan_sales.dart';
import 'postdee_copy_instagram_pro_account.dart';
import 'postdee_copy_instagram_sign_in.dart';
import 'postdee_copy_youtube_channel.dart';
import 'postdee_copy_connect_other_account.dart';
import 'postdee_copy_profile_photo.dart';
import 'postdee_copy_connect_again.dart';
import 'postdee_copy_clip_group_retime.dart';

const portugueseUiTranslations = <String, String>{
  ...profilePhotoPortugueseUiTranslations,
  ...connectAgainPortugueseUiTranslations,
  ...clipGroupRetimePortugueseUiTranslations,
  ...catalogGapPortugueseTranslations,
  ...portugueseCreatePostUiTranslations,
  ...portugueseAccountUiTranslations,
  ...planSalesPortugueseUiTranslations,
  ...planCardsPortugueseUiTranslations,
  ...freeWelcomePortugueseUiTranslations,
  ...businessCreditsPortugueseUiTranslations,
  ...extraSetLoweringPortugueseUiTranslations,
  ...paymentPendingPortugueseUiTranslations,
  ...backgroundSendPortugueseUiTranslations,
  ...clipFileGonePortugueseUiTranslations,
  ...tikTokAgreementAtReviewPortugueseUiTranslations,
  ...facebookPagePortugueseUiTranslations,
  ...youTubeChannelPortugueseUiTranslations,
  ...instagramSignInPortugueseUiTranslations,
  ...instagramProAccountPortugueseUiTranslations,
  ...connectOtherAccountPortugueseUiTranslations,
  ...cloudClipPortugueseUiTranslations,
  ...clipGalleryPortugueseUiTranslations,
  'Privacy Policy':
      'Política de privacidade',
  'Terms of Service':
      'Termos de serviço',
  'Please wait...':
      'Aguarde...',
  'Checking channels...':
      'Verificando canais...',
  'Connect channels':
      'Conectar canais',
  'Edit':
      'Editar',
  'How drafts are stored':
      'Como os rascunhos são salvos',
  'Create post':
      'Criar post',
  'Back':
      'Voltar',
  'Cancel':
      'Cancelar',
  'Verify':
      'Verificar',
  'Connect':
      'Conectar',
  'Close':
      'Fechar',
  'Templates':
      'Modelos',
  'Notifications':
      'Notificações',
  'Home':
      'Início',
  'Calendar':
      'Calendário',
  'Store link':
      'Store link',
  'Account':
      'Conta',
  'Profile':
      'Perfil',
  'Profile link':
      'Link do perfil',
  'Upload':
      'Enviar',
  'User account':
      'Conta de usuário',
  'Language':
      'Idioma',
  'Change language':
      'Alterar idioma',
  'Choose the app language':
      'Escolha o idioma do app',
  'Hello':
      'Olá',
  'Loading...':
      'Carregando...',
  'Loading':
      'Carregando',
  'Try again':
      'Tentar de novo',
  'Retry':
      'Tentar de novo',
  'Next':
      'Avançar',
  'Skip':
      'Pular',
  'Get started':
      'Começar',
  'Save':
      'Salvar',
  'Done':
      'Pronto',
  'Continue':
      'Continuar',
  'Confirm':
      'Confirmar',
  'Delete':
      'Excluir',
  'Open':
      'Abrir',
  'Copy':
      'Copiar',
  'Copied':
      'Copiado',
  'View all':
      'Ver tudo',
  'Sign in to PostDee':
      'Entre na PostDee',
  'Sign in with Google':
      'Entrar com Google',
  'Sign in with Apple':
      'Entrar com a Apple',
  'Sign in with email':
      'Entrar com e-mail',
  'Signing in...':
      'Entrando...',
  'Sign out':
      'Sair',
  'PostDee is temporarily unavailable. Please try again later.':
      'A PostDee está temporariamente indisponível. Tente de novo mais tarde.',
  'The request took too long. Please try again.':
      'A solicitação demorou demais. Tente de novo.',
  'Cannot connect to PostDee. Check your internet connection and try again.':
      'Não foi possível conectar à PostDee. Verifique sua conexão com a internet e tente de novo.',
  'Please sign in again and retry.':
      'Entre de novo e tente outra vez.',
  'Too many requests. Wait a moment and try again.':
      'Muitas solicitações. Aguarde um momento e tente de novo.',
  'Could not complete the action. Please try again.':
      'Não foi possível concluir a ação. Tente de novo.',
  'Not enough post credits for the selected channels. Each channel uses 1 credit. Choose fewer channels or check your plan on the Account tab.':
      'Créditos de post insuficientes para os canais selecionados. Cada canal usa 1 crédito. Escolha menos canais ou confira seu plano na aba Conta.',
  'Step {current} of {total}':
      'Etapa {current} de {total}',
  'Connect your channels once':
      'Conecte seus canais uma vez só',
  'Connect TikTok, YouTube Shorts, Instagram Reels, and Facebook Page Reels without switching between apps.':
      'Conecte TikTok, YouTube Shorts, Instagram Reels e Reels de páginas do Facebook sem ficar trocando de app.',
  'One video. Every channel.':
      'Um vídeo. Todos os canais.',
  'Choose one video and send it to all your channels, with AI to help write captions.':
      'Escolha um vídeo e envie para todos os seus canais, com IA para ajudar a escrever as legendas.',
  'Plan posts in one place':
      'Planeje os posts em um só lugar',
  'Plan posts in your calendar and check delivery status for each channel in one place.':
      'Planeje posts no seu calendário e confira o status de envio de cada canal em um só lugar.',
  'Post once. Sell everywhere.':
      'Poste uma vez. Venda em todo lugar.',
  'Post one video to TikTok, Shorts,\nReels and Facebook at once.':
      'Poste um vídeo no TikTok, Shorts,\nReels e Facebook de uma vez.',
  'Post one video to TikTok, Shorts, Reels, Facebook and Threads at once.':
      'Poste um vídeo no TikTok, Shorts, Reels, Facebook e Threads de uma vez.',
  'Trouble signing in? Write to us at ':
      'Não consegue entrar? Escreva para ',
  'Could not open your mail app. Write to us at {email}.':
      'Não foi possível abrir seu app de e-mail. Escreva para {email}.',
  'Trimming clips and buying plans happen in the mobile app.':
      'Cortar clipes e comprar planos é feito no app de celular.',
  'Get the app on Google Play':
      'Baixe o app no Google Play',
  'One account works on the web and in the mobile app.':
      'Uma só conta funciona no site e no app de celular.',
  'New to PostDee? Use the buttons above. It is free to start.':
      'Novo na PostDee? Use os botões acima. Começar é grátis.',
  'Sign in or sign up for free':
      'Entre ou cadastre-se grátis',
  'Back to home page':
      'Voltar à página inicial',
  'By continuing you accept our ':
      'Ao continuar, você aceita nossos ',
  '\nand ':
      '\ne ',
  'Email':
      'E-mail',
  'Password':
      'Senha',
  'At least 6 characters':
      'Pelo menos 6 caracteres',
  'Create an account with email':
      'Criar uma conta com e-mail',
  'Create account':
      'Criar conta',
  'Sign in':
      'Entrar',
  'Forgot password?':
      'Esqueceu a senha?',
  'Show password':
      'Mostrar senha',
  'Hide password':
      'Ocultar senha',
  'Press back again to exit':
      'Pressione voltar de novo para sair',
  'Already have an account? Sign in':
      'Já tem uma conta? Entrar',
  'New to PostDee? Create an account':
      'Novo na PostDee? Criar uma conta',
  'Sign-in is not available right now. Please try again later.':
      'O login não está disponível agora. Tente de novo mais tarde.',
  'Apple sign-in is not available right now. Please try again later.':
      'O login com a Apple não está disponível agora. Tente de novo mais tarde.',
  'Email sign-in is not available right now. Please try again later.':
      'O login com e-mail não está disponível agora. Tente de novo mais tarde.',
  'Google sign-in is not supported on this device. Please sign in with email.':
      'O login com Google não é compatível com este aparelho. Entre com seu e-mail.',
  'Enter a valid email address.':
      'Digite um e-mail válido.',
  'Your password must have at least 6 characters.':
      'Sua senha precisa ter pelo menos 6 caracteres.',
  'This is taking too long. Please try again.':
      'Isso está demorando demais. Tente de novo.',
  'Could not complete the request. Check your internet connection and try again.':
      'Não foi possível concluir a solicitação. Verifique sua conexão com a internet e tente de novo.',
  'Google is taking too long to respond. Please try again or sign in with email.':
      'O Google está demorando demais para responder. Tente de novo ou entre com seu e-mail.',
  'Sign-in is taking too long. Check your internet connection and try again.':
      'O login está demorando demais. Verifique sua conexão com a internet e tente de novo.',
  'Could not sign in. Please try again.':
      'Não foi possível entrar. Tente de novo.',
  'Incorrect email or password. New to PostDee? Tap Create an account below.':
      'E-mail ou senha incorretos. Novo na PostDee? Toque em Criar uma conta abaixo.',
  'This email already has an account. Sign in instead, or tap Forgot password if you do not remember it.':
      'Este e-mail já tem uma conta. Entre com ela ou, se não lembrar a senha, toque em Esqueceu a senha?',
  'This password is too weak. Choose a longer password.':
      'Esta senha é fraca demais. Escolha uma senha mais longa.',
  'This account has been disabled. Please contact support.':
      'Esta conta foi desativada. Fale com o suporte.',
  'Too many attempts. Wait a moment and try again.':
      'Muitas tentativas. Aguarde um momento e tente de novo.',
  'Could not send the password reset email. Please try again.':
      'Não foi possível enviar o e-mail de redefinição de senha. Tente de novo.',
  'If an account exists for this email, you will receive a password reset link. Check your inbox and spam folder.':
      'Se existir uma conta com este e-mail, você vai receber um link para redefinir a senha. Confira sua caixa de entrada e a pasta de spam.',
  'Google sign-in was canceled.':
      'O login com Google foi cancelado.',
  'Google sign-in is not working yet. Sign in with email or contact support.':
      'O login com Google ainda não está funcionando. Entre com seu e-mail ou fale com o suporte.',
  'This device needs you to sign in to your Google account again. Open Google Play or Android Settings, check the Google account, then try again.':
      'Este aparelho precisa que você entre de novo na sua conta Google. Abra o Google Play ou as Configurações do Android, confira a conta Google e tente de novo.',
  'Google sign-in did not work on this device. Please try again, check your Google account in Android Settings, or sign in with email.':
      'O login com Google não funcionou neste aparelho. Tente de novo, confira sua conta Google nas Configurações do Android ou entre com seu e-mail.',
  'Google sign-in is not available right now. Please try again.':
      'O login com Google não está disponível agora. Tente de novo.',
  'Could not turn on notifications. Please try again.':
      'Não foi possível ativar as notificações. Tente de novo.',
  'Verify phone number':
      'Verificar número de celular',
  'Phone number':
      'Número de celular',
  'OTP code':
      'Código OTP',
  'Sending code...':
      'Enviando código...',
  'Send OTP':
      'Enviar OTP',
  'Enter OTP':
      'Digite o código OTP',
  'Verifying...':
      'Verificando...',
  'Resend code':
      'Reenviar código',
  'Change number':
      'Alterar número',
  'Phone number verified':
      'Número de celular verificado',
  'Check the mobile number and the selected country, then try again.':
      'Confira o número de celular e o país selecionado e tente de novo.',
  'Numbers from this country are not supported yet. Choose a country from the list.':
      'Ainda não aceitamos números deste país. Escolha um país da lista.',
  'Tap the country code to change it':
      'Toque no código do país para alterá-lo',
  'Change country':
      'Alterar país',
  'Choose a country':
      'Escolha um país',
  'The signed-in account has changed. Please reopen phone verification.':
      'A conta conectada mudou. Abra de novo a verificação do celular.',
  'The verification request has expired. Please request a new code.':
      'A solicitação de verificação expirou. Peça um novo código.',
  'Could not send OTP.':
      'Não foi possível enviar o código OTP.',
  'Could not verify the code.':
      'Não foi possível verificar o código.',
  'Invalid OTP (test mode uses 123456).':
      'Código OTP inválido (o modo de teste usa 123456).',
  'Invalid OTP. Enter the latest code from your SMS.':
      'Código OTP inválido. Digite o código mais recente do SMS.',
  'Your OTP has expired. Please request a new code.':
      'Seu código OTP expirou. Peça um novo código.',
  'Too many requests. Please wait a moment and try again.':
      'Muitas solicitações. Aguarde um momento e tente de novo.',
  'SMS delivery is temporarily unavailable. Please try again later.':
      'O envio de SMS está temporariamente indisponível. Tente de novo mais tarde.',
  'Could not connect. Check your internet connection and try again.':
      'Não foi possível conectar. Verifique sua conexão com a internet e tente de novo.',
  'This number is linked to another account. Use another number or sign in to the original account.':
      'Este número está vinculado a outra conta. Use outro número ou entre na conta original.',
  'Could not verify your phone number. Please try again.':
      'Não foi possível verificar seu número de celular. Tente de novo.',
  'A 6-digit code was sent to {phone}':
      'Enviamos um código de 6 dígitos para {phone}',
  'Test mode: use code ':
      'Modo de teste: use o código ',
  'Send OTP (wait {seconds} seconds)':
      'Enviar OTP (aguarde {seconds} segundos)',
  'Send OTP (wait {seconds} second)':
      'Enviar OTP (aguarde {seconds} segundo)',
  'Resend code (wait {seconds} seconds)':
      'Reenviar código (aguarde {seconds} segundos)',
  'Resend code (wait {seconds} second)':
      'Reenviar código (aguarde {seconds} segundo)',
  'Could not delete your account. Please try again.':
      'Não foi possível excluir sua conta. Tente de novo.',
  'Account deleted, but some data is still on this phone. Uninstall the app to remove it.':
      'Conta excluída, mas alguns dados ainda estão neste celular. Desinstale o app para removê-los.',
  'Account deleted and signed out':
      'Conta excluída e sessão encerrada',
  'Deleting your account':
      'Excluindo sua conta',
  'This may take a while. Please keep the app open until it finishes.':
      'Isso pode demorar um pouco. Mantenha o app aberto até terminar.',
  'Your account may still be being deleted. Please wait a minute, then tap Delete account again to check.':
      'Sua conta ainda pode estar sendo excluída. Aguarde um minuto e toque em Excluir conta de novo para verificar.',
  'Signing in. The internet may be slow.':
      'Entrando. A internet pode estar lenta.',
  'Still signing in. You can keep waiting or go to the sign-in screen.':
      'Ainda entrando. Você pode continuar esperando ou ir para a tela de login.',
  'Go to sign-in':
      'Ir para o login',
  'Could not confirm with Apple. Please try deleting your account again.':
      'Não foi possível confirmar com a Apple. Tente excluir sua conta de novo.',
  'Could not revoke Sign in with Apple access. Your account has not been deleted. Please try again.':
      'Não foi possível revogar o acesso do login com a Apple. Sua conta não foi excluída. Tente de novo.',
  'Account deletion is unavailable. Please try again later.':
      'A exclusão de conta não está disponível. Tente de novo mais tarde.',
  'Our team needs to check your account before it can be deleted. Nothing has been deleted yet. Please contact the team and we will finish the deletion for you.':
      'Nossa equipe precisa verificar sua conta antes de excluí-la. Nada foi excluído ainda. Fale com a equipe e vamos concluir a exclusão para você.',
  'Video deletion is unavailable. Please try again later.':
      'A exclusão de vídeos não está disponível. Tente de novo mais tarde.',
  'Could not delete your videos. Your account still exists. Please try again.':
      'Não foi possível excluir seus vídeos. Sua conta ainda existe. Tente de novo.',
  'Channel disconnection is unavailable. Please try again later.':
      'A desconexão de canais não está disponível. Tente de novo mais tarde.',
  'Could not disconnect all channels. Your account has not been deleted. Please try again.':
      'Não foi possível desconectar todos os canais. Sua conta não foi excluída. Tente de novo.',
  'Your data was deleted, but your sign-in could not be removed. Please tap Delete account again.':
      'Seus dados foram excluídos, mas não foi possível remover seu login. Toque em Excluir conta de novo.',
  'For your safety, sign in again before deleting: sign out, sign in, then tap Delete account within 5 minutes.':
      'Para sua segurança, entre de novo antes de excluir: saia, entre e toque em Excluir conta em até 5 minutos.',
  'Please sign in again to check your channels.':
      'Entre de novo para verificar seus canais.',
  'Could not load channel status. Please try again.':
      'Não foi possível carregar o status dos canais. Tente de novo.',
  'This social account is linked to another PostDee account. Disconnect it there first, or choose a different social account.':
      'Esta conta de rede social está vinculada a outra conta PostDee. Desconecte-a lá primeiro ou escolha outra conta de rede social.',
  'This connection request has expired or has already been used. Connect the channel again.':
      'Esta solicitação de conexão expirou ou já foi usada. Conecte o canal de novo.',
  'More than one account was recently connected. Connect one account at a time.':
      'Mais de uma conta foi conectada há pouco. Conecte uma conta por vez.',
  'The connection changed. Please connect again.':
      'A conexão mudou. Conecte de novo.',
  'This account cannot be moved here. Please contact support.':
      'Esta conta não pode ser movida para cá. Fale com o suporte.',
  'Could not verify this connection. Connect the channel again.':
      'Não foi possível verificar esta conexão. Conecte o canal de novo.',
  'Could not open the connection page. Please try again.':
      'Não foi possível abrir a página de conexão. Tente de novo.',
  'Could not start the connection. Try again or contact support.':
      'Não foi possível iniciar a conexão. Tente de novo ou fale com o suporte.',
  'Connect your {platform} account':
      'Conecte sua conta do {platform}',
  'A connection page opens':
      'Uma página de conexão vai abrir',
  'Sign in to {platform} and allow PostDee':
      'Entre no {platform} e autorize a PostDee',
  'Choose the Google account of your channel and allow PostDee':
      'Escolha a conta Google do seu canal e autorize a PostDee',
  'Sign in to Instagram with a business or creator account and allow PostDee':
      'Entre no Instagram com uma conta comercial ou de criador de conteúdo e autorize a PostDee',
  'Sign in to Facebook and choose the Page PostDee posts to':
      'Entre no Facebook e escolha a página onde a PostDee vai postar',
  'PostDee comes back on its own when you are done':
      'Você volta para a PostDee automaticamente quando terminar',
  'When you are done, come back to PostDee':
      'Quando terminar, volte para a PostDee',
  'A connection page opens in a new tab':
      'Uma página de conexão vai abrir em uma nova aba',
  'When you are done, come back to this tab':
      'Quando terminar, volte para esta aba',
  'Open the connection page':
      'Abrir a página de conexão',
  'Finish the steps in the new tab, then come back to this tab. PostDee checks the connection for you.':
      'Conclua as etapas na nova aba e volte para esta aba. A PostDee verifica a conexão para você.',
  'Waiting for {platform} to connect':
      'Aguardando a conexão do {platform}',
  'Done connecting':
      'Terminei de conectar',
  '{platform} is now connected':
      'O {platform} está conectado',
  'Could not connect your account. Please try again.':
      'Não foi possível conectar sua conta. Tente de novo.',
  'Connecting accounts is temporarily unavailable. Please try again later.':
      'A conexão de contas está temporariamente indisponível. Tente de novo mais tarde.',
  'This connection request has expired. Connect the channel again.':
      'Esta solicitação de conexão expirou. Conecte o canal de novo.',
  'Move {platform} to this PostDee account?':
      'Mover o {platform} para esta conta PostDee?',
  'This {platform} account is connected to another PostDee account. If you move it here, that account can no longer post to it, and its scheduled {platform} posts will be canceled.':
      'Esta conta do {platform} está conectada a outra conta PostDee. Se você movê-la para cá, aquela conta não vai mais poder postar nela, e os posts agendados dela no {platform} serão cancelados.',
  'Move here':
      'Mover para cá',
  'Moved {platform} to this PostDee account.':
      'O {platform} foi movido para esta conta PostDee.',
  'Could not move the account. Please try again.':
      'Não foi possível mover a conta. Tente de novo.',
  'Disconnect {platform}?':
      'Desconectar o {platform}?',
  'PostDee cannot send new posts to this channel until you reconnect. Scheduled posts may fail. Review the calendar and cancel any posts you no longer need. Disconnecting does not cancel jobs already submitted.':
      'A PostDee não vai conseguir enviar novos posts para este canal até você reconectar. Os posts agendados podem falhar. Confira o calendário e cancele os posts de que não precisa mais. Desconectar não cancela os envios já feitos.',
  'Disconnect':
      'Desconectar',
  'Could not disconnect. Please try again.':
      'Não foi possível desconectar. Tente de novo.',
  'Coming soon':
      'Em breve',
  'Awaiting status':
      'Aguardando status',
  'Connecting':
      'Conectando',
  'Reconnect':
      'Reconectar',
  'Reconnect before posting':
      'Reconecte antes de postar',
  'Available with a paid plan':
      'Disponível com um plano pago',
  'This channel needs a paid plan':
      'Este canal precisa de um plano pago',
  'Your plan changed. Connect again to keep posting.':
      'Seu plano mudou. Conecte de novo para continuar postando.',
  'Connect your channels again':
      'Conecte seus canais de novo',
  'Your new plan posts through a service that supports every channel. Connect your channels again. It only takes a few seconds.':
      'Seu novo plano posta por um serviço compatível com todos os canais. Conecte seus canais de novo. Leva só alguns segundos.',
  'A selected channel needs a paid plan. Upgrade to post there, or remove that channel.':
      'Um canal selecionado precisa de um plano pago. Faça upgrade para postar nele ou remova esse canal.',
  'Needs a paid plan: {platforms}':
      'Precisa de um plano pago: {platforms}',
  'Posts to {platforms} only':
      'Posta apenas em {platforms}',
  'Paid plan':
      'Plano pago',
  'Moved to another PostDee account on {date}':
      'Movido para outra conta PostDee em {date}',
  'Could not verify channels':
      'Não foi possível verificar os canais',
  'Connected {count}/{total} channels':
      '{count}/{total} canais conectados',
  'Refresh connection status':
      'Atualizar status da conexão',
  'Social channels':
      'Canais de redes sociais',
  'Secure sign-in':
      'Login seguro',
  'Choose a Facebook Page':
      'Escolha uma página do Facebook',
  'This Facebook account manages several Pages. Choose the Page PostDee should post to.':
      'Esta conta do Facebook gerencia várias páginas. Escolha a página onde a PostDee deve postar.',
  'Setting up your Facebook Page...':
      'Configurando sua página do Facebook...',
  'Your Facebook Page is still being set up. Wait a moment, then tap refresh.':
      'Sua página do Facebook ainda está sendo configurada. Aguarde um momento e toque em atualizar.',
  'Finishing the connection...':
      'Finalizando a conexão...',
  'The connection is not finished yet. Wait a moment, then tap refresh.':
      'A conexão ainda não foi concluída. Aguarde um momento e toque em atualizar.',
  'No Facebook Page was shared. Connect again and choose a Page.':
      'Nenhuma página do Facebook foi compartilhada. Conecte de novo e escolha uma página.',
  'This Page cannot be used. Please choose again.':
      'Esta página não pode ser usada. Escolha de novo.',
  'Could not choose the Page. Please try again.':
      'Não foi possível escolher a página. Tente de novo.',
  'You sign in on the platform\'s own page. PostDee never sees your password.':
      'Você entra na página da própria plataforma. A PostDee nunca vê sua senha.',
  '{count} AI credit left':
      'Resta {count} crédito de IA',
  '{count} AI credits left':
      'Restam {count} créditos de IA',
  'Monthly ':
      'Mensal ',
  '{count} credit used':
      '{count} crédito usado',
  '{count} credits used':
      '{count} créditos usados',
  ' / {count} credit':
      ' / {count} crédito',
  ' / {count} credits':
      ' / {count} créditos',
  '{count} AI credits left for captions · Monthly credits remaining: {remaining} of {limit}':
      'Restam {count} créditos de IA para legendas · Créditos mensais restantes: {remaining} de {limit}',
  '+ {count} purchased credit':
      '+ {count} crédito comprado',
  '+ {count} purchased credits':
      '+ {count} créditos comprados',
  'Verify your phone to get {count} free post unit per month':
      'Verifique seu celular para ganhar {count} unidade de post grátis por mês',
  'Verify your phone to get {count} free post credit per month':
      'Verifique seu celular para ganhar {count} crédito de post grátis por mês',
  'Verify your phone to get {count} free post units per month':
      'Verifique seu celular para ganhar {count} unidades de post grátis por mês',
  '{count} post unit left':
      'Resta {count} unidade de post',
  '{count} post credit left':
      'Resta {count} crédito de post',
  '{count} post units left':
      'Restam {count} unidades de post',
  'today':
      'hoje',
  'Clip set from {time}':
      'Conjunto de clipes de {time}',
  'Draft from {time}':
      'Rascunho de {time}',
  'Direct post: account check pending':
      'Post direto: verificação da conta pendente',
  'Direct post: up to {seconds} seconds':
      'Post direto: até {seconds} segundos',
  'Send as draft':
      'Enviar como rascunho',
  'Send as TikTok draft':
      'Enviar como rascunho no TikTok',
  '{min}–{max} seconds':
      '{min}–{max} segundos',
  'Up to {seconds} seconds':
      'Até {seconds} segundos',
  '{seconds} seconds too long':
      '{seconds} segundos a mais',
  'Account check pending':
      'Verificação da conta pendente',
  'Within time limit':
      'Dentro do limite de tempo',
  'PostDee limit: {seconds} seconds':
      'Limite da PostDee: {seconds} segundos',
  'Checking TikTok account...':
      'Verificando a conta do TikTok...',
  'Could not check the account limit':
      'Não foi possível verificar o limite da conta',
  'This clip: {seconds} seconds · Via PostDee':
      'Este clipe: {seconds} segundos · Via PostDee',
  'This clip: {seconds} seconds':
      'Este clipe: {seconds} segundos',
  'Limits when sending through PostDee':
      'Limites ao enviar pela PostDee',
  'Finish TikTok drafts in the TikTok app.':
      'Finalize seus rascunhos no app do TikTok.',
  'Landscape clips get black bars to post as Shorts.':
      'Clipes horizontais têm barras pretas no Shorts.',
  'TikTok requires a video no longer than {limit}':
      'O TikTok exige um vídeo de no máximo {limit}',
  '{count} minute':
      '{count} minuto',
  '{count} minutes':
      '{count} minutos',
  '{count} second':
      '{count} segundo',
  '{count} seconds':
      '{count} segundos',
  '{value} min':
      '{value} min',
  'YouTube Shorts requires a video no longer than 3 minutes':
      'O YouTube Shorts exige um vídeo de no máximo 3 minutos',
  'Instagram Reels requires a video from 3 seconds to 15 minutes long':
      'O Instagram Reels exige um vídeo de 3 segundos a 15 minutos',
  'Facebook Reels requires a video from 3 seconds to 1 minute 30 seconds long':
      'O Facebook Reels exige um vídeo de 3 segundos a 1 minuto e 30 segundos',
  '. This video cannot be posted to this channel.':
      '. Este vídeo não pode ser postado neste canal.',
  '. Deselect this channel or choose another video.':
      '. Desmarque este canal ou escolha outro vídeo.',
  '. Choose “Trim video to fit” or “Split into parts” below, or choose another video.':
      '. Escolha “Cortar o vídeo no tamanho certo” ou “Dividir em partes” abaixo, ou escolha outro vídeo.',
  '. Choose “Trim video to fit” below, or choose another video.':
      '. Escolha “Cortar o vídeo no tamanho certo” abaixo, ou escolha outro vídeo.',
  '. Choose “Split into parts” below, or choose another video.':
      '. Escolha “Dividir em partes” abaixo, ou escolha outro vídeo.',
  '. Check the original submission before starting a new post request.':
      '. Confira o envio original antes de iniciar uma nova solicitação de post.',
  '. Check the earlier post before sending again.':
      '. Confira o post anterior antes de enviar de novo.',
  'Account {number}':
      'Conta {number}',
  'Rename account':
      'Renomear conta',
  'Pick a name that is easy to recognise, such as a shop or brand name.':
      'Escolha um nome fácil de reconhecer, como o nome da loja ou da marca.',
  'Account name':
      'Nome da conta',
  'Use the default name':
      'Usar o nome padrão',
  'This name cannot be used. Use plain text up to {count} characters.':
      'Este nome não pode ser usado. Use texto simples com até {count} caracteres.',
  'Could not rename. Please try again.':
      'Não foi possível renomear. Tente de novo.',
  'This set is over your plan':
      'Este conjunto excede seu plano',
  'Its accounts stay connected but cannot post until you upgrade or use this set instead of another.':
      'As contas dele continuam conectadas, mas não podem postar até você fazer upgrade ou usar este conjunto no lugar de outro.',
  'Use this set instead':
      'Usar este conjunto em vez disso',
  'See plans':
      'Ver planos',
  'Available on the {plan} plan':
      'Disponível no plano {plan}',
  'Upgrade your plan to use this account':
      'Faça upgrade do plano para usar esta conta',
  'Upgrade to connect another set of TikTok, YouTube, Instagram and Facebook.':
      'Faça upgrade para conectar outro conjunto de TikTok, YouTube, Instagram e Facebook.',
  'Choose which set to swap out':
      'Escolha qual conjunto substituir',
  'The swapped-out set stays connected but cannot post until you choose it again.':
      'O conjunto substituído continua conectado, mas não pode postar até você escolhê-lo de novo.',
  '{name} can post now.':
      '{name} já pode postar.',
  'Could not change the account set. Please try again.':
      'Não foi possível alterar o conjunto de contas. Tente de novo.',
  'Locked':
      'Bloqueado',
  'Add a set':
      'Adicionar conjunto',
  'Add a set to use this account':
      'Adicione um conjunto para usar esta conta',
  'Its accounts stay connected but cannot post until you add a set, upgrade or use this set instead of another.':
      'As contas dele continuam conectadas, mas não podem postar até você adicionar um conjunto, fazer upgrade ou usar este conjunto no lugar de outro.',
  'Add a set or upgrade to connect another set of TikTok, YouTube, Instagram and Facebook.':
      'Adicione um conjunto ou faça upgrade para conectar outro conjunto de TikTok, YouTube, Instagram e Facebook.',
  'Channels in {set} will be disconnected from {date} because the extra set you bought has ended. Add the set again to keep them.':
      'Os canais de {set} serão desconectados a partir de {date} porque o conjunto adicional que você comprou terminou. Adicione o conjunto de novo para mantê-los.',
  'The new number of sets starts at your next renewal.':
      'O novo número de conjuntos começa na sua próxima renovação.',
  'You now have {count} sets.':
      'Agora você tem {count} conjuntos.',
  'The store could not take the payment for your extra sets. Update your payment method in the store to keep them.':
      'A loja não conseguiu cobrar seus conjuntos adicionais. Atualize sua forma de pagamento na loja para mantê-los.',
  'You still pay for {count} extra sets, but the Basic plan cannot use them. Subscribe to a plan to use them, or cancel in the store.':
      'Você ainda paga por {count} conjuntos adicionais, mas o plano Basic não pode usá-los. Assine um plano para usá-los ou cancele na loja.',
  'You pay for {paid} extra sets but can use {usable}, because the most is {max} sets. You can lower the number in the store.':
      'Você paga por {paid} conjuntos adicionais, mas pode usar {usable}, porque o máximo é {max} conjuntos. Você pode diminuir o número na loja.',
  'Your extra sets will not renew. They stay available until {date}.':
      'Seus conjuntos adicionais não serão renovados. Eles continuam disponíveis até {date}.',
  '{total} sets: {included} in plan + {bought} extra':
      '{total} conjuntos: {included} no plano + {bought} adicionais',
  'Could not open subscription management. Open it from your app store settings.':
      'Não foi possível abrir o gerenciamento de assinaturas. Abra pelas configurações da loja de apps.',
  'Add account sets':
      'Adicionar conjuntos de contas',
  'Each set connects one TikTok, YouTube, Instagram and Facebook account.':
      'Cada conjunto conecta uma conta de TikTok, YouTube, Instagram e Facebook.',
  'Could not load account sets. Please try again.':
      'Não foi possível carregar os conjuntos de contas. Tente de novo.',
  'This option is no longer available. Please choose again.':
      'Esta opção não está mais disponível. Escolha de novo.',
  'You already have this number of sets.':
      'Você já tem esse número de conjuntos.',
  'Could not load the price. Please try again.':
      'Não foi possível carregar o preço. Tente de novo.',
  'PostDee has not received your latest purchase details yet. Tap "Check again" before buying.':
      'A PostDee ainda não recebeu os dados da sua última compra. Toque em "Verificar de novo" antes de comprar.',
  'More than one extra set subscription is active in the store. Cancel the one you do not use in the store first.':
      'Há mais de uma assinatura de conjuntos adicionais ativa na loja. Primeiro cancele na loja a que você não usa.',
  'A purchase is starting. Please wait.':
      'Uma compra está começando. Aguarde.',
  'The app store received your purchase, but PostDee has not confirmed it yet. Check again without buying again.':
      'A loja de apps recebeu sua compra, mas a PostDee ainda não a confirmou. Verifique de novo sem comprar outra vez.',
  'Extra sets cannot be bought right now. Please try again later.':
      'Não é possível comprar conjuntos adicionais agora. Tente de novo mais tarde.',
  'This PostDee account is being deleted, so nothing can be bought.':
      'Esta conta PostDee está sendo excluída, então não é possível comprar nada.',
  'The Basic plan cannot add sets. Subscribe to a plan first, then add sets.':
      'O plano Basic não pode adicionar conjuntos. Primeiro assine um plano e depois adicione conjuntos.',
  'Sets cannot be added during a trial. Subscribe to a plan first, then add sets.':
      'Não é possível adicionar conjuntos durante um período de teste. Primeiro assine um plano e depois adicione conjuntos.',
  'You already have the most sets: {count}.':
      'Você já tem o máximo de conjuntos: {count}.',
  '1 extra set':
      '1 conjunto adicional',
  '{count} extra sets':
      '{count} conjuntos adicionais',
  'Loading account sets':
      'Carregando conjuntos de contas',
  'Total {count} sets':
      '{count} conjuntos no total',
  'No store price yet':
      'Ainda sem preço na loja',
  'Current':
      'Atual',
  'Starts at your next renewal':
      'Começa na sua próxima renovação',
  'Could not load prices. Please try again.':
      'Não foi possível carregar os preços. Tente de novo.',
  'Subscribe':
      'Assinar',
  'Change number of sets':
      'Alterar número de conjuntos',
  'Renews every month until you cancel. Cancel any time in the store. More sets start now and the store charges only the difference; fewer sets start at your next renewal.':
      'Renova todo mês até você cancelar. Cancele quando quiser na loja. Se aumentar os conjuntos, começa agora e a loja cobra só a diferença; se diminuir, começa na sua próxima renovação.',
  'Manage in the app store':
      'Gerenciar na loja de apps',
  'This set is over your plan, so you cannot connect accounts to it. Use this set instead or upgrade first.':
      'Este conjunto excede seu plano, então você não pode conectar contas a ele. Use este conjunto em vez disso ou faça upgrade primeiro.',
  'Your account sets have changed. Refresh and try again.':
      'Seus conjuntos de contas mudaram. Atualize e tente de novo.',
  'This account set is over your plan, so it cannot post. Choose another account or upgrade.':
      'Este conjunto de contas excede seu plano, então não pode postar. Escolha outra conta ou faça upgrade.',
  'The chosen account has changed. Choose the account to post to again.':
      'A conta escolhida mudou. Escolha de novo a conta onde quer postar.',
  'A selected channel has no account to post to any more. Check your channels and try again.':
      'Um canal selecionado não tem mais uma conta para postar. Confira seus canais e tente de novo.',
  'It is too close to the posting time to reschedule.':
      'Está muito perto do horário do post para reagendar.',
  'This post is about to go out, so it can no longer be canceled.':
      'Este post está prestes a sair, então não pode mais ser cancelado.',
  'This post is already live on at least one channel, so it was kept.':
      'Este post já está no ar em pelo menos um canal, então foi mantido.',
  'The uploaded clip file expired and was deleted. This post was not sent and used no post credits. Send again and the clip will be uploaded again.':
      'O arquivo do clipe enviado expirou e foi excluído. Este post não foi enviado e não usou créditos de post. Envie de novo e o clipe será enviado outra vez.',
  'This post is about to go out, so it can no longer be edited or canceled.':
      'Este post está prestes a sair, então não pode mais ser editado nem cancelado.',
  'Saving as a Facebook Page draft is not available right now, so this post was not sent. Choose Publish to Page and try again.':
      'Salvar como rascunho da página do Facebook não está disponível agora, então este post não foi enviado. Escolha Publicar na página e tente de novo.',
  'Saving as a Page draft is not available right now. This video will be published to the Page.':
      'Salvar como rascunho da página não está disponível agora. Este vídeo será publicado na página.',
  'Saving as a Page draft is not available right now.':
      'Salvar como rascunho da página não está disponível agora.',
  'Choose Publish to Page before saving.':
      'Escolha Publicar na página antes de salvar.',
  'The chosen account must be connected again before posting. Reconnect it on the Connect channels screen, then try again.':
      'A conta escolhida precisa ser conectada de novo antes de postar. Reconecte-a na tela Conectar canais e tente de novo.',
  'Not sent: this account needs to be connected again. Reconnect it on the Connect channels screen, then post again.':
      'Não enviado: esta conta precisa ser conectada de novo. Reconecte-a na tela Conectar canais e poste de novo.',
  'Reconnect account':
      'Reconectar conta',
  'This copy of PostDee can\'t be verified. Install it from Google Play or the App Store.':
      'Não é possível verificar esta cópia da PostDee. Instale pelo Google Play ou pela App Store.',
  'TikTok did not accept this post. Check the TikTok account and the video before trying again.':
      'O TikTok não aceitou este post. Confira a conta do TikTok e o vídeo antes de tentar de novo.',
  'YouTube did not accept this post. Check the YouTube channel and the video before trying again.':
      'O YouTube não aceitou este post. Confira o canal do YouTube e o vídeo antes de tentar de novo.',
  'Instagram did not accept this post. Check the Instagram account and the video before trying again.':
      'O Instagram não aceitou este post. Confira a conta do Instagram e o vídeo antes de tentar de novo.',
  'Facebook did not accept this post. Check the Facebook Page and the video before trying again.':
      'O Facebook não aceitou este post. Confira a página do Facebook e o vídeo antes de tentar de novo.',
  'This post could not be prepared for publishing. Check the video and the post settings before trying again.':
      'Não foi possível preparar este post para publicação. Confira o vídeo e as configurações do post antes de tentar de novo.',
  'The YouTube upload limit was reached, so this video was not posted. This is not a problem with your video. Try again later.':
      'O limite de envios do YouTube foi atingido, então este vídeo não foi postado. Não é um problema com o seu vídeo. Tente de novo mais tarde.',
  'PostDee could not prepare this video for posting. Save it again from your editing app, then try again.':
      'A PostDee não conseguiu preparar este vídeo para postar. Salve de novo no seu app de edição e tente outra vez.',
  'Your connected channels will be disconnected on {date} because PostDee wasn\'t used for a while. Keep using the app to keep them.':
      'Seus canais conectados serão desconectados em {date} porque a PostDee não foi usada por um tempo. Continue usando o app para mantê-los.',
  'Channels in {set} will be disconnected from {date} because the set is beyond what your plan includes. Renew your plan to keep them.':
      'Os canais de {set} serão desconectados a partir de {date} porque o conjunto passa do que seu plano inclui. Renove seu plano para mantê-los.',
  'Channels in {set} lost their connection and will be removed from {date}. Reconnect them to keep this set.':
      'Os canais de {set} perderam a conexão e serão removidos a partir de {date}. Reconecte-os para manter este conjunto.',
  'This post was not sent. Post it again.':
      'Este post não foi enviado. Poste de novo.',
  'Direct posts to TikTok are always public.':
      'Os posts diretos no TikTok são sempre públicos.',
  'By posting, you agree to TikTok’s Music Usage Confirmation.':
      'Ao postar, você concorda com a Confirmação de uso de música do TikTok.',
  'The caption is not sent with the TikTok draft. Write it in the TikTok app when you post.':
      'A legenda não é enviada com o rascunho no TikTok. Escreva no app do TikTok quando for postar.',
  'Unlimited posts':
      'Posts ilimitados',
  'On every plan, each social account can post up to 15 times a day per channel.':
      'Em todos os planos, cada conta de rede social pode postar até 15 vezes por dia em cada canal.',
  '{platform} allows up to {limit} posts per account each day. Choose another time.':
      'O {platform} permite até {limit} posts por conta por dia. Escolha outro horário.',
  '{platform} accepts up to {limit} drafts per account each day. Choose another time.':
      'O {platform} aceita até {limit} rascunhos por conta por dia. Escolha outro horário.',
  '{platform} has reached its daily post limit for this account. Choose another time.':
      'O {platform} atingiu o limite diário de posts desta conta. Escolha outro horário.',
  '{platform} has reached its daily draft limit for this account. Choose another time.':
      'O {platform} atingiu o limite diário de rascunhos desta conta. Escolha outro horário.',
  'A selected channel has reached its daily post limit. Choose another time.':
      'Um canal selecionado atingiu o limite diário de posts. Escolha outro horário.',
  'Creating posts on the web is not available yet':
      'Ainda não é possível criar posts no site',
  'For now, create and schedule posts in the mobile app. You can view your posts and channels on this website.':
      'Por enquanto, crie e agende posts no app de celular. Você pode ver seus posts e canais neste site.',
  'Use the same account as the mobile app':
      'Use a mesma conta do app de celular',
  'Your channels and posts are all here':
      'Todos os seus canais e posts estão aqui',
  'Upload clips straight from your computer':
      'Envie clipes direto do seu computador',
  'Monday':
      'Segunda-feira',
  'Tuesday':
      'Terça-feira',
  'Wednesday':
      'Quarta-feira',
  'Thursday':
      'Quinta-feira',
  'Friday':
      'Sexta-feira',
  'Saturday':
      'Sábado',
  'Sunday':
      'Domingo',
};
