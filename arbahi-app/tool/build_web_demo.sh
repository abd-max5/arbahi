#!/usr/bin/env bash
# يبني نسخة المتصفح التجريبية (بدون Supabase) في build/web
set -euo pipefail
cd "$(dirname "$0")/.."
flutter build web --release --no-web-resources-cdn
cd build/web
find . -name "*.symbols" -delete
python3 - <<'PY'
p='index.html'; s=open(p).read()
s=s.replace('<base href="/">','<base href="./">')
s=s.replace('<title>أرباحي | اعرف ربحك الحقيقي</title>','<title>أرباحي – نسخة تجريبية</title>\n  <meta name="claude:search" content="نسخة تجريبية تعمل في المتصفح من تطبيق أرباحي، حاسبة أرباح ولوحة تحكم لأصحاب المتاجر الإلكترونية بالريال السعودي. يدخل المستخدم سعر البيع والتكاليف فيظهر صافي الربح والهامش، ويدير منتجاته ويسجل مبيعاته. تصميم فنتك أخضر داكن وأبيض باللغة العربية.">')
s=s.replace('<body>','<body style="margin:0;background:#F5F7F6">\n  <div id="boot" style="position:fixed;inset:0;display:grid;place-items:center;font:16px system-ui;color:#0B5D3B">جارٍ تحميل أرباحي…</div>')
s=s.replace('  <script src="flutter_bootstrap.js" async></script>','  <script>new MutationObserver((m,o)=>{if(document.querySelector("flutter-view,flt-glass-pane")){document.getElementById("boot")?.remove();o.disconnect()}}).observe(document.body,{childList:true})</script>\n  <script src="flutter_bootstrap.js" async></script>')
open(p,'w').write(s)
PY
