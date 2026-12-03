import type { DeviceTokenStore } from '../devices/deviceTokenStore.js';
import type { AppLanguage } from '../shared/appLanguage.js';
import type { PostProxyGroupCleanupReason } from '../socialConnections/socialConnectionStore.js';
import { sendLocalizedPush } from './localizedPush.js';
import { type PushSender, createMockPushSender } from './pushSender.js';

export const socialAccountSetCleanupPushType = 'social_account_set_cleanup';

export type SocialAccountSetCleanupStage = 'warning' | 'removed';

export type SocialAccountSetCleanupNotice = {
  userId: string;
  stage: SocialAccountSetCleanupStage;
  reason: PostProxyGroupCleanupReason;
  // The set the notice is about. INACTIVE_FREE_ACCOUNT covers every set; the
  // lowest set number is sent.
  setNumber: number;
  // The member's own name for the set, when they gave one.
  setName?: string;
};

export type NotifySocialAccountSetCleanup = (notice: SocialAccountSetCleanupNotice) => Promise<void>;

// Long member-written names are cut so the lock screen stays readable.
const maxSetNameLength = 40;

const readSetLabel = (language: AppLanguage, setNumber: number, setName?: string) => {
  const name = setName?.trim();
  if (name) {
    const shown = name.length > maxSetNameLength ? `${name.slice(0, maxSetNameLength - 1)}…` : name;
    return language === 'ja' ? `「${shown}」` : `"${shown}"`;
  }
  if (language === 'th') return `บัญชี ${setNumber}`;
  if (language === 'ja') return `アカウント${setNumber}`;
  if (language === 'vi') return `Tài khoản ${setNumber}`;
  if (language === 'es') return `Cuenta ${setNumber}`;
  if (language === 'pt') return `Conta ${setNumber}`;
  return `Account ${setNumber}`;
};

type Copy = { title: string; body: string };

