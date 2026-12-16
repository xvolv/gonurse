(function () {
  var c = window.GONURSE || {};
  var all = function (sel) { return document.querySelectorAll(sel); };

  if (c.downloadUrl) {
    all('[data-download]').forEach(function (a) { a.href = c.downloadUrl; });
    all('[data-download-note]').forEach(function (e) { e.remove(); });
  }

  if (c.price) {
    all('[data-price]').forEach(function (e) { e.textContent = c.price; });
  }

  if (c.telebirr) {
    all('[data-telebirr-line]').forEach(function (e) {
      e.textContent = ' (' + c.telebirr + ')';
    });
  }

  if (c.telegram) {
    var url = 'https://t.me/' + c.telegram;
    all('[data-telegram-line]').forEach(function (e) {
      e.innerHTML = ' on Telegram at <a href="' + url + '">@' + c.telegram + '</a>';
    });
    all('[data-telegram-foot]').forEach(function (e) {
      e.innerHTML = '<a href="' + url + '">Telegram @' + c.telegram + '</a>';
    });
  }

  var y = document.getElementById('year');
  if (y) y.textContent = new Date().getFullYear();
})();
