import { createCipheriv, createDecipheriv, randomBytes } from 'node:crypto';

/**
 * Seals TikTok OAuth tokens before they are stored (AES-256-GCM).
 *
 * Sealed form: `v1.<iv>.<ciphertext>.<auth tag>`, each part base64url.
 * The context (for example `access:<connectionId>`) is bound as additional
 * authenticated data, so a sealed token copied to another connection or from
 * the refresh slot to the access slot does not open.
 *
 * Errors never carry the token, the key or the context.
 */

export type TikTokTokenBox = {
  seal: (token: string, context: string) => string;
  open: (sealed: string, context: string) => string;
};

/** A stored token could not be opened (wrong key, wrong context, or tampered). */
export class TikTokTokenBoxError extends Error {
  constructor() {
    super('Stored TikTok token could not be opened');
    this.name = 'TikTokTokenBoxError';
  }
}

const version = 'v1';
const ivBytes = 12;
const tagBytes = 16;
const keyBytes = 32;
const base64UrlPattern = /^[A-Za-z0-9_-]+$/;

const readKey = (key: string): Buffer => {
  const normalized = typeof key === 'string' ? key.trim().replace(/-/g, '+').replace(/_/g, '/') : '';
  const bytes = Buffer.from(normalized, 'base64');
  if (bytes.length !== keyBytes) {
    throw new Error('TikTok token key must be 32 bytes');
  }
  return bytes;
};

const requireText = (value: string, name: string): string => {
  if (typeof value !== 'string' || value.length === 0) {
    throw new TypeError(`TikTok token box ${name} is required`);
  }
  return value;
};

export const createTikTokTokenBox = ({ key }: { key: string }): TikTokTokenBox => {
  const secret = readKey(key);

  return {
    seal: (token, context) => {
      const plaintext = requireText(token, 'token');
      const aad = Buffer.from(requireText(context, 'context'), 'utf8');
      const iv = randomBytes(ivBytes);
      const cipher = createCipheriv('aes-256-gcm', secret, iv, { authTagLength: tagBytes });
      cipher.setAAD(aad);
      const data = Buffer.concat([cipher.update(plaintext, 'utf8'), cipher.final()]);
      const tag = cipher.getAuthTag();
      return [version, iv.toString('base64url'), data.toString('base64url'), tag.toString('base64url')].join('.');
    },
    open: (sealed, context) => {
      const aad = Buffer.from(requireText(context, 'context'), 'utf8');
      const parts = typeof sealed === 'string' ? sealed.split('.') : [];
      if (parts.length !== 4 || parts[0] !== version || !parts.slice(1).every((part) => base64UrlPattern.test(part))) {
        throw new TikTokTokenBoxError();
      }
      const iv = Buffer.from(parts[1]!, 'base64url');
      const data = Buffer.from(parts[2]!, 'base64url');
      const tag = Buffer.from(parts[3]!, 'base64url');
      if (iv.length !== ivBytes || tag.length !== tagBytes || data.length === 0) {
        throw new TikTokTokenBoxError();
      }
      try {
        const decipher = createDecipheriv('aes-256-gcm', secret, iv, { authTagLength: tagBytes });
        decipher.setAAD(aad);
        decipher.setAuthTag(tag);
        return Buffer.concat([decipher.update(data), decipher.final()]).toString('utf8');
      } catch {
        throw new TikTokTokenBoxError();
      }
    }
  };
};
