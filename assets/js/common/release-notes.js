/* --- Release notes from GitHub, shown on the What's new page --- */
(function () {
  const container = document.querySelector('[data-release-notes]');
  if (!container) return;

  const RELEASES_URL = 'https://github.com/Kruszoneq/macUSB/releases';
  const API_URL = 'https://api.github.com/repos/Kruszoneq/macUSB/releases?per_page=100';
  const TIMEOUT_MS = 10000;
  const HEADING_WORDS = { IMPROVED: 'Improvements', MACOS: 'macOS' };
  const dateFormat = new Intl.DateTimeFormat('en-US', { dateStyle: 'long', timeZone: 'UTC' });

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

  // GitHub returns the notes as sanitized HTML. This fits them to the page's headings, lists, and links.
  function createNotes(release, headingTag) {
    const source = new DOMParser().parseFromString(release.body_html || '', 'text/html').body;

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

    return create('div', 'page-card release-notes', ...source.childNodes);
  }

  function createLatest(release) {
    const name = `macUSB ${release.tag_name}`;
    const meta = create('p', 'release-meta', createDate(release), ' · ', createGitHubLink(release.html_url, 'View on GitHub'));
    return create(
      'section',
      'page-section',
      create('span', 'section-kicker', 'Latest version'),
      create('h2', 'release-title', name),
      meta,
      createNotes(release, 'h3')
    );
  }

  function createEarlier(release) {
    const name = `macUSB ${release.tag_name}`;
    const link = createGitHubLink(release.html_url, `View ${release.tag_name} on GitHub`);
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
    if (earlier.length) {
      content.push(
        create('section', 'page-section', create('h2', '', 'Earlier versions'), ...earlier.map(createEarlier))
      );
    }
    container.replaceChildren(...content);
  }

  function renderError() {
    const callout = create('div', 'info-callout');
    callout.setAttribute('role', 'alert');
    callout.innerHTML = `
      <svg class="info-callout-icon" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true">
        <circle cx="12" cy="12" r="9" stroke="currentColor" stroke-width="2"/>
        <path d="M12 7.5v5M12 16.2v.1" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>
      </svg>
      <div class="info-callout-body">
        <p class="info-callout-title">The release notes couldn’t load.</p>
        <p>Try again later, or <a href="${RELEASES_URL}" target="_blank" rel="noopener">read them on GitHub</a>.</p>
      </div>`;
    container.replaceChildren(callout);
  }

  const request = new AbortController();
  const timeout = setTimeout(() => request.abort(), TIMEOUT_MS);

  fetch(API_URL, { headers: { Accept: 'application/vnd.github.html+json' }, signal: request.signal })
    .then((response) => {
      if (!response.ok) throw new Error(`HTTP ${response.status}`);
      return response.json();
    })
    .then((data) => {
      const releases = data
        .filter((release) => !release.draft && !release.prerelease)
        .sort((a, b) => new Date(b.published_at) - new Date(a.published_at));
      if (!releases.length) throw new Error('No releases');
      render(releases);
    })
    .catch((error) => {
      console.log('Release notes fetch error:', error);
      renderError();
    })
    .finally(() => {
      clearTimeout(timeout);
      container.removeAttribute('aria-busy');
    });
})();
