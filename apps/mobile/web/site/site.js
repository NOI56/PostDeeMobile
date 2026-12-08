// PostDee front page behaviour: language, and fetching the app code early
// when someone is about to enter. Every visitor sees the same "sign in" and
// "start free" buttons; a browser that is still signed in goes straight to
// Home at /app/ (owner, 2026-12-03: "open the app" read like the phone app).
(function () {
  'use strict';
  // The PostDee app's Google Play page. Empty until the Play listing is
  // public; then set it here, once, to the listing's address
  // (https://play.google.com/store/apps/details?id=...) and every "get the
  // app" link on the page appears with it. While it is empty the links stay
  // hidden and the page looks as before (launch audit 2026-12-08, B24).
  var PLAY_STORE_URL = '';

  var root = document.documentElement;
  if (root.getAttribute('data-mode') !== 'site') return;
  var copy = window.PostDeeSiteCopy || {};
  // The app saves its language here (shared_preferences on the web), so the
  // front page and the app stay in the same language.
  var LANGUAGE_KEY = 'flutter.postdee_language';
  // Spanish and Portuguese are offered on the Staging site only (index.html
  // sets data-staging-languages there); everywhere else their picker entries
  // go away and they cannot be chosen.
  var stagingLanguages = root.hasAttribute('data-staging-languages');
  var STAGING_ONLY = { es: true, pt: true };
  if (!stagingLanguages) {
    each('[data-staging-language]', function (el) {
      el.parentNode.removeChild(el);
    });
  }

  function each(selector, fn) {
    var list = document.querySelectorAll(selector);
    for (var i = 0; i < list.length; i++) fn(list[i]);
  }

  function applyLanguage(lang) {
    var table = copy[lang] || copy.th;
    if (!table) return;
    each('[data-i18n]', function (el) {
      var text = table[el.getAttribute('data-i18n')];
      if (typeof text === 'string') el.textContent = text;
    });
    each('[data-i18n-aria]', function (el) {
      var text = table[el.getAttribute('data-i18n-aria')];
      if (typeof text === 'string') el.setAttribute('aria-label', text);
    });
    each('[data-i18n-href]', function (el) {
      var href = table[el.getAttribute('data-i18n-href')];
      if (typeof href === 'string') el.setAttribute('href', href);
    });
    if (table['site.title']) document.title = table['site.title'];
    // Search results and share cards read the head's description; the
    // markup holds a bilingual one for visitors without scripts.
    var description = document.querySelector('meta[name="description"]');
    if (description && table['site.description']) {
      description.setAttribute('content', table['site.description']);
    }
    root.setAttribute('data-lang', lang);
    root.setAttribute('lang', { tl: 'fil', es: 'es-419', pt: 'pt-BR' }[lang] || lang);
    each('.js-lang', function (select) { select.value = lang; });
    each('[data-set-lang]', function (button) {
      button.setAttribute('aria-current', button.getAttribute('data-set-lang') === lang ? 'true' : 'false');
    });
    root.removeAttribute('data-copy-pending');
  }

  function chooseLanguage(lang) {
    if (!copy[lang] || (STAGING_ONLY[lang] && !stagingLanguages)) return;
    try { localStorage.setItem(LANGUAGE_KEY, JSON.stringify(lang)); } catch (e) {}
    applyLanguage(lang);
  }

  applyLanguage(root.getAttribute('data-lang') || 'th');

  // "Get the app" links (index.html, class js-get-app, hidden): shown only
  // with a Google Play address, so a half-set value never shows a broken
  // link.
  if (/^https:\/\/play\.google\.com\//.test(PLAY_STORE_URL)) {
    each('.js-get-app', function (link) {
      link.setAttribute('href', PLAY_STORE_URL);
      link.removeAttribute('hidden');
    });
  }
  each('.js-lang', function (select) {
    select.addEventListener('change', function () { chooseLanguage(select.value); });
  });
  each('[data-set-lang]', function (button) {
    button.addEventListener('click', function () {
      chooseLanguage(button.getAttribute('data-set-lang'));
      window.scrollTo(0, 0);
    });
  });

  // Someone pointing at or focusing an app button will likely enter: start
  // downloading the app code then, so the app opens faster. Only once, and
  // not when the browser asks to save data.
  var prefetched = false;
  function prefetchApp() {
    if (prefetched) return;
    prefetched = true;
    var connection = navigator.connection;
    if (connection && connection.saveData) return;
    ['flutter_bootstrap.js', 'main.dart.js'].forEach(function (href) {
      var link = document.createElement('link');
      link.rel = 'prefetch';
      link.href = href;
      document.head.appendChild(link);
    });
  }
  each('.js-app', function (link) {
    link.addEventListener('pointerenter', prefetchApp);
    link.addEventListener('focus', prefetchApp);
    link.addEventListener('touchstart', prefetchApp, { passive: true });
  });
})();
