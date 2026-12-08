import request from 'supertest';
import { describe, expect, it } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import { createPublicStoreLinkHostRouter, isPublicStoreLinkAssetPath } from './linkInBioPublicHost.js';
import { linkInBioPlatformLogoFiles } from './linkInBioPlatformLogos.js';
import { isReservedLinkInBioSlug } from './linkInBioSlugPolicy.js';

const page = {
  storeName: 'ร้านของดี',
  slug: 'my-shop',
  links: [{ id: 'shop', title: 'เลือกซื้อสินค้า', url: 'https://example.com/shop' }]
};
const shortLinkApp = () => createApp({
  config: readServerConfig({ PUBLIC_STORE_LINK_BASE_URL: 'https://postdee.link' }),
  now: () => new Date('2026-11-15T10:00:00Z')
});
// Each page render carries a fresh style nonce.
const withoutNonce = (html: string) => html.replace(/nonce="[^"]*"/g, 'nonce=""');
const publish = (app: ReturnType<typeof createApp>, userId = 'owner') =>
  request(app).post('/link-in-bio/publish').set('x-postdee-user-id', userId).send(page);

describe('short public store links', () => {
  // The short-link root sends visitors to the website (2026-12-08); it used to
  // serve a Thai-only page of its own. Legal pages stay on this host.
  it('sends the short-link root to the PostDee website and keeps the legal pages', async () => {
    const app = shortLinkApp();
    const home = await request(app).get('/').set('Host', 'postdee.link').expect(301);
    expect(home.headers.location).toBe('https://postdee.app/');
    expect(home.headers['cache-control']).toBe('public, max-age=3600');
    expect(home.headers['content-security-policy']).toContain("default-src 'none'");
    const head = await request(app).head('/').set('Host', 'PostDee.Link:443').expect(301);
    expect(head.headers.location).toBe('https://postdee.app/');
    await request(app).get('/').set('Host', 'postdee.link.evil.example')
      .set('X-Forwarded-Host', 'postdee.link').expect(404);
    await request(app).get('/').expect(404);
    await request(app).post('/').set('Host', 'postdee.link').expect(404);
    for (const path of ['/privacy', '/terms']) {
      await request(app).get(path).set('Host', 'postdee.link').expect(200);
    }
  });

  it('returns publicUrl on the short-link host and keeps publicPath for installed apps', async () => {
    const app = shortLinkApp();
    const published = await publish(app).set('Host', 'attacker.invalid').expect(200);
    expect(published.body.profile).toMatchObject({ publicPath: '/p/my-shop', publicUrl: 'https://postdee.link/my-shop' });
    const read = await request(app).get('/link-in-bio').set('x-postdee-user-id', 'owner').expect(200);
    expect(read.body).toEqual(published.body);
    const unpublished = await request(app).delete('/link-in-bio/publish').set('x-postdee-user-id', 'owner').expect(200);
    expect(unpublished.body.profile).toMatchObject({ isPublished: false, publicPath: null, publicUrl: null });
    await request(app).get('/link-in-bio').set('x-postdee-user-id', 'stranger').expect(200, { status: 'ok', profile: null });
  });

  it('keeps every response and route exactly as before when the setting is unset', async () => {
    const app = createApp();
    const published = await publish(app).expect(200);
    expect(published.body.profile.publicPath).toBe('/p/my-shop');
    expect(published.body.profile).not.toHaveProperty('publicUrl');
    const unpublished = await request(app).delete('/link-in-bio/publish').set('x-postdee-user-id', 'owner').expect(200);
    expect(unpublished.body.profile).not.toHaveProperty('publicUrl');
    await publish(app).expect(200);
    await request(app).get('/my-shop').set('Host', 'postdee.link').expect(404);
    await request(app).get('/link-in-bio').set('Host', 'postdee.link').set('x-postdee-user-id', 'owner').expect(200);
  });

  it('serves /<slug> on the short-link host with tracking parameters and a trailing slash', async () => {
    const app = shortLinkApp();
    await publish(app).expect(200);
    const viaApiHost = await request(app).get('/p/my-shop').expect(200);
    for (const path of ['/my-shop', '/my-shop/', '/my-shop?utm_source=tiktok&fbclid=abc', '/p/my-shop']) {
      const viaShortHost = await request(app).get(path).set('Host', 'PostDee.Link').expect(200);
      expect(withoutNonce(viaShortHost.text), path).toBe(withoutNonce(viaApiHost.text));
      expect(viaShortHost.text, path).toContain(page.storeName);
      expect(viaShortHost.headers['cache-control'], path).toBe('no-store');
      expect(viaShortHost.headers['content-security-policy'], path).toContain("img-src 'self'");
    }
    await request(app).head('/my-shop').set('Host', 'postdee.link:443').expect(200);
    const missing = await request(app).get('/other-shop').set('Host', 'postdee.link').set('Accept-Language', 'en').expect(404);
    expect(withoutNonce(missing.text))
      .toBe(withoutNonce((await request(app).get('/p/other-shop').set('Accept-Language', 'en').expect(404)).text));
  });

  // Slugs are saved in lowercase; capitals used to show a blank page (2026-12-08).
  it('redirects a store name typed with capitals to its lowercase address', async () => {
    const app = shortLinkApp();
    await publish(app).expect(200);
    for (const [path, location] of [
      ['/MY-SHOP', '/my-shop'], ['/My-Shop/', '/my-shop'], ['/My-Shop?utm_source=line&x=1', '/my-shop?utm_source=line&x=1'],
      ['/p/My-Shop', '/p/my-shop']
    ]) {
      const moved = await request(app).get(path).set('Host', 'postdee.link').expect(301);
      expect(moved.headers.location, path).toBe(location);
      expect(moved.headers['cache-control'], path).toBe('no-store');
    }
    const followed = await request(app).get('/my-shop?utm_source=line&x=1').set('Host', 'postdee.link').expect(200);
    expect(followed.text).toContain(page.storeName);
    // The API host keeps its /p/<slug> form.
    const apiHost = await request(app).get('/p/My-Shop/?ref=bio').expect(301);
    expect(apiHost.headers.location).toBe('/p/my-shop?ref=bio');
    // Only a store that exists is redirected.
    const missing = await request(app).get('/Other-Shop').set('Host', 'postdee.link').set('Accept-Language', 'th').expect(404);
    expect(missing.text).toContain('<h1>ไม่พบลิงก์ร้านนี้</h1>');
    await request(app).get('/p/Other-Shop').expect(404);
    expect(isPublicStoreLinkAssetPath('/p/My-Shop')).toBe(true);
    expect(isPublicStoreLinkAssetPath('/p/My-Shop/images/logo')).toBe(false);
  });

  // An unknown store used to answer one line of plain text, and a name that
  // cannot be a store an empty page (2026-12-08).
  it('shows the styled not-found page for unknown and impossible store names', async () => {
    const app = shortLinkApp();
    for (const path of ['/other-shop', '/my--shop', '/ab', '/p/other-shop']) {
      const missing = await request(app).get(path).set('Host', 'postdee.link').set('Accept-Language', 'vi-VN').expect(404);
      expect(missing.headers['content-type'], path).toMatch(/text\/html/);
      expect(missing.text, path).toContain('<html lang="vi">');
      expect(missing.text, path).toContain('<h1>Không tìm thấy Link cửa hàng này</h1>');
      expect(missing.text, path).toContain('href="https://postdee.app/"');
      const nonce = missing.text.match(/<style nonce="([^"]+)"/)?.[1];
      expect(missing.headers['content-security-policy'], path).toContain(`style-src 'nonce-${nonce}'`);
      expect(missing.headers['cache-control'], path).toBe('no-store');
    }
    // File names and deeper paths keep the bare 404.
    for (const path of ['/favicon.ico', '/robots.txt', '/my-shop/extra']) {
      const bare = await request(app).get(path).set('Host', 'postdee.link').expect(404);
      expect(bare.text, path).toBe('');
    }
  });

  it('adds the share preview address only on the short-link host setup', async () => {
    const app = shortLinkApp();
    await publish(app).expect(200);
    const shared = await request(app).get('/my-shop').set('Host', 'postdee.link').expect(200);
    expect(shared.text).toContain('<meta property="og:url" content="https://postdee.link/my-shop">');
    expect(shared.text).toContain('<link rel="canonical" href="https://postdee.link/my-shop">');
    expect(shared.text).toContain('<meta property="og:title" content="ร้านของดี">');
    const plain = createApp();
    await publish(plain).expect(200);
    const unset = await request(plain).get('/p/my-shop').expect(200);
    expect(unset.text).toContain('<meta property="og:title" content="ร้านของดี">');
    expect(unset.text).not.toContain('og:url');
  });

  it('serves the store page assets on the short-link host', async () => {
    const app = shortLinkApp();
    const platformLogo = Object.values(linkInBioPlatformLogoFiles)[0];
    for (const path of ['/profile-fonts/prompt-regular.ttf', '/profile-decorations/paper.png', `/profile-platforms/${platformLogo}`]) {
      await request(app).get(path).set('Host', 'postdee.link').expect(200);
    }
    for (const path of ['/p/my-shop', '/p/my-shop/images/logo', '/p/my-shop/images/cover', '/profile-fonts/anuphan-semibold.ttf']) {
      expect(isPublicStoreLinkAssetPath(path), path).toBe(true);
    }
    for (const path of ['/link-in-bio', '/p/my-shop/images', '/p/my-shop/other/logo', '/profile-fonts', '/admin/app.js', '/uploads/x']) {
      expect(isPublicStoreLinkAssetPath(path), path).toBe(false);
    }
  });

  it('answers 404 for API routes on the short-link host and leaves the API host unchanged', async () => {
    const app = shortLinkApp();
    await publish(app).expect(200);
    // '/MY-SHOP' left this list on 2026-12-08: it now redirects to '/my-shop'.
    for (const path of ['/link-in-bio', '/admin', '/posts', '/subscriptions/me', '/support/chat', '/p', '/my--shop', '/my-shop/extra']) {
      await request(app).get(path).set('Host', 'postdee.link').set('x-postdee-user-id', 'owner').expect(404);
    }
    await request(app).post('/my-shop').set('Host', 'postdee.link').expect(404);
    await request(app).post('/link-in-bio/publish').set('Host', 'postdee.link').set('x-postdee-user-id', 'owner').send(page).expect(404);
    await request(app).get('/health').set('Host', 'postdee.link').expect(200, { status: 'ok', service: 'postdee-api' });
    await request(app).get('/my-shop').expect(404);
    await request(app).get('/my-shop').set('Host', 'postdee.link.evil.example').expect(404);
    await request(app).get('/link-in-bio').set('x-postdee-user-id', 'owner').expect(200);
    await request(app).get('/health').expect(200);
  });

  it('keeps the health check name out of store names', () => {
    expect(isReservedLinkInBioSlug('health')).toBe(true);
  });

  // Google Play's Data safety form needs a deletion request address; the
  // short name keeps working when the stores move from Staging to Production.
  it('serves the public account deletion page on the short-link host and reserves its name', async () => {
    const app = shortLinkApp();
    for (const path of ['/account-deletion', '/account-deletion/']) {
      const response = await request(app).get(path).set('Host', 'postdee.link').expect(200);
      expect(response.headers['content-type'], path).toContain('text/html');
      expect(response.text, path).toContain('postdee.support@gmail.com');
    }
    await request(app).head('/account-deletion').set('Host', 'postdee.link').expect(200);
    await request(app).post('/account-deletion').set('Host', 'postdee.link').expect(404);
    for (const path of ['/account-deletion/en', '/account-deletions', '/account/deletion-readiness', '/account']) {
      await request(app).get(path).set('Host', 'postdee.link').expect(404);
    }
    expect(isReservedLinkInBioSlug('account-deletion')).toBe(true);
  });
});

describe('short-link host TikTok callback', () => {
  // The router alone: the callback route itself exists only with TIKTOK_PUBLISHER=direct.
  const route = (method: string, path: string) => {
    const router = createPublicStoreLinkHostRouter('https://postdee.link');
    let passed = false;
    let status: number | undefined;
    const request = { method, path, url: path, headers: { host: 'postdee.link' } };
    const response = { status: (code: number) => { status = code; return { end: () => undefined }; } };
    router(request as never, response as never, () => { passed = true; });
    return { passed, status };
  };

  it('lets the direct TikTok callback through so the redirect URI may use this host', () => {
    expect(route('GET', '/social-connections/tiktok/callback')).toEqual({ passed: true, status: undefined });
    // Nothing else under that prefix, and never a write.
    expect(route('GET', '/social-connections/refresh')).toEqual({ passed: false, status: 404 });
    expect(route('GET', '/social-connections/tiktok/callback/extra')).toEqual({ passed: false, status: 404 });
    expect(route('POST', '/social-connections/tiktok/callback')).toEqual({ passed: false, status: 404 });
  });
});
