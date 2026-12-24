/* --- Homebrew command toggle and copy --- */
/* Delegated, because one of the toggles arrives later with the shared footer. */
(function () {
  const CLOSE_MS = 260;
  const COPIED_MS = 2000;
  const hideTimers = new WeakMap();
  const copiedTimers = new WeakMap();

  function togglePanel(toggle) {
    const panel = document.getElementById(toggle.getAttribute('aria-controls'));
    if (!panel) return;

    const open = toggle.getAttribute('aria-expanded') !== 'true';
    window.clearTimeout(hideTimers.get(panel));
    toggle.setAttribute('aria-expanded', open ? 'true' : 'false');

    if (open) {
      panel.hidden = false;
      panel.getBoundingClientRect(); // Apply the closed state first so the opening animates.
      panel.classList.add('is-open');
      return;
    }

    panel.classList.remove('is-open');
    hideTimers.set(
      panel,
      window.setTimeout(() => {
        panel.hidden = true;
      }, CLOSE_MS)
    );
  }

  function setCopiedState(button) {
    button.classList.add('is-copied');
    button.setAttribute('aria-label', button.dataset.labelCopied);

    window.clearTimeout(copiedTimers.get(button));
    copiedTimers.set(
      button,
      window.setTimeout(() => {
        button.classList.remove('is-copied');
        button.setAttribute('aria-label', button.dataset.labelCopy);
      }, COPIED_MS)
    );
  }

  async function copyCommand(button) {
    const command = button.parentElement.querySelector('.brew-command-text');
    const value = command ? command.textContent.trim() : '';
    if (!value) return;

    if (navigator.clipboard && window.isSecureContext) {
      await navigator.clipboard.writeText(value);
      setCopiedState(button);
      return;
    }

    const area = document.createElement('textarea');
    area.value = value;
    area.setAttribute('readonly', '');
    area.style.position = 'fixed';
    area.style.opacity = '0';
    area.style.pointerEvents = 'none';
    document.body.appendChild(area);
    area.select();
    const copied = document.execCommand('copy');
    document.body.removeChild(area);

    if (copied) setCopiedState(button);
  }

  document.addEventListener('click', (event) => {
    const toggle = event.target.closest('.brew-toggle');
    if (toggle) {
      togglePanel(toggle);
      return;
    }

    const copyButton = event.target.closest('.brew-copy-button');
    if (copyButton) copyCommand(copyButton).catch(() => {});
  });
})();
