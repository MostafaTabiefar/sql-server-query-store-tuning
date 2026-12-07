# Starter prompts / پرامپت‌های شروع

Replace the `<...>` values. None of these prompts authorizes persistent changes.
مقادیر داخل `<...>` را جایگزین کنید. مجوز اجرای تغییر دائمی از این متن‌ها برداشت نمی‌شود.

## Agent with files and shell (Claude Code, Codex) / عامل با دسترسی فایل و Shell

Invoke the skill first: `/sql-server-query-tuning` in Claude Code, `$sql-server-query-tuning` in Codex. If it isn't listed, give the path of `SKILL.md` in the request.

```text
Use the sql-server-query-tuning skill to investigate <schema.object>.
Read AGENTS.md and the relevant sections of PLAYBOOK.md.
Evidence is in <path>. If CONNECTION.local.md exists, use that environment
and scope for read-only diagnosis only.
First explain the expensive statement and its likely cause, with query_id, plan_id and evidence.
Then create the v2, a validation script and a findings README in projects/<name>/.
Check output equivalence including duplicate multiplicity, NULLs, types and collation.
Label each file: drafted, reviewed, executed or deployed.
This request authorizes analysis and preparation only; do not run persistent changes.
```

```text
از skill sql-server-query-tuning برای بررسی <schema.object> استفاده کن.
AGENTS.md و بخش‌های مرتبط PLAYBOOK.md را بخوان.
شواهد در <مسیر فایل‌ها> است. اگر CONNECTION.local.md وجود دارد، برای
تشخیص فقط‌خواندنی از همان محیط و محدوده استفاده کن.
ابتدا Statement پرهزینه و علت محتمل را با query_id، plan_id و شواهد توضیح بده.
سپس v2، اسکریپت اعتبارسنجی و README یافته‌ها را در projects/<نام-پروژه>/ بساز.
برابری خروجی شامل تعداد تکرار ردیف‌ها، NULL، نوع داده و Collation را بررسی کن.
وضعیت هر فایل را مشخص کن: آماده‌شده، بررسی‌شده، اجراشده یا مستقرشده.
برای این درخواست فقط تحلیل و آماده‌سازی مجاز است؛ تغییر دائمی اجرا نکن.
```

## Chat project with attached files only (ChatGPT, Claude) / فقط فایل‌های پیوست

```text
These files relate to tuning a SQL Server query.
Work according to AGENTS.md, PROJECT_INSTRUCTIONS.md and the relevant section of PLAYBOOK.md.
Goal: reduce the time/cost of <schema.object or workload> with equivalent output.
Start from the current definition, the Query Store output, the metadata and the attached plan.
Separate observable evidence from hypotheses and explain the most important part of the plan.
Prepare any extra diagnostic script, a v2 with --OLD| lines, and validation with #temp tables.
Compare both the rows and their duplicate counts. Index/statistics ideas go in a separate proposal.
If an important file is missing, say exactly which file or output the next decision needs.
This chat has no confirmed server connection; do not assume execution or results.
```

```text
این فایل‌ها مربوط به Tuning یک کوئری SQL Server هستند.
طبق AGENTS.md، PROJECT_INSTRUCTIONS.md و بخش مرتبط PLAYBOOK.md کار کن.
هدف: کاهش زمان/هزینهٔ <schema.object یا نام workload> با خروجی معادل.
از تعریف فعلی، خروجی Query Store، متادیتا و Plan پیوست شروع کن.
شواهد قابل مشاهده را از فرضیه‌ها جدا کن و مهم‌ترین بخش Plan را توضیح بده.
اسکریپت تشخیص تکمیلی، v2 با --OLD| و اعتبارسنجی با #temp آماده کن.
هم ردیف‌ها و هم تعداد تکرار آن‌ها را مقایسه کن. Index/Statistics پیشنهاد جدا باشد.
اگر فایل مهمی موجود نیست، دقیق بگو کدام فایل یا خروجی برای تصمیم بعدی لازم است.
این گفت‌وگو اتصال تأییدشده‌ای به سرور ندارد؛ اجرا و نتیجه را فرض نکن.
```

## Review an existing plan / بررسی Plan موجود

```text
Review the attached plan according to section 3 of PLAYBOOK.md.
State which information is Estimated and which is Actual.
For each finding give the operator or warning, the evidence, the likely effect and the next check.
Set priority from the available evidence; do not guess actual values, run times or improvements.
```

```text
Plan پیوست را طبق بخش ۳ PLAYBOOK.md بررسی کن.
مشخص کن چه اطلاعاتی Estimated و چه اطلاعاتی Actual است.
برای هر یافته، اپراتور یا Warning مربوط، شواهد، اثر محتمل و بررسی بعدی را بنویس.
اولویت را از شواهد موجود تعیین کن؛ مقدار Actual، زمان اجرا یا بهبود را حدس نزن.
```

To continue in a new conversation, use [HANDOFF.md](HANDOFF.md).
برای ادامه در گفت‌وگوی جدید از [HANDOFF.md](HANDOFF.md) استفاده کنید.
