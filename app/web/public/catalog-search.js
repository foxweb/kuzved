(function () {
  const input = document.getElementById('catalog-search');
  const grid = document.querySelector('[data-catalog-grid]');
  if (!input || !grid) return;

  const cards = Array.from(grid.querySelectorAll('.video-card'));
  const empty = document.querySelector('.catalog-search-empty');

  function normalize(value) {
    return value.trim().toLocaleLowerCase('ru').replace(/ё/g, 'е');
  }

  function decodeHtml(value) {
    if (!value || !value.includes('&')) return value;

    const el = document.createElement('textarea');
    el.innerHTML = value;
    return el.value;
  }

  function parseTags(raw) {
    if (!raw) return [];

    const candidates = [raw, decodeHtml(raw)].filter((value, index, list) => list.indexOf(value) === index);

    for (const candidate of candidates) {
      try {
        const parsed = JSON.parse(candidate);
        if (!Array.isArray(parsed)) continue;

        return parsed.map((tag) => normalize(String(tag))).filter(Boolean);
      } catch (_error) {
        // try next candidate
      }
    }

    return [];
  }

  function readTagsText(card, tags) {
    const fromAttr = card.getAttribute('data-search-tags-text');
    if (fromAttr) return normalize(fromAttr);

    return normalize(tags.join(' '));
  }

  const entries = cards.map((card) => {
    const tags = parseTags(card.getAttribute('data-search-tags'));

    return {
      el: card,
      title: normalize(card.dataset.searchTitle || ''),
      tags,
      tagsText: readTagsText(card, tags),
    };
  });

  function readSearchFromUrl() {
    return new URLSearchParams(window.location.search).get('q') || '';
  }

  function updateSearchInUrl(value) {
    const params = new URLSearchParams(window.location.search);
    const trimmed = value.trim();

    if (trimmed) {
      params.set('q', trimmed);
    } else {
      params.delete('q');
    }

    const qs = params.toString();
    const url = qs ? `${window.location.pathname}?${qs}` : window.location.pathname;
    window.history.replaceState(null, '', url);
  }

  function matchesQuery(entry, query) {
    if (!query) return true;
    if (entry.title.includes(query)) return true;
    if (entry.tagsText.includes(query)) return true;

    return entry.tags.some((tag) => tag.includes(query));
  }

  function filterCatalog() {
    const query = normalize(input.value);
    let visible = 0;

    entries.forEach((entry) => {
      const show = matchesQuery(entry, query);
      entry.el.hidden = !show;
      if (show) visible += 1;
    });

    if (empty) empty.hidden = !query || visible > 0;
  }

  function applySearchFromUrl() {
    input.value = readSearchFromUrl();
    filterCatalog();
  }

  input.addEventListener('input', () => {
    updateSearchInUrl(input.value);
    filterCatalog();
  });

  window.addEventListener('popstate', applySearchFromUrl);

  applySearchFromUrl();
})();
