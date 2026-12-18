part of 'openspeed_server.dart';

String _pageLanguage(String header) {
  if (header.length > 512) return 'en';
  var best = 'en';
  var weight = 0.0;
  for (final item in header.split(',')) {
    final parts = item.trim().toLowerCase().split(';');
    final tag = parts.first.split('-');
    final q = parts.length == 1 ? 1.0 : double.tryParse(parts[1].trim().replaceFirst('q=', ''));
    if (q == null || !q.isFinite || q <= weight || q > 1) continue;
    var language = tag.first;
    if (language == 'zh') {
      language = !tag.contains('hans') && tag.any(const {'hant', 'tw', 'hk', 'mo'}.contains)
          ? 'zh-Hant' : 'zh-Hans';
    } else if (language != 'en' && catalog['Ready']!.inLanguage(language) == null) {
      continue;
    }
    best = language;
    weight = q;
  }
  return best;
}

String _page(String language) {
  String text(String zh, String en) => htmlEscape.convert(
    language == 'zh-Hans' ? simplifiedChinese[en] ?? zh : catalog[en]?.inLanguage(language) ?? en,
  );
  final title = text('局域网', 'Local network');
  return '''<!doctype html>
<html lang="$language" dir="${language == 'ar' ? 'rtl' : 'ltr'}"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Klangtix · $title</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#10191c;color:#eff6f3;font:1rem system-ui,sans-serif}
main{max-width:38rem;margin:auto;padding:12vh 6vw 2rem}h1{font-size:2.1rem;margin:.4rem 0 2rem}
small{color:#8de0c5;letter-spacing:.13em}p{color:#b4c6c9;line-height:1.6}
div{display:flex;align-items:baseline;gap:.5rem;padding:1.2rem 0;border-top:1px solid #35474a}
output{margin-inline-start:auto;font-size:clamp(1.4rem,5vw,2.3rem);font-variant-numeric:tabular-nums}
@media(prefers-color-scheme:light){body{background:#f4fbf7;color:#13251e}p,small{color:#265547}div{border-color:#bacfc7}}
button{width:100%;margin-top:1.25rem;background:#8de0c5;color:#102423;border:0;border-radius:.65rem;padding:1rem;font:600 1rem system-ui;cursor:pointer}
</style></head><body><main>
<small>KLANGTIX / LAN</small><h1>$title</h1>
<div>${text('下载', 'Download')} <output id="down">–</output> Mbps</div>
<div>${text('上传', 'Upload')} <output id="up">–</output> Mbps</div>
<button id="run" data-stop="${text('停止测速', 'Stop test')}">${text('开始测速', 'Start test')}</button>
<p role="status" data-download="${text('正在下载', 'Downloading')}" data-upload="${text('正在上传', 'Uploading')}"
 data-stopped="${text('已停止', 'Stopped')}" data-complete="${text('测速完成', 'Test complete')}"
 data-error="${text('连接失败，请检查服务器、地址、端口和防火墙。', 'Connection failed. Check the server, address, port and firewall.')}">
 ${text('每个方向的时长', 'Duration per direction')} · 3 s</p>
<p>${text('本地流量未加密，请仅测试受你控制的设备。', 'Local traffic is unencrypted. Test only devices you control.')}</p>
</main>$_script''';
}

const _script = r'''<script>
const button = document.querySelector('button'), statusLine = document.querySelector('p');
const down = document.querySelector('#down'), up = document.querySelector('#up');
const startLabel = button.textContent, messages = statusLine.dataset;
const format = new Intl.NumberFormat(document.documentElement.lang, {minimumFractionDigits: 1, maximumFractionDigits: 1});
let current;
async function measure(upload, output, signal) {
  statusLine.textContent = upload ? messages.upload : messages.download;
  const payload = new Uint8Array(1024 * 1024);
  if (upload) {
    for (let i = 0; i < payload.length; i += 65536) crypto.getRandomValues(payload.subarray(i, i + 65536));
  }
  const phase = new AbortController();
  const cancel = () => phase.abort();
  signal.addEventListener('abort', cancel);
  const timer = setTimeout(cancel, 3000);
  const start = performance.now();
  let bytes = 0;
  let last = 0;
  function display(final = false) {
    const elapsed = performance.now() - start;
    if (elapsed <= 0 || (!final && elapsed - last < 100)) return;
    output.value = format.format(bytes * .008 / elapsed);
    last = elapsed;
  }
  try {
    while (!phase.signal.aborted) {
      const options = {signal: phase.signal, cache: 'no-store', redirect: 'error', credentials: 'omit'};
      if (upload) Object.assign(options, {method:'POST', body:payload, headers:{'Content-Type':'application/octet-stream'}});
      const reply = await fetch((upload ? '/upload' : '/downloading') + '?n=' + Math.random(), options);
      if (reply.status !== 200) throw Error();
      if (upload) {
        await reply.arrayBuffer();
        bytes += payload.length;
        display();
      } else {
        const reader = reply.body.getReader();
        let count = 0;
        while (true) {
          const chunk = await reader.read();
          if (chunk.done) break;
          count += chunk.value.length;
          bytes += chunk.value.length;
          display();
        }
        if (!count) throw Error();
      }
    }
  } catch (error) {
    if (!phase.signal.aborted || signal.aborted) throw error;
  } finally {
    clearTimeout(timer);
    signal.removeEventListener('abort', cancel);
  }
  if (!bytes || signal.aborted) throw Error();
  display(true);
}
button.onclick = async () => {
  if (current) { current.abort(); return; }
  current = new AbortController();
  button.textContent = button.dataset.stop;
  down.value = up.value = '–';
  try {
    await measure(false, down, current.signal);
    await measure(true, up, current.signal);
    statusLine.textContent = messages.complete;
  } catch {
    statusLine.textContent = current.signal.aborted ? messages.stopped : messages.error;
  } finally {
    current = null;
    button.textContent = startLabel;
  }
};
</script></body></html>''';
