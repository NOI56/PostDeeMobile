// PostDee front page behaviour: language, "open the app" for signed-in
// visitors, and fetching the app code early when someone is about to enter.
(function () {
  'use strict';
  var root = document.documentElement;
  if (root.getAttribute('data-mode') !== 'site') return;
  var copy = window.PostDeeSiteCopy || {};
  // The app saves its language here (shared_preferences on the web), so the
  // front page and the app stay in the same language.
  var LANGUAGE_KEY = 'flutter.postdee_language';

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
    root.setAttribute('data-lang', lang);
    root.setAttribute('lang', lang === 'tl' ? 'fil' : lang);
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

  applyLanguage(root.getAttribute('data-lang') || 'th');
  each('.js-lang', function (select) {
    select.addEventListener('change', function () { chooseLanguage(select.value); });
  });
  each('[data-set-lang]', function (button) {
    button.addEventListener('click', function () {
      chooseLanguage(button.getAttribute('data-set-lang'));
      window.scrollTo(0, 0);
    });
  });

  // Signed in already (the app keeps the sign-in in this browser): offer
  // "open the app" instead of sign-in and sign-up. Read-only; never creates
  // the app's storage when it is not there.
  function markSignedIn() { root.classList.add('signed-in'); }
  function isAuthKey(key) { return String(key).indexOf('firebase:authUser:') === 0; }
  try {
    for (var i = 0; i < localStorage.length; i++) {
      if (isAuthKey(localStorage.key(i))) { markSignedIn(); break; }
    }
  } catch (e) {}
  if (!root.classList.contains('signed-in') && window.indexedDB && indexedDB.databases) {
    indexedDB.databases().then(function (databases) {
      var found = databases.some(function (db) { return db.name === 'firebaseLocalStorageDb'; });
      if (!found) return;
      var request = indexedDB.open('firebaseLocalStorageDb');
      request.onupgradeneeded = function () { request.transaction.abort(); };
      request.onsuccess = function () {
        var db = request.result;
        try {
          if (!db.objectStoreNames.contains('firebaseLocalStorage')) { db.close(); return; }
          var keys = db.transaction('firebaseLocalStorage', 'readonly')
            .objectStore('firebaseLocalStorage').getAllKeys();
          keys.onsuccess = function () {
            db.close();
            if ((keys.result || []).some(isAuthKey)) markSignedIn();
          };
          keys.onerror = function () { db.close(); };
        } catch (e) { db.close(); }
      };
    }).catch(function () {});
  }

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
