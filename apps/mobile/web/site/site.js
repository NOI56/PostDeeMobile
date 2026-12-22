// PostDee front page behaviour: language, light or dark, and fetching the app code early
// when someone is about to enter. Every visitor sees the same "sign in" and
// "start free" buttons; a browser that is still signed in goes straight to
// Home at /app/ (owner, 2026-12-03: "open the app" read like the phone app).
(function () {
  'use strict';
  var root = document.documentElement;
  if (root.getAttribute('data-mode') !== 'site') return;
  var copy = window.PostDeeSiteCopy || {};
  // The app saves its language here (shared_preferences on the web), so the
  // front page and the app stay in the same language.
  var LANGUAGE_KEY = 'flutter.postdee_language';
  // The app's own light or dark setting, shared the same way.
  var THEME_KEY = 'flutter.postdee_theme_mode';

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
    each('.js-theme', function (button) { button.title = button.getAttribute('aria-label'); });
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
    if (!copy[lang]) return;
    try { localStorage.setItem(LANGUAGE_KEY, JSON.stringify(lang)); } catch (e) {}
    applyLanguage(lang);
  }

  // The colours are in site.css under html[data-theme]; the head script has
  // already set it from the saved choice.
  var themeColor = document.querySelector('meta[name="theme-color"]');
  var lightThemeColor = themeColor && themeColor.getAttribute('content');
  function applyTheme(theme) {
    var dark = theme === 'dark';
    root.setAttribute('data-theme', dark ? 'dark' : 'light');
    each('.js-theme', function (button) { button.setAttribute('aria-pressed', dark ? 'true' : 'false'); });
    if (themeColor) themeColor.setAttribute('content', dark ? '#0A0A0A' : lightThemeColor);
  }

  applyLanguage(root.getAttribute('data-lang') || 'th');
  applyTheme(root.getAttribute('data-theme'));

  each('.js-theme', function (button) {
    button.addEventListener('click', function () {
      var next = root.getAttribute('data-theme') === 'dark' ? 'light' : 'dark';
      try { localStorage.setItem(THEME_KEY, JSON.stringify(next)); } catch (e) {}
      applyTheme(next);
    });
  });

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
