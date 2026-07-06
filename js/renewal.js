// るびま リニューアル試作 JS
// 1) 記事の最初の画像をヘッダ画像に昇格（本文冒頭付近にある場合のみ）
// 2) 見出しが3つ以上ある記事に目次を生成（kramdown の自動 id を利用）
document.addEventListener('DOMContentLoaded', function () {
  var body = document.getElementById('post-body');
  var hero = document.getElementById('post-hero');

  if (body && hero) {
    var blocks = Array.prototype.slice.call(body.children, 0, 8);
    for (var i = 0; i < blocks.length; i++) {
      var b = blocks[i];
      var img = b.querySelector && b.querySelector('img');
      if (img && img.src.indexOf('title_mark') === -1) {
        hero.appendChild(img);
        hero.classList.add('has-img');
        if (!b.textContent.trim() && b.children.length === 0) b.remove();
        break;
      }
    }
  }

  var tocs = [document.getElementById('toc'), document.getElementById('side-toc')].filter(Boolean);
  if (body && tocs.length) {
    var hs = body.querySelectorAll('h2, h3');
    if (hs.length >= 3) {
      hs.forEach(function (h, i) { if (!h.id) h.id = 'sec-' + i; });
      tocs.forEach(function (toc) {
        var ul = document.createElement('ul');
        hs.forEach(function (h) {
          var li = document.createElement('li');
          li.className = h.tagName.toLowerCase();
          var a = document.createElement('a');
          a.href = '#' + h.id;
          a.textContent = h.textContent;
          li.appendChild(a);
          ul.appendChild(li);
        });
        toc.appendChild(ul);
        toc.hidden = false;
      });
    }
  }
});