const warningCopy = (language: AppLanguage, reason: PostProxyGroupCleanupReason, label: string): Copy => {
  if (reason === 'INACTIVE_FREE_ACCOUNT') {
    if (language === 'en') {
      return {
        title: 'Your connected channels will be disconnected',
        body: "You haven't used PostDee for a while. Your connected channels will be disconnected in a few days. Open the app to keep them."
      };
    }
    if (language === 'vi') {
      return {
        title: 'Các kênh đã kết nối của bạn sẽ bị ngắt kết nối',
        body: 'Bạn đã không dùng PostDee một thời gian. Các kênh đã kết nối sẽ bị ngắt kết nối sau vài ngày. Hãy mở ứng dụng để giữ lại.'
      };
    }
    if (language === 'tl') {
      return {
        title: 'Madidiskonekta ang mga nakakonekta mong channel',
        body: 'Matagal mo nang hindi nagagamit ang PostDee. Madidiskonekta ang mga nakakonekta mong channel sa loob ng ilang araw. Buksan ang app para manatili ang mga ito.'
      };
    }
    if (language === 'es') {
      return {
        title: 'Tus canales conectados se desconectarán',
        body: 'Hace tiempo que no usas PostDee. Tus canales conectados se desconectarán en unos días. Abre la app para conservarlos.'
      };
    }
    if (language === 'pt') {
      return {
        title: 'Seus canais conectados serão desconectados',
        body: 'Você não usa a PostDee há algum tempo. Seus canais conectados serão desconectados em alguns dias. Abra o app para mantê-los.'
      };
    }
    if (language === 'ja') {
      return {
        title: '連携中のチャンネルが解除されます',
        body: 'しばらくPostDeeをご利用いただいていないため、数日後に連携中のチャンネルが解除されます。連携を維持するにはアプリを開いてください。'
      };
    }
    return {
      title: 'ช่องทางที่เชื่อมไว้จะถูกยกเลิกการเชื่อมต่อ',
      body: 'คุณไม่ได้ใช้ PostDee มาสักพักแล้ว ช่องทางที่เชื่อมไว้จะถูกยกเลิกการเชื่อมต่อในอีกไม่กี่วัน เปิดแอปเพื่อเก็บไว้'
    };
  }
  if (reason === 'EXTRA_SET_ENDED') {
    if (language === 'en') {
      return {
        title: `Channels in ${label} will be disconnected`,
        body: `${label} is an extra set that is not renewed. Its connected channels will be disconnected in a few days. Add the set again to keep them.`
      };
    }
    if (language === 'vi') {
      return {
        title: `Các kênh trong ${label} sẽ bị ngắt kết nối`,
        body: `${label} là bộ mua thêm và không được gia hạn. Các kênh đã kết nối sẽ bị ngắt kết nối sau vài ngày. Hãy thêm lại bộ này để giữ lại.`
      };
    }
    if (language === 'tl') {
      return {
        title: `Madidiskonekta ang mga channel sa ${label}`,
        body: `Dagdag na set ang ${label} na hindi na-renew. Madidiskonekta ang mga nakakonekta nitong channel sa loob ng ilang araw. Magdagdag ulit ng set para manatili ang mga ito.`
      };
    }
    if (language === 'es') {
      return {
        title: `Los canales de ${label} se desconectarán`,
        body: `${label} es un conjunto adicional que no se renovó. Sus canales conectados se desconectarán en unos días. Vuelve a agregar el conjunto para conservarlos.`
      };
    }
    if (language === 'pt') {
      return {
        title: `Os canais em ${label} serão desconectados`,
        body: `${label} é um conjunto adicional que não foi renovado. Os canais conectados nele serão desconectados em alguns dias. Adicione o conjunto de novo para mantê-los.`
      };
    }
    if (language === 'ja') {
      return {
        title: `${label}のチャンネルの連携が解除されます`,
        body: `${label}は更新されていない追加セットです。数日後に連携中のチャンネルが解除されます。維持するにはセットをもう一度追加してください。`
      };
    }
    return {
      title: `ช่องทางใน ${label} จะถูกยกเลิกการเชื่อมต่อ`,
      body: `${label} เป็นชุดที่ซื้อเพิ่มและไม่ได้ต่ออายุ ช่องทางที่เชื่อมไว้จะถูกยกเลิกการเชื่อมต่อในอีกไม่กี่วัน ซื้อชุดเพิ่มอีกครั้งเพื่อเก็บไว้`
    };
  }
  if (reason === 'SET_LOCKED') {
    if (language === 'en') {
      return {
        title: `Channels in ${label} will be disconnected`,
        body: `${label} is beyond what your current plan includes. Its connected channels will be disconnected in a few days. Renew your plan to keep them.`
      };
    }
    if (language === 'vi') {
      return {
        title: `Các kênh trong ${label} sẽ bị ngắt kết nối`,
        body: `${label} vượt quá số lượng mà gói hiện tại của bạn bao gồm. Các kênh đã kết nối sẽ bị ngắt kết nối sau vài ngày. Hãy gia hạn gói để giữ lại.`
      };
    }
    if (language === 'tl') {
      return {
        title: `Madidiskonekta ang mga channel sa ${label}`,
        body: `Lampas na ang ${label} sa kasama sa kasalukuyan mong plan. Madidiskonekta ang mga nakakonekta nitong channel sa loob ng ilang araw. I-renew ang plan mo para manatili ang mga ito.`
      };
    }
    if (language === 'es') {
      return {
        title: `Los canales de ${label} se desconectarán`,
        body: `${label} supera lo que incluye tu plan actual. Sus canales conectados se desconectarán en unos días. Renueva tu plan para conservarlos.`
      };
    }
    if (language === 'pt') {
      return {
        title: `Os canais em ${label} serão desconectados`,
        body: `${label} ultrapassa o que o seu plano atual inclui. Os canais conectados nele serão desconectados em alguns dias. Renove seu plano para mantê-los.`
      };
    }
    if (language === 'ja') {
      return {
        title: `${label}のチャンネルの連携が解除されます`,
        body: `${label}は現在のプランに含まれる数を超えています。数日後に連携中のチャンネルが解除されます。維持するにはプランを更新してください。`
      };
    }
    return {
      title: `ช่องทางใน ${label} จะถูกยกเลิกการเชื่อมต่อ`,
      body: `${label} เกินจำนวนที่แพ็กเกจปัจจุบันใช้ได้ ช่องทางที่เชื่อมไว้จะถูกยกเลิกการเชื่อมต่อในอีกไม่กี่วัน ต่ออายุแพ็กเกจเพื่อเก็บไว้`
    };
  }
  if (language === 'en') {
    return {
      title: `Channels in ${label} are disconnected`,
      body: `The channels connected in ${label} lost their connection and will be removed in a few days. Reconnect them to keep this set.`
    };
  }
  if (language === 'vi') {
    return {
      title: `Các kênh trong ${label} đã mất kết nối`,
      body: `Các kênh đã kết nối trong ${label} đã mất kết nối và sẽ bị gỡ sau vài ngày. Hãy kết nối lại để giữ bộ này.`
    };
  }
  if (language === 'tl') {
    return {
      title: `Nawalan ng koneksyon ang mga channel sa ${label}`,
      body: `Nawalan ng koneksyon ang mga channel na nakakonekta sa ${label} at aalisin ang mga ito sa loob ng ilang araw. Ikonekta muli ang mga ito para manatili ang set na ito.`
    };
  }
  if (language === 'es') {
    return {
      title: `Los canales de ${label} perdieron la conexión`,
      body: `Los canales conectados en ${label} perdieron la conexión y se eliminarán en unos días. Vuelve a conectarlos para conservar este conjunto.`
    };
  }
  if (language === 'pt') {
    return {
      title: `Os canais em ${label} perderam a conexão`,
      body: `Os canais conectados em ${label} perderam a conexão e serão removidos em alguns dias. Reconecte-os para manter este conjunto.`
    };
  }
  if (language === 'ja') {
    return {
      title: `${label}のチャンネルの連携が切れました`,
      body: `${label}で連携していたチャンネルの連携が切れたため、数日後に削除されます。このセットを維持するには再連携してください。`
    };
  }
  return {
    title: `ช่องทางใน ${label} หลุดการเชื่อมต่อ`,
    body: `ช่องทางที่เชื่อมไว้ใน ${label} หลุดการเชื่อมต่อแล้ว และจะถูกนำออกในอีกไม่กี่วัน เชื่อมต่อใหม่เพื่อเก็บไว้`
  };
};

