(function () {
  const meta = document.querySelector('[data-meta-panel]');
  if (!meta) return;

  const body = meta.querySelector('.meta-body');
  const toggle = meta.querySelector('.meta-toggle');
  const label = meta.querySelector('.meta-toggle-label');
  const mq = window.matchMedia('(max-width: 980px)');

  if (!body || !toggle || !label) return;

  function collapsedLimit() {
    const raw = getComputedStyle(meta).getPropertyValue('--meta-collapsed-height').trim();
    const parsed = parseFloat(raw);
    return Number.isFinite(parsed) ? parsed : 108;
  }

  function updateToggleLabel() {
    const expanded = meta.classList.contains('is-expanded');
    const text = expanded ? 'Свернуть' : 'Развернуть';
    label.textContent = text;
    toggle.setAttribute('aria-label', text);
  }

  function sync() {
    if (!mq.matches) {
      meta.classList.remove('is-collapsible', 'is-expanded');
      toggle.hidden = true;
      toggle.setAttribute('aria-expanded', 'false');
      return;
    }

    meta.classList.remove('is-collapsible');
    const needsCollapse = body.scrollHeight > collapsedLimit() + 4;

    if (!needsCollapse) {
      meta.classList.remove('is-expanded');
      toggle.hidden = true;
      toggle.setAttribute('aria-expanded', 'false');
      return;
    }

    meta.classList.add('is-collapsible');
    toggle.hidden = false;
    toggle.setAttribute('aria-expanded', meta.classList.contains('is-expanded') ? 'true' : 'false');
    updateToggleLabel();
  }

  toggle.addEventListener('click', () => {
    meta.classList.toggle('is-expanded');
    toggle.setAttribute('aria-expanded', meta.classList.contains('is-expanded') ? 'true' : 'false');
    updateToggleLabel();
  });

  mq.addEventListener('change', sync);
  window.addEventListener('resize', sync);
  sync();
})();
