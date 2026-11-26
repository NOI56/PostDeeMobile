import { describe, expect, it } from 'vitest';

import { createTikTokTokenBox, TikTokTokenBoxError } from './tikTokTokenBox.js';

const key = Buffer.alloc(32, 7).toString('base64');
const otherKey = Buffer.alloc(32, 9).toString('base64');

describe('TikTok token box', () => {
  it('seals a token so only the same key and context open it', () => {
    const box = createTikTokTokenBox({ key });
    const sealed = box.seal('act.secret-access-token', 'access:conn_1');

    expect(sealed).toMatch(/^v1\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/);
    expect(sealed).not.toContain('secret-access-token');
    expect(box.open(sealed, 'access:conn_1')).toBe('act.secret-access-token');
  });

  it('uses a fresh IV for every seal', () => {
    const box = createTikTokTokenBox({ key });
    expect(box.seal('same', 'refresh:conn_1')).not.toBe(box.seal('same', 'refresh:conn_1'));
  });

  it('accepts the URL-safe base64 form of the key', () => {
    const sealed = createTikTokTokenBox({ key }).seal('token', 'access:conn_1');
    const urlSafe = Buffer.alloc(32, 7).toString('base64url');
    expect(createTikTokTokenBox({ key: urlSafe }).open(sealed, 'access:conn_1')).toBe('token');
  });

  it('refuses another context, so a token cannot be moved to another connection or slot', () => {
    const box = createTikTokTokenBox({ key });
    const sealed = box.seal('token', 'access:conn_1');
    expect(() => box.open(sealed, 'access:conn_2')).toThrow(TikTokTokenBoxError);
    expect(() => box.open(sealed, 'refresh:conn_1')).toThrow(TikTokTokenBoxError);
  });

  it('refuses another key and any tampering', () => {
    const sealed = createTikTokTokenBox({ key }).seal('token', 'access:conn_1');
    expect(() => createTikTokTokenBox({ key: otherKey }).open(sealed, 'access:conn_1')).toThrow(TikTokTokenBoxError);

    const [version, iv, data, tag] = sealed.split('.');
    const flip = (value: string) => {
      const bytes = Buffer.from(value, 'base64url');
      bytes[0] = bytes[0]! ^ 1;
      return bytes.toString('base64url');
    };
    const box = createTikTokTokenBox({ key });
    for (const tampered of [
      [version, flip(iv!), data, tag].join('.'),
      [version, iv, flip(data!), tag].join('.'),
      [version, iv, data, flip(tag!)].join('.'),
      ['v2', iv, data, tag].join('.'),
      [version, iv, data].join('.'),
      'garbage'
    ]) {
      expect(() => box.open(tampered, 'access:conn_1')).toThrow(TikTokTokenBoxError);
    }
  });

  it('never puts the token, key or context in its error messages', () => {
    const box = createTikTokTokenBox({ key });
    const sealed = box.seal('very-secret-token', 'access:conn_1');
    try {
      createTikTokTokenBox({ key: otherKey }).open(sealed, 'access:conn_1');
      expect.unreachable();
    } catch (error) {
      const message = String((error as Error).message);
      expect(message).not.toContain('very-secret-token');
      expect(message).not.toContain(key);
      expect(message).not.toContain('conn_1');
    }
  });

  it('rejects a bad key, an empty token and an empty context', () => {
    expect(() => createTikTokTokenBox({ key: Buffer.alloc(16).toString('base64') }))
      .toThrow('TikTok token key must be 32 bytes');
    const box = createTikTokTokenBox({ key });
    expect(() => box.seal('', 'access:conn_1')).toThrow(TypeError);
    expect(() => box.seal('token', '')).toThrow(TypeError);
  });
});