const removedCopy = (language: AppLanguage, reason: PostProxyGroupCleanupReason, label: string): Copy => {
  if (reason === 'INACTIVE_FREE_ACCOUNT') {
    if (language === 'en') {
      return {
        title: 'Your channels were disconnected',
        body: "Your connected channels were disconnected because PostDee wasn't used for a while. You can connect again any time on the Connect channels page."
      };
    }
    if (language === 'vi') {
      return {
        title: 'Các kênh của bạn đã bị ngắt kết nối',
        body: 'Các kênh đã kết nối của bạn đã bị ngắt kết nối vì PostDee không được dùng một thời gian. Bạn có thể kết nối lại bất cứ lúc nào tại trang Kết nối kênh.'
      };
    }
    if (language === 'tl') {
      return {
        title: 'Nadiskonekta ang mga channel mo',
        body: 'Nadiskonekta ang mga nakakonekta mong channel dahil matagal nang hindi nagamit ang PostDee. Puwede kang kumonekta muli anumang oras sa pahinang "Ikonekta ang mga channel".'
      };
    }
    if (language === 'es') {
      return {
        title: 'Se desconectaron tus canales',
        body: 'Se desconectaron tus canales conectados porque no usaste PostDee durante un tiempo. Puedes volver a conectarlos cuando quieras en la página Conectar canales.'
      };
    }
    if (language === 'pt') {
      return {
        title: 'Seus canais foram desconectados',
        body: 'Seus canais conectados foram desconectados porque a PostDee não foi usada por um tempo. Você pode conectá-los de novo quando quiser na página Conectar canais.'
      };
    }
    if (language === 'ja') {
      return {
        title: 'チャンネルの連携が解除されました',
        body: 'しばらくPostDeeが使われていなかったため、連携中のチャンネルが解除されました。「チャンネルを連携」ページからいつでも再連携できます。'
      };
    }
    return {
      title: 'ยกเลิกการเชื่อมต่อช่องทางแล้ว',
      body: 'ช่องทางที่เชื่อมไว้ถูกยกเลิกการเชื่อมต่อแล้ว เพราะไม่ได้ใช้ PostDee มาสักพัก เชื่อมต่อใหม่ได้ทุกเมื่อในหน้าเชื่อมต่อช่องทาง'
    };
  }
  if (language === 'en') {
    return {
      title: `Channels in ${label} were disconnected`,
      body: `The channels connected in ${label} were disconnected. You can connect again any time on the Connect channels page.`
    };
  }
  if (language === 'vi') {
    return {
      title: `Các kênh trong ${label} đã bị ngắt kết nối`,
      body: `Các kênh đã kết nối trong ${label} đã bị ngắt kết nối. Bạn có thể kết nối lại bất cứ lúc nào tại trang Kết nối kênh.`
    };
  }
  if (language === 'tl') {
    return {
      title: `Nadiskonekta ang mga channel sa ${label}`,
      body: `Nadiskonekta ang mga channel na nakakonekta sa ${label}. Puwede kang kumonekta muli anumang oras sa pahinang "Ikonekta ang mga channel".`
    };
  }
  if (language === 'es') {
    return {
      title: `Se desconectaron los canales de ${label}`,
      body: `Se desconectaron los canales conectados en ${label}. Puedes volver a conectarlos cuando quieras en la página Conectar canales.`
    };
  }
  if (language === 'pt') {
    return {
      title: `Os canais em ${label} foram desconectados`,
      body: `Os canais conectados em ${label} foram desconectados. Você pode conectá-los de novo quando quiser na página Conectar canais.`
    };
  }
  if (language === 'ja') {
    return {
      title: `${label}のチャンネルの連携が解除されました`,
      body: `${label}で連携していたチャンネルの連携が解除されました。「チャンネルを連携」ページからいつでも再連携できます。`
    };
  }
  return {
    title: `ยกเลิกการเชื่อมต่อช่องทางใน ${label} แล้ว`,
    body: `ช่องทางที่เชื่อมไว้ใน ${label} ถูกยกเลิกการเชื่อมต่อแล้ว เชื่อมต่อใหม่ได้ทุกเมื่อในหน้าเชื่อมต่อช่องทาง`
  };
};

