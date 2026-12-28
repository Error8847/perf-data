# ON COURSE + NOTAM — حزمة GitHub

## المحتويات

- حزمة التطبيق الخمسة ملفات: `index.html` و`manifest.webmanifest` و`sw.js` والأيقونات.
- `.github/workflows/notam-update.yml`: تحديث قائمة PIB كل ست ساعات وإمكانية التشغيل اليدوي.
- `.github/scripts/fetch_pib_index.py`: جلب قائمة SANS والتحقق من PDF Saudi وINTL.
- `sans/ccms/AIM/PIB/get`: قائمة PIB أولية مولّدة من SANS وقت تجهيز الحزمة.
- `.nojekyll`: للسماح بخدمة الملفات الثابتة عبر GitHub Pages.

## التفعيل

1. استخرج محتويات ZIP على الجهاز، ثم ارفع **محتواه** إلى الفرع الافتراضي للمستودع؛ لا ترفع ملف ZIP نفسه باعتباره التفعيل.
2. تأكد من أن GitHub Pages يستخدم **Deploy from a branch** والفرع الافتراضي. يدعم القالب مجلد الجذر `/` أو `/docs`.
3. شغّل workflow **Update SANS PIB index** يدويًا مرة أولى من Actions.
4. تحقق من أن `/sans/ccms/AIM/PIB/get` يعيد JSON، ثم افتح WX في التطبيق واضغط **UPDATE NOTAM** وأنت متصل بالإنترنت.

## ملاحظات مهمة

- الحزمة تحتوي على **آلية تحديث NOTAM**، وليست نسخة NOTAM محفوظة مسبقًا للعمل دون إنترنت. يلزم اتصال أولي لتحميل النشرة وحفظها في `perfnt`.
- لم يتم رفع الحزمة إلى GitHub أو نشرها؛ تم تجهيزها محليًا فقط.
- لا تحتوي الحزمة على credentials أو `keys.json`.
