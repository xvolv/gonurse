(function () {
  var c = window.GONURSE || {};
  var all = function (sel) { return document.querySelectorAll(sel); };

  if (c.downloadUrl) {
    all('[data-download]').forEach(function (a) { a.href = c.downloadUrl; });
    all('[data-download-note]').forEach(function (e) { e.remove(); });
  }

  // Price, Telebirr number and Telegram: what the admin app's Settings say,
  // falling back to config.js if the server can't be reached.
  function fill(c) {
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
  }

  fill(c);
  if (c.supabaseUrl && c.supabaseKey && window.fetch) {
    fetch(c.supabaseUrl + '/rest/v1/settings?select=price,telebirr,telegram', {
      headers: { apikey: c.supabaseKey },
    })
      .then(function (r) { return r.ok ? r.json() : []; })
      .then(function (rows) {
        var s = rows[0];
        if (!s) return;
        fill({
          price: s.price > 0 ? s.price + ' birr' : '',
          telebirr: s.telebirr || '',
          telegram: (s.telegram || '').replace(/[^A-Za-z0-9_]/g, ''),
        });
      })
      .catch(function () {});
  }

  var y = document.getElementById('year');
  if (y) y.textContent = new Date().getFullYear();
})();
