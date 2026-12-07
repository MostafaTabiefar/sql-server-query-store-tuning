# Handoff template / الگوی ادامهٔ کار در گفت‌وگوی بعدی

Fill this in with real values and give it, with the needed files, to the next conversation or agent. Keep environment details and business data only where you are allowed to.

```text
Continue the SQL Server tuning project according to AGENTS.md and PLAYBOOK.md:

Goal and object: <name and expected behavior>
Access mode: <files only / connected environment and allowed scope>
SQL Server version and compatibility level: <value or unknown>
Measurement window and timezone: <start, end, offset>

Files:
- Current definition and backup: <path / attachment>
- Query Store output and query_id / plan_id: <path and ids>
- Plan and metadata: <path / attachment>
- v2 and validation: <path / attachment>
- Findings README: <path / attachment>

Observed findings: <each finding with its evidence>
Unconfirmed hypotheses: <list>
Script status: <drafted / statically reviewed / parsed on server / executed / deployed>
Validation: <input scope, counts, duplicates, differences and observed timings>
Explicit authorizations so far: <exact target and action, or no persistent change allowed>
If deployed: <version, time with offset, rollback path, post-deploy evidence>
Next step: <concrete action and the evidence it needs>

Treat only documented results as settled, and continue the remaining independent work.
```

این الگو را با اطلاعات واقعی پر کنید و همراه فایل‌های لازم به گفت‌وگوی بعدی بدهید. اطلاعات محیط و دادهٔ کسب‌وکار را فقط در محل مجاز نگه دارید.

```text
ادامهٔ پروژهٔ SQL Server Tuning طبق AGENTS.md و PLAYBOOK.md:

هدف و آبجکت: <نام و رفتار مورد انتظار>
حالت دسترسی: <فقط فایل / محیط متصل و محدودهٔ مجاز>
نسخهٔ SQL Server و Compatibility Level: <مقدار یا نامشخص>
بازهٔ اندازه‌گیری و منطقهٔ زمانی: <شروع، پایان، Offset>

فایل‌ها:
- تعریف فعلی و نسخهٔ پشتیبان: <مسیر / پیوست>
- Query Store و query_id / plan_id: <مسیر و شناسه‌ها>
- Plan و متادیتا: <مسیر / پیوست>
- v2 و اعتبارسنجی: <مسیر / پیوست>
- README یافته‌ها: <مسیر / پیوست>

یافته‌های مشاهده‌شده: <هر یافته با شاهد>
فرضیه‌های تأییدنشده: <فهرست>
وضعیت اسکریپت‌ها: <آماده‌شده / بررسی ایستا / Parse روی سرور / اجرا / استقرار>
اعتبارسنجی: <دامنهٔ ورودی، شمارش، تکرارها، اختلاف‌ها و زمان‌های مشاهده‌شده>
مجوزهای صریح قبلی: <هدف و اقدام دقیق، یا هیچ تغییر دائمی مجاز نیست>
اگر مستقر شده: <نسخه، زمان با Offset، مسیر Rollback، شواهد بعد از استقرار>
قدم بعدی: <اقدام مشخص و شواهد لازم>

فقط نتیجه‌های مستند را قطعی بدان و کار مستقلِ باقیمانده را ادامه بده.
```
