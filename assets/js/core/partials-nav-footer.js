/* --- NAVBAR + FOOTER INCLUDE --- */
(function () {
  const navMount = document.getElementById('navbar');
  const footerMount = document.getElementById('footer');
  if (!navMount && !footerMount) return;

  const path = window.location.pathname;
  const basePrefix = path === '/macUSB' || path.startsWith('/macUSB/') ? '/macUSB' : '';
  // Each language has its own copy of the shared parts, next to its pages.
  const languagePrefix = window.macUSBLanguage.getPrefix(document.documentElement.lang);
  const navUrl = `${languagePrefix}/pages/partials.html`;
  const footerUrl = `${languagePrefix}/pages/footer.html`;

  function updateViewportMetrics() {
    const nav = document.querySelector('nav');
    if (nav) {
      document.documentElement.style.setProperty('--nav-height', `${nav.offsetHeight}px`);
    }
  }

  function initNavStateTracking() {
    function onScroll() {
      if (window.scrollY > 30) {
        document.body.classList.add('scrolled');
      } else {
        document.body.classList.remove('scrolled');
      }
      updateViewportMetrics();
    }

    updateViewportMetrics();
    onScroll();

    window.addEventListener('resize', () => {
      updateViewportMetrics();
    });
    window.addEventListener('scroll', onScroll, { passive: true });
  }

  function initThemeToggle() {
    const themeToggle = document.querySelector('.theme-toggle');
    if (!themeToggle) return;

    const themeApi = window.macUSBTheme;
    if (!themeApi || typeof themeApi.toggleThemePreference !== 'function') return;

    function describeNextAction() {
      const currentTheme = document.documentElement.getAttribute('data-theme') === 'dark' ? 'dark' : 'light';
      const label = currentTheme === 'dark' ? themeToggle.dataset.labelLight : themeToggle.dataset.labelDark;
      themeToggle.setAttribute('aria-label', label);
      themeToggle.setAttribute('title', label);
      themeToggle.setAttribute('aria-checked', currentTheme === 'dark' ? 'true' : 'false');
    }

    describeNextAction();

    themeToggle.addEventListener('click', () => {
      themeApi.toggleThemePreference();
      describeNextAction();
    });

    document.addEventListener('theme:change', describeNextAction);
  }

  function initAfterNavbarInjected() {
    initNavStateTracking();
    initThemeToggle();
  }

  function runScripts(mount) {
    const scripts = Array.from(mount.querySelectorAll('script'));
    scripts.forEach((script) => {
      const fresh = document.createElement('script');
      Array.from(script.attributes).forEach((attr) => fresh.setAttribute(attr.name, attr.value));
      if (script.textContent) fresh.textContent = script.textContent;
      script.replaceWith(fresh);
    });
  }

  function injectPartial(mount, url, onLoad, label) {
    if (!mount) return;

    fetch(url)
      .then((response) => {
        if (!response.ok) throw new Error(`HTTP ${response.status}`);
        return response.text();
      })
      .then((html) => {
        const resolved = html.replaceAll('{{BASE}}', basePrefix);
        const pageNotes = Array.from(mount.children);
        mount.innerHTML = resolved;
        const noteSlot = mount.querySelector('[data-footer-note]');
        if (noteSlot) noteSlot.append(...pageNotes);
        window.macUSBLanguage.initLanguageLinks(mount);
        runScripts(mount);
        document.dispatchEvent(
          new CustomEvent('partial:loaded', {
            detail: { label, mountId: mount.id || null },
          })
        );
        if (onLoad) onLoad();
      })
      .catch((error) => console.error(`${label} load error:`, error));
  }

  injectPartial(navMount, navUrl, initAfterNavbarInjected, 'Navbar');
  injectPartial(footerMount, footerUrl, null, 'Footer');
})();