// Never names a provider: customer text says "channels" and the set's name.
export const socialAccountSetCleanupMessage = (
  language: AppLanguage,
  { stage, reason, setNumber, setName }: Omit<SocialAccountSetCleanupNotice, 'userId'>
): Copy => {
  const label = readSetLabel(language, setNumber, setName);
  return stage === 'warning' ? warningCopy(language, reason, label) : removedCopy(language, reason, label);
};

// The reason codes Mobile reads, in pushes and in GET /social-connections
// `cleanupWarnings`.
export const socialAccountSetCleanupReasonCodes: Record<PostProxyGroupCleanupReason, string> = {
  SET_LOCKED: 'set_locked',
  INACTIVE_FREE_ACCOUNT: 'inactive',
  CONNECTIONS_UNHEALTHY: 'connections_unhealthy',
  EXTRA_SET_ENDED: 'extra_set_ended'
};

/**
 * Tells a member that an account set's connected channels will be (or were)
 * disconnected by automatic group cleanup. `userId` lets Mobile ignore a push
 * addressed to another signed-in owner; a tap opens Connect channels.
 */
export const createSocialAccountSetCleanupNotifier = ({
  deviceTokenStore,
  pushSender = createMockPushSender()
}: {
  deviceTokenStore: DeviceTokenStore;
  pushSender?: PushSender;
}): NotifySocialAccountSetCleanup => async ({ userId, ...notice }) => {
  await sendLocalizedPush({
    userId,
    deviceTokenStore,
    pushSender,
    messageForLanguage: (language) => socialAccountSetCleanupMessage(language, notice),
    data: {
      userId,
      type: socialAccountSetCleanupPushType,
      setNumber: String(notice.setNumber),
      stage: notice.stage,
      reason: socialAccountSetCleanupReasonCodes[notice.reason]
    }
  });
};
