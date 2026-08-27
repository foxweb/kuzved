(function () {
  const input = document.getElementById('catalog-search');
  const grid = document.querySelector('[data-catalog-grid]');
  if (!input || !grid) return;

  const cards = Array.from(grid.querySelectorAll('.video-card'));
  const empty = document.querySelector('.catalog-search-empty');

  function normalize(value) {
    return value.trim().toLocaleLowerCase('ru');
  }

  function filterCatalog() {
    const query = normalize(input.value);
    let visible = 0;

    cards.forEach((card) => {
      const title = normalize(card.dataset.searchTitle || '');
      const show = !query || title.includes(query);
      card.hidden = !show;
      if (show) visible += 1;
    });

    if (empty) empty.hidden = !query || visible > 0;
  }

  input.addEventListener('input', filterCatalog);
})();
