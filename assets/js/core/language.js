/* --- LANGUAGE SELECTION --- */
/* Runs in <head>, after the hreflang links, which list the languages of the page and their addresses. */
(function () {
  const STORAGE_KEY = 'macusb-language-preference';
  const DEFAULT_LANGUAGE = 'en';
  const root = document.documentElement;
  const path = window.location.pathname;
  const basePrefix = path === '/macUSB' || path.startsWith('/macUSB/') ? '/macUSB' : '';

  function getStoredLanguage() {
    try {
      return window.localStorage.getItem(STORAGE_KEY);
    } catch (_error) {
      return null;
    }
  }

  function setStoredLanguage(language) {
    try {
      window.localStorage.setItem(STORAGE_KEY, language);
    } catch (_error) {
      // Ignore storage write failures (private mode / blocked storage).
    }
  }

  // Adds the usual script, so zh-CN matches zh-Hans, but zh-TW does not.
  function getLanguageAndScript(tag) {
    try {
      const locale = new Intl.Locale(tag).maximize();
      return `${locale.language}-${locale.script}`;
    } catch (_error) {
      return tag.toLowerCase();
    }
  }

  // The visitor's own choice comes first, then the browser's languages in their order.
  function choose(languages) {
    const stored = getStoredLanguage();
    if (languages.includes(stored)) return stored;

    const preferred = navigator.languages && navigator.languages.length ? navigator.languages : [navigator.language];
    for (const tag of preferred.filter(Boolean)) {
      const match = languages.find((language) => getLanguageAndScript(language) === getLanguageAndScript(tag));
      if (match) return match;
    }
    return DEFAULT_LANGUAGE;
  }

  // English pages have no language in the address: "/pages/…". Others start with it: "/pl/pages/…".
  function getPrefix(language) {
    return language === DEFAULT_LANGUAGE ? basePrefix : `${basePrefix}/${language.toLowerCase()}`;
  }

  // Maps each language of this page to its address on the current host.
  function getPageAddresses() {
    const links = Array.from(document.querySelectorAll('link[rel="alternate"][hreflang]:not([hreflang="x-default"])'));
    return new Map(links.map((link) => [link.hreflang, basePrefix + new URL(link.href).pathname]));
  }

  // Leads the language links to the same page where it is translated, and to the homepage elsewhere.
  function initLanguageLinks(container) {
    const addresses = getPageAddresses();
    container.querySelectorAll('a[data-language]').forEach((link) => {
      const address = addresses.get(link.dataset.language);
      if (address) link.href = address;
      if (link.dataset.language === root.lang) link.setAttribute('aria-current', 'true');
    });
  }

  function rememberChoice(event) {
    const link = event.target.closest && event.target.closest('a[data-language]');
    if (link) setStoredLanguage(link.dataset.language);
  }

  document.addEventListener('click', rememberChoice);
  document.addEventListener('auxclick', rememberChoice);

  window.macUSBLanguage = { choose, getPrefix, initLanguageLinks };

  // Only addresses without a language redirect, so a link to a translated page always opens that page.
  if (root.lang !== DEFAULT_LANGUAGE) return;
  const addresses = getPageAddresses();
  const language = choose(Array.from(addresses.keys()));
  if (language !== DEFAULT_LANGUAGE && addresses.has(language)) {
    window.location.replace(addresses.get(language) + window.location.search + window.location.hash);
  }
})();
