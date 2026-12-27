/* --- THEME MANAGEMENT --- */
(function () {
  const STORAGE_KEY = 'macusb-theme-preference';
  const THEME_DARK = 'dark';
  const THEME_LIGHT = 'light';
  const THEME_TRANSITION_CLASS = 'theme-transition';
  const THEME_TRANSITION_MS = 320;
  const THEME_CROSSFADE_CLASS = 'theme-crossfade';
  const IMAGE_WAIT_MS = 400;
  const root = document.documentElement;
  const themeQuery = window.matchMedia ? window.matchMedia('(prefers-color-scheme: dark)') : null;
  let transitionTimer = null;
  let pendingTheme = null;
  let changeId = 0;

  function normalizeTheme(value) {
    return value === THEME_DARK || value === THEME_LIGHT ? value : null;
  }

  function getStoredTheme() {
    try {
      return normalizeTheme(window.localStorage.getItem(STORAGE_KEY));
    } catch (_error) {
      return null;
    }
  }

  function getSystemTheme() {
    return themeQuery && themeQuery.matches ? THEME_DARK : THEME_LIGHT;
  }

  function resolveTheme() {
    return getStoredTheme() || getSystemTheme();
  }

  function applyTheme(theme) {
    const nextTheme = normalizeTheme(theme) || THEME_LIGHT;
    root.setAttribute('data-theme', nextTheme);
    root.style.colorScheme = nextTheme;
    return nextTheme;
  }

  function runThemeTransition() {
    root.classList.add(THEME_TRANSITION_CLASS);
    if (transitionTimer) window.clearTimeout(transitionTimer);
    transitionTimer = window.setTimeout(() => {
      root.classList.remove(THEME_TRANSITION_CLASS);
      transitionTimer = null;
    }, THEME_TRANSITION_MS);
  }

  // The images of the other theme are not downloaded until they are needed. Those on screen must be
  // ready before the crossfade starts. A slow connection delays the change only for a moment.
  function prepareImages(theme) {
    const shownClass = theme === THEME_DARK ? 'light-only' : 'dark-only';
    const nextClass = theme === THEME_DARK ? 'dark-only' : 'light-only';
    const waiting = [];
    document.querySelectorAll(`img.${nextClass}`).forEach((image) => {
      const shown = image.parentElement.querySelector(`img.${shownClass}`);
      const box = shown && shown.getBoundingClientRect();
      if (!box || !box.height || box.bottom <= 0 || box.top >= window.innerHeight) return;
      image.loading = 'eager';
      waiting.push(image.decode().catch(() => {}));
    });
    if (!waiting.length) return Promise.resolve();
    return Promise.race([
      Promise.all(waiting),
      new Promise((resolve) => window.setTimeout(resolve, IMAGE_WAIT_MS)),
    ]);
  }

  // Fades the whole view at once, so text, backgrounds, and screenshots change at the same pace.
  // Transitions on separate elements cannot do it: changing color-scheme restarts them on every frame.
  function changeTheme(theme, source) {
    const id = ++changeId;
    const apply = () => {
      pendingTheme = null;
      applyTheme(theme);
      emitThemeChange(theme, source);
    };

    if (window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
      apply();
      return;
    }

    if (typeof document.startViewTransition !== 'function') {
      runThemeTransition();
      apply();
      return;
    }

    pendingTheme = theme;
    prepareImages(theme).then(() => {
      if (id !== changeId) return;
      const transition = document.startViewTransition(() => {
        if (id !== changeId) return;
        root.classList.add(THEME_CROSSFADE_CLASS);
        apply();
      });
      const finish = () => {
        if (id === changeId) root.classList.remove(THEME_CROSSFADE_CLASS);
      };
      // The browser skips the animation in a hidden tab. The theme still changes.
      transition.ready.catch(() => {});
      transition.finished.then(finish, finish);
    });
  }

  function emitThemeChange(theme, source) {
    document.dispatchEvent(
      new CustomEvent('theme:change', {
        detail: { theme, source },
      })
    );
  }

  function applyResolvedTheme() {
    const theme = applyTheme(resolveTheme());
    emitThemeChange(theme, getStoredTheme() ? 'stored' : 'system');
    return theme;
  }

  function setThemePreference(theme) {
    const normalized = normalizeTheme(theme);
    if (!normalized) return applyResolvedTheme();
    try {
      window.localStorage.setItem(STORAGE_KEY, normalized);
    } catch (_error) {
      // Ignore storage write failures (private mode / blocked storage).
    }
    changeTheme(normalized, 'user');
    return normalized;
  }

  function clearThemePreference() {
    try {
      window.localStorage.removeItem(STORAGE_KEY);
    } catch (_error) {
      // Ignore storage failures.
    }
    return applyResolvedTheme();
  }

  function toggleThemePreference() {
    const current = pendingTheme || normalizeTheme(root.getAttribute('data-theme')) || resolveTheme();
    const next = current === THEME_DARK ? THEME_LIGHT : THEME_DARK;
    return setThemePreference(next);
  }

  function bindSystemThemeListener() {
    if (!themeQuery) return;

    const onSystemThemeChange = () => {
      if (getStoredTheme()) return;
      changeTheme(getSystemTheme(), 'system');
    };

    if (typeof themeQuery.addEventListener === 'function') {
      themeQuery.addEventListener('change', onSystemThemeChange);
    } else if (typeof themeQuery.addListener === 'function') {
      themeQuery.addListener(onSystemThemeChange);
    }
  }

  window.macUSBTheme = {
    getStoredTheme,
    getSystemTheme,
    resolveTheme,
    applyTheme,
    applyResolvedTheme,
    setThemePreference,
    clearThemePreference,
    toggleThemePreference,
  };

  applyResolvedTheme();
  bindSystemThemeListener();
})();
