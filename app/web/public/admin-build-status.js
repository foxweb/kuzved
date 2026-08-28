(function () {
  'use strict';

  var POLL_INTERVAL_MS = 3000;
  var panel = document.getElementById('build-status-panel');
  if (!panel) return;

  var resultBox = document.getElementById('build-result');
  var titleEl = document.getElementById('build-status-title');
  var messageEl = document.getElementById('build-status-message');
  var progressWrap = panel.querySelector('.build-progress');
  var progressFill = document.getElementById('build-progress-fill');
  var progressPercent = document.getElementById('build-progress-percent');
  var progressStage = document.getElementById('build-progress-stage');
  var pollTimer = null;
  var completed = false;

  function showPanel() {
    panel.hidden = false;
    panel.setAttribute('data-poll', 'true');
  }

  function hidePanel() {
    panel.hidden = true;
    panel.setAttribute('data-poll', 'false');
  }

  function showResult(kind, html) {
    if (!resultBox) return;
    resultBox.hidden = false;
    resultBox.className = 'build-result build-result--' + kind;
    resultBox.innerHTML = html;
  }

  function updateProgress(progress) {
    if (!progressWrap || !progress) return;

    progressWrap.hidden = false;
    var percent = typeof progress.percent === 'number' ? progress.percent : 0;
    percent = Math.max(0, Math.min(100, percent));

    if (progressFill) progressFill.style.width = percent + '%';
    if (progressPercent) progressPercent.textContent = percent + '%';
    if (progressStage) progressStage.textContent = progress.message || progress.stage || '';
  }

  function renderBuilding(data) {
    showPanel();
    if (titleEl) titleEl.textContent = 'Сбор каталога';
    if (messageEl) messageEl.textContent = (data.progress && data.progress.message) || 'Идёт сбор каталога…';
    updateProgress(data.progress);
  }

  function renderSuccess(data) {
    completed = true;
    hidePanel();
    showResult(
      'success',
      'Каталог успешно собран. <a href="/">Открыть каталог</a>'
    );
    window.setTimeout(function () {
      window.location.href = '/admin?success=1';
    }, 1500);
  }

  function renderError(data) {
    completed = true;
    hidePanel();
    var errorText = data.error || 'Неизвестная ошибка';
    showResult('error', 'Ошибка сборки каталога: ' + escapeHtml(errorText));
  }

  function escapeHtml(value) {
    return String(value)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  function handleStatus(data) {
    if (!data) return;

    if (data.status === 'building' || data.building) {
      renderBuilding(data);
      return;
    }

    if (data.status === 'success') {
      renderSuccess(data);
      stopPolling();
      return;
    }

    if (data.status === 'error') {
      renderError(data);
      stopPolling();
    }
  }

  function pollStatus() {
    fetch('/admin/status', {
      credentials: 'same-origin',
      headers: { Accept: 'application/json' }
    })
      .then(function (response) {
        if (!response.ok) throw new Error('status ' + response.status);
        return response.json();
      })
      .then(handleStatus)
      .catch(function () {
        if (messageEl) messageEl.textContent = 'Не удалось получить статус сборки';
      });
  }

  function startPolling() {
    if (pollTimer || completed) return;
    pollStatus();
    pollTimer = window.setInterval(pollStatus, POLL_INTERVAL_MS);
  }

  function stopPolling() {
    if (!pollTimer) return;
    window.clearInterval(pollTimer);
    pollTimer = null;
  }

  var shouldPoll = panel.getAttribute('data-poll') === 'true';
  var params = new URLSearchParams(window.location.search);

  if (params.get('building') === '1' || shouldPoll) {
    showPanel();
    startPolling();
  }

  if (params.get('success') === '1') {
    showResult('success', 'Каталог успешно обновлён. <a href="/">Открыть каталог</a>');
  }
})();
