import type { DeviceTokenStore } from '../devices/deviceTokenStore.js';
import type { AppLanguage } from '../shared/appLanguage.js';
import { sendLocalizedPush } from './localizedPush.js';
import { type PushSender, createMockPushSender } from './pushSender.js';

export type PublishOutcome = 'PUBLISHED' | 'PARTIAL_PUBLISHED' | 'FAILED';

export type PublishNotifier = {
  notifyPublishResult: (input: {
    userId?: string;
    postId: string;
    outcome: PublishOutcome;
  }) => Promise<void>;
};

export const createNoopPublishNotifier = (): PublishNotifier => ({
  notifyPublishResult: async () => undefined
});

const messageForOutcome = (
  outcome: PublishOutcome,
  language: AppLanguage
): { title: string; body: string } => {
  if (language === 'vi') {
    switch (outcome) {
      case 'PUBLISHED': return {
        title: 'Đã gửi video',
        body: 'Video của bạn đã được gửi đến các kênh đã chọn. Nhấn để xem kết quả.'
      };
      case 'PARTIAL_PUBLISHED': return {
        title: 'Đã gửi video đến một số kênh',
        body: 'Không thể gửi video đến một số kênh. Nhấn để xem chi tiết.'
      };
      case 'FAILED': return {
        title: 'Không gửi được video',
        body: 'Không thể gửi video đến các kênh đã chọn. Nhấn để xem chi tiết.'
      };
    }
  }
  if (language === 'tl') {
    switch (outcome) {
      case 'PUBLISHED': return {
        title: 'Naipadala ang video',
        body: 'Naipadala na ang video mo sa mga napiling channel. I-tap para makita ang resulta.'
      };
      case 'PARTIAL_PUBLISHED': return {
        title: 'Naipadala ang video sa ilang channel',
        body: 'Hindi naipadala ang video mo sa ilang channel. I-tap para sa detalye.'
      };
      case 'FAILED': return {
        title: 'Hindi naipadala ang video',
        body: 'Hindi naipadala ang video mo sa mga napiling channel. I-tap para sa detalye.'
      };
    }
  }
  if (language === 'ja') {
    switch (outcome) {
      case 'PUBLISHED': return {
        title: '動画を配信しました',
        body: '選択したチャンネルに動画を送信しました。タップして結果を確認してください。'
      };
      case 'PARTIAL_PUBLISHED': return {
        title: '一部のチャンネルに動画を配信しました',
        body: '一部のチャンネルに動画を送信できませんでした。タップして詳細を確認してください。'
      };
      case 'FAILED': return {
        title: '動画の配信に失敗しました',
        body: '選択したチャンネルに動画を送信できませんでした。タップして詳細を確認してください。'
      };
    }
  }
  if (language === 'es') {
    switch (outcome) {
      case 'PUBLISHED': return {
        title: 'Video enviado',
        body: 'Tu video se envió a los canales elegidos. Toca para ver el resultado.'
      };
      case 'PARTIAL_PUBLISHED': return {
        title: 'Video enviado en parte',
        body: 'Tu video no se pudo enviar a algunos canales. Toca para ver los detalles.'
      };
      case 'FAILED': return {
        title: 'No se pudo enviar el video',
        body: 'Tu video no se pudo enviar a los canales elegidos. Toca para ver los detalles.'
      };
    }
  }
  if (language === 'pt') {
    switch (outcome) {
      case 'PUBLISHED': return {
        title: 'Vídeo enviado',
        body: 'Seu vídeo foi enviado para os canais selecionados. Toque para ver o resultado.'
      };
      case 'PARTIAL_PUBLISHED': return {
        title: 'Vídeo enviado em parte',
        body: 'Não foi possível enviar seu vídeo para alguns canais. Toque para ver os detalhes.'
      };
      case 'FAILED': return {
        title: 'Falha no envio do vídeo',
        body: 'Não foi possível enviar seu vídeo para os canais selecionados. Toque para ver os detalhes.'
      };
    }
  }
  if (language === 'en') {
    switch (outcome) {
      case 'PUBLISHED':
        return {
          title: 'Video delivered',
          body: 'Your video was sent to the selected channels. Tap to view the result.'
        };
      case 'PARTIAL_PUBLISHED':
        return {
          title: 'Video partially delivered',
          body: 'Your video could not be sent to some channels. Tap for details.'
        };
      case 'FAILED':
        return {
          title: 'Video delivery failed',
          body: 'Your video could not be sent to the selected channels. Tap for details.'
        };
    }
  }
  switch (outcome) {
    case 'PUBLISHED':
      return {
        title: 'ส่งคลิปสำเร็จ',
        body: 'ระบบส่งคลิปไปยังช่องทางที่เลือกเรียบร้อยแล้ว แตะเพื่อดูผลลัพธ์'
      };
    case 'PARTIAL_PUBLISHED':
      return {
        title: 'ส่งคลิปสำเร็จบางช่องทาง',
        body: 'บางช่องทางส่งคลิปไม่สำเร็จ แตะเพื่อดูรายละเอียด'
      };
    case 'FAILED':
      return {
        title: 'ส่งคลิปไม่สำเร็จ',
        body: 'ส่งคลิปไปยังช่องทางที่เลือกไม่สำเร็จ แตะเพื่อดูรายละเอียด'
      };
  }
};

/**
 * Sends a push notification to all of a user's registered devices when a publish
 * job finishes. Best-effort: a missing user id, no registered devices, or a
 * sender failure must never affect publishing.
 */
export const createPublishNotifier = ({
  deviceTokenStore,
  pushSender = createMockPushSender()
}: {
  deviceTokenStore: DeviceTokenStore;
  pushSender?: PushSender;
}): PublishNotifier => ({
  notifyPublishResult: async ({ userId, postId, outcome }) => {
    if (!userId) {
      return;
    }

    await sendLocalizedPush({
      userId,
      deviceTokenStore,
      pushSender,
      messageForLanguage: language => messageForOutcome(outcome, language),
      // `outcome` lets an open app pick its result sound; older builds ignore it.
      data: { postId, userId, type: 'publish_result', outcome }
    });
  }
});
