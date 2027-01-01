/* --- Latest release fetch --- */
(function () {
  let latestVersion = null;
  let latestDmgUrl = null;

  function getReleaseTargets() {
    return Array.from(document.querySelectorAll('[data-latest-version]'));
  }

  function getDownloadButtons() {
    return Array.from(document.querySelectorAll('a.cta-button[href*="github.com/Kruszoneq/macUSB/releases"]'));
  }

  function renderVersionTargets() {
    const releaseTargets = getReleaseTargets();
    releaseTargets.forEach((node) => {
      // Until the version is known, the node keeps the text written in the page.
      if (latestVersion) node.textContent = node.dataset.latestVersion.replace('{version}', latestVersion);
    });
  }

  function updateDownloadButtons(isMobileOrTablet) {
    if (!latestDmgUrl || isMobileOrTablet) return;
    const downloadButtons = getDownloadButtons();
    downloadButtons.forEach((button) => {
      button.href = latestDmgUrl;
    });
  }

  // The footer loads later and brings its own version label and download button.
  const awaitsFooter = Boolean(document.getElementById('footer'));
  if (!awaitsFooter && !getReleaseTargets().length && !getDownloadButtons().length) return;

  const userAgent = navigator.userAgent || '';
  const isIPadDesktopMode = /Macintosh/.test(userAgent) && navigator.maxTouchPoints > 1;
  const isMobileOrTablet =
    /Android|webOS|iPhone|iPad|iPod|BlackBerry|IEMobile|Opera Mini|Mobile|Tablet/i.test(userAgent) ||
    isIPadDesktopMode;

  fetch('https://api.github.com/repos/Kruszoneq/macUSB/releases/latest')
    .then((response) => {
      if (!response.ok) throw new Error(`HTTP ${response.status}`);
      return response.json();
    })
    .then((data) => {
      latestVersion = data.tag_name;
      renderVersionTargets();

      const latestDmgAsset = Array.isArray(data.assets)
        ? data.assets.find((asset) => /\.dmg$/i.test(asset.name || ''))
        : null;
      latestDmgUrl = latestDmgAsset && latestDmgAsset.browser_download_url ? latestDmgAsset.browser_download_url : null;

      updateDownloadButtons(isMobileOrTablet);
    })
    .catch((error) => {
      console.log('Version fetch error:', error);
    });

  document.addEventListener('partial:loaded', () => {
    renderVersionTargets();
    updateDownloadButtons(isMobileOrTablet);
  });
})();
