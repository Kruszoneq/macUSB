/* --- Release notes from GitHub, in the page's language where translated, on the What's new page --- */
(function () {
  const container = document.querySelector('[data-release-notes]');
  if (!container) return;

  const API_URL = 'https://api.github.com/repos/Kruszoneq/macUSB/releases?per_page=100';
  const TIMEOUT_MS = 10000;
  const language = document.documentElement.lang;
  // Every language except English can have a file with translated notes. The path is relative to this script.
  const TRANSLATIONS_URL =
    language === 'en' ? null : new URL(`../../release-notes/${language.toLowerCase()}.html`, document.currentScript.src);
  const HEADING_WORDS = { IMPROVED: 'Improvements', MACOS: 'macOS' };
  // The page provides the labels and the error message in its own language.
  const labels = container.dataset;
  let translations = new Map();
  const errorTemplate = document.querySelector('[data-release-error]');
  const dateFormat = new Intl.DateTimeFormat(language, { dateStyle: 'long', timeZone: 'UTC' });

  function create(tag, className, ...children) {
    const node = document.createElement(tag);
    if (className) node.className = className;
    node.append(...children);
    return node;
  }

  function createGitHubLink(url, text) {
    const link = create('a', '', text);
    link.href = url;
    link.target = '_blank';
    link.rel = 'noopener';
    return link;
  }

  function createDate(release) {
    const time = create('time', '', dateFormat.format(new Date(release.published_at)));
    time.dateTime = release.published_at;
    return time;
  }

  function byNewest(a, b) {
    return new Date(b.published_at) - new Date(a.published_at);
  }

  // "ADDED: WINDOWS" becomes "Added: Windows". Headings that already use lowercase stay as written.
  function formatHeading(text) {
    return text
      .split(':')
      .map((part) => {
        const word = part.trim();
        if (HEADING_WORDS[word]) return HEADING_WORDS[word];
        return word === word.toUpperCase() ? word.charAt(0) + word.slice(1).toLowerCase() : word;
      })
      .join(': ');
  }

  // A version without a translation shows the original from GitHub, which returns it as sanitized HTML.
  // This fits either of them to the page's headings, lists, and links.
  function createNotes(release, headingTag) {
    const translation = translations.get(release.tag_name);
    const source = translation
      ? translation.cloneNode(true)
      : new DOMParser().parseFromString(release.body_html || '', 'text/html').body;

    source.querySelectorAll('h1, h2, h3, h4, h5, h6').forEach((heading) => {
      heading.replaceWith(create(headingTag, '', formatHeading(heading.textContent)));
    });
    source.querySelectorAll('ul, ol').forEach((list) => {
      list.className = 'page-list';
    });
    source.querySelectorAll('a[href]').forEach((link) => {
      const clean = createGitHubLink(link.href, '');
      clean.append(...link.childNodes);
      link.replaceWith(clean);
    });

    const notes = create('div', 'page-card release-notes', ...source.childNodes);
    notes.lang = translation ? language : 'en';
    return notes;
  }

  function createLatest(release) {
    const name = `macUSB ${release.tag_name}`;
    const meta = create('p', 'release-meta', createDate(release), ' · ', createGitHubLink(release.html_url, labels.labelView));
    return create(
      'section',
      'page-section',
      create('span', 'section-kicker', labels.labelLatest),
      create('h2', 'release-title', name),
      meta,
      createNotes(release, 'h3')
    );
  }

  function createEarlier(release) {
    const name = `macUSB ${release.tag_name}`;
    const link = createGitHubLink(release.html_url, labels.labelViewVersion.replace('{version}', release.tag_name));
    return create(
      'details',
      'release-item',
      create('summary', '', create('h3', '', name), createDate(release)),
      createNotes(release, 'h4'),
      create('p', 'release-meta', link)
    );
  }

  function render(releases) {
    const [latest, ...earlier] = releases;
    const content = [createLatest(latest)];
    if (earlier.length) content.push(createEarlierList(earlier));
    container.replaceChildren(...content);
  }

  function createEarlierList(releases) {
    return create('section', 'page-section', create('h2', '', labels.labelEarlier), ...releases.map(createEarlier));
  }

  // Without GitHub, the translated versions still appear below the message. Those without a date are not released yet.
  function renderError() {
    const saved = [...translations.values()]
      .filter((article) => article.dataset.date)
      .map((article) => ({
        tag_name: article.dataset.version,
        published_at: `${article.dataset.date}T00:00:00Z`,
        html_url: `https://github.com/Kruszoneq/macUSB/releases/tag/${article.dataset.version}`,
      }))
      .sort(byNewest);
    container.replaceChildren(errorTemplate.content.cloneNode(true));
    if (saved.length) container.append(createEarlierList(saved));
  }

  // The page works without the translations, so a missing file is not an error.
  function loadTranslations(signal) {
    if (!TRANSLATIONS_URL) return Promise.resolve(new Map());
    return fetch(TRANSLATIONS_URL, { cache: 'no-cache', signal })
      .then((response) => {
        if (!response.ok) throw new Error(`HTTP ${response.status}`);
        return response.text();
      })
      .then((html) => {
        const articles = new DOMParser().parseFromString(html, 'text/html').querySelectorAll('article[data-version]');
        return new Map(Array.from(articles, (article) => [article.dataset.version, article]));
      })
      .catch((error) => {
        console.log('Translated release notes fetch error:', error);
        return new Map();
      });
  }

  const request = new AbortController();
  const timeout = setTimeout(() => request.abort(), TIMEOUT_MS);

  const translationsReady = loadTranslations(request.signal).then((loaded) => {
    translations = loaded;
  });

  fetch(API_URL, { headers: { Accept: 'application/vnd.github.html+json' }, signal: request.signal })
    .then((response) => {
      if (!response.ok) throw new Error(`HTTP ${response.status}`);
      return response.json();
    })
    .then((data) => {
      const releases = data
        .filter((release) => !release.draft && !release.prerelease)
        .sort(byNewest);
      if (!releases.length) throw new Error('No releases');
      return translationsReady.then(() => render(releases));
    })
    .catch((error) => {
      console.log('Release notes fetch error:', error);
      return translationsReady.then(renderError);
    })
    .finally(() => {
      clearTimeout(timeout);
      container.removeAttribute('aria-busy');
    });
})();
