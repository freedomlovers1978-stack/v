# مختبر "صندوق التحوط" مع Ollama (تعليمي، أموال وهمية)

## Windows
1. افتح PowerShell كمسؤول ونفّذ: `wsl --install` ثم أعد تشغيل الجهاز.
2. افتح Ubuntu من قائمة ابدأ وأنشئ مستخدمًا.
3. انسخ `install.sh` إلى جهازك (مثلًا مجلد Downloads) ثم نفّذ داخل Ubuntu:
   `cp /mnt/c/Users/<اسمك>/Downloads/install.sh ~ && sed -i 's/\r$//' ~/install.sh && bash ~/install.sh`

## Linux / macOS
`bash install.sh` (بمستخدم عادي، ليس root)

## نموذجك وحساب Ollama
- يختار السكربت أول نموذج موجود عندك، وإلا ينزّل `qwen3:8b`.
- لتحديد نموذج: `OLLAMA_MODEL=اسم-النموذج bash install.sh`
- للنماذج السحابية: `ollama signin` ثم مرّر اسم النموذج السحابي.
- إذا كان Ollama مثبّتًا على Windows ولم يره WSL، يثبّت السكربت نسخة داخل WSL، وعليك حينها `ollama signin` داخلها.
- إذا استخدمت تطبيق Ollama على Windows، ارفع Context length إلى 64k من إعداداته.

## التشغيل
| الأمر | الوظيفة |
|---|---|
| `lab-claude` | Claude Code على نموذج Ollama |
| `lab-agents` | TradingAgents |
| `lab-fund` | ai-hedge-fund (يحتاج مفتاح financialdatasets.ai) |
| `lab-alpaca` | ربط Alpaca بمفاتيح التداول **الوهمي** |

المكتبات الأخرى في `~/hedge-lab/venvs/`، مثل:
`~/hedge-lab/venvs/freqtrade/bin/freqtrade --help`

## تنبيهات
- لا تُدخل مفاتيح حساب حقيقي. النتائج ليست نصيحة استثمارية.
- TradingAgents قد يطلب مفتاح Tauric للبيانات المالية.
- gs-quant يحتاج بيانات اعتماد من Goldman لكثير من وظائفه.
- على معالجات ARM قد يفشل تثبيت qlib.
