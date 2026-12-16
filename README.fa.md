<div dir="rtl">

<div align="center">

# کیت بهینه‌سازی SQL Server با Query Store

**پروسیجرها، ویوها و کوئری‌های کند SQL Server را با Query Store پیدا کنید، طوری بازنویسی کنید که خروجی عوض نشود، و با اسکریپت بازگشت آماده روی سرور ببرید.**

[![SQL Server](https://img.shields.io/badge/SQL%20Server-2017%2B-CC2927)](#requirements)
[![Query Store](https://img.shields.io/badge/Query%20Store-T--SQL-0078D4)](https://learn.microsoft.com/sql/relational-databases/performance/monitoring-performance-by-using-the-query-store)
[![Python](https://img.shields.io/badge/Python-3.8%2B%2C%20no%20dependencies-3776AB?logo=python&logoColor=white)](#requirements)
[![AGENTS.md](https://img.shields.io/badge/AGENTS.md-Claude%20Code%20%C2%B7%20Codex%20%C2%B7%20ChatGPT-6E56CF)](#ai-agents)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

[English](README.md) · **فارسی**

<img src="assets/social-preview.png" alt="کیت بهینه‌سازی با Query Store: رتبه‌بندی دستورها بر اساس زمان کل، خواندن پلن اجرا، مقایسه‌ی خروجی قدیم و جدید و اجرا با اسکریپت بازگشت" width="900">

</div>

---

## روش کار

1. پرهزینه‌ترین دستورها را از **Query Store** بیرون بکشید.
2. **پلن اجرای** آن‌ها را ذخیره کنید و بخوانید.
3. کد را طوری بازنویسی کنید که سریع‌تر شود ولی خروجی **یکسان** بماند.
4. یکسان بودن خروجی را **ثابت کنید**: ردیف‌ها، تعداد تکراری‌ها، نوع ستون‌ها، NULLها و collation.
5. تغییر را همراه اسکریپت بازگشت خودکار روی سرور ببرید.

روش کامل در [PLAYBOOK.md](PLAYBOOK.md) است (به انگلیسی). این کیت از بهینه‌سازی ETLهای واقعی درآمده است. نتیجه‌ی سه پروسیجر، با خروجی یکسان و بدون ایندکس جدید:

| قبل | بعد | چند برابر سریع‌تر |
|---:|---:|---:|
| ۴۹۱ ثانیه | ۰٫۴ ثانیه | حدود ۱۲۰۰ |
| ۱۲۰ ثانیه | ۱۲ ثانیه | ۱۰ |
| ۱۱۷ ثانیه | ۱۳ ثانیه | ۹ |

کیت را می‌توانید دستی یا با هر ایجنت هوش مصنوعی به کار ببرید. همه‌ی قانون‌ها در یک فایل، [AGENTS.md](AGENTS.md)، آمده‌اند.

## محتویات

| مسیر | کاربرد |
|---|---|
| [PLAYBOOK.md](PLAYBOOK.md) | روش کار، خواندن پلن، ۲۳ الگوی اشتباه با راه‌حل، قانون‌های اعتبارسنجی و اجرا |
| `tools/qs_top_procs.sql` | هزینه‌ی هر پروسیجر و هر دستور از Query Store، همراه `plan_id` |
| `tools/qs_query_runtime_waits.sql` | زمان اجرا، نوع انتظارها و روند زمانی برای کوئری‌های بدون پروسیجر (Tabular، Power Query و گزارش‌ها) |
| `tools/export_plan.ps1` | ذخیره‌ی پلن‌ها در فایل `.sqlplan`، بدون بریده شدن متن در ۸۰۰۰ کاراکتر |
| `tools/plan_tree.py` | نمایش پلن به شکل درخت متنی: تخمین‌ها، ردیف‌های خوانده‌شده، شرط‌ها، هشدارها و ایندکس‌های پیشنهادی |
| `tools/deploy_v2.ps1` | رد کردن فایل‌های ناامن، ساخت اسکریپت بازگشت از نسخه‌ی فعلی سرور و بعد اجرای ALTER |
| `templates/06_validate_old_vs_new.sql` | مقایسه‌ی خروجی قدیم و جدید: شکل ستون‌ها، تعداد ردیف و مقایسه‌ی کامل با شمارش تکراری‌ها |
| `templates/07_validate_bucketed_checksum.sql` | همان مقایسه برای خروجی‌های خیلی بزرگ، به‌صورت دسته‌دسته |
| `templates/09_check_after_deploy.sql` | مقایسه‌ی Query Store قبل و بعد از اجرا |
| [docs/validation-protocol.md](docs/validation-protocol.md) | قانون‌های کارهای بزرگ‌تر با چند نسخه‌ی کاندید |
| [docs/tool-limitations.md](docs/tool-limitations.md) | چیزهایی که این ابزارها ثابت **نمی‌کنند** |
| [prompts/](prompts) | پرامپت‌های شروع و تحویل کار، به فارسی و انگلیسی |

## استفاده‌ی دستی

<div dir="ltr">

```powershell
# 1. Most expensive procedures in the last 14 days (read-only; creates session #temp tables)
sqlcmd -S <server> -d <db> -E -C -b -W -s "|" -f 65001 -t 300 -v ObjectLike="etl.%" Days=14 -i tools\qs_top_procs.sql

# 2. Export the plans of the top statements
.\tools\export_plan.ps1 -Server <server> -Database <db> -PlanIds 1234,5678 -OutDir .\plans

# 3. Read them (no SQL connection needed)
python -I tools\plan_tree.py plans\q42_p1234.sqlplan
```

</div>

بعد از آن، بخش ۲ [PLAYBOOK.md](PLAYBOOK.md) را از مرحله‌ی ۴ ادامه دهید.

<a id="ai-agents"></a>

## استفاده با ایجنت هوش مصنوعی

- **Claude Code:** پوشه را باز کنید. قانون‌ها خودکار خوانده می‌شوند و Skill با `/sql-server-query-tuning` اجرا می‌شود.
- **Codex:** پوشه را باز کنید و Skill را با `$sql-server-query-tuning` صدا بزنید.
- **ChatGPT یا پروژه‌ی چت Claude:** متن [prompts/PROJECT_INSTRUCTIONS.md](prompts/PROJECT_INSTRUCTIONS.md) را در دستورالعمل پروژه بگذارید و `AGENTS.md`، `PLAYBOOK.md` و `docs/tool-limitations.md` را پیوست کنید. قبل از فرستادن پلن یا کد، اطلاعات محیط خودتان را در آن‌ها مرور کنید.

برای اتصال به سرور، فایل `CONNECTION.md.template` را با نام `CONNECTION.local.md` کپی و پر کنید. این فایل در gitignore است و فقط محیط را معرفی می‌کند؛ اجازه‌ی اجرا نیست. هر اجرا روی سرور تأیید صریح شما را در همان گفت‌وگو لازم دارد.

<a id="requirements"></a>

## پیش‌نیازها

- SQL Server **2017** یا جدیدتر، با Query Store روشن روی دیتابیس
- `sqlcmd`
- Python 3.8 یا جدیدتر، بدون هیچ پکیج اضافه
- PowerShell 5.1 یا 7

ابزارها با Windows Authentication وصل می‌شوند و فقط می‌خوانند، به‌جز `deploy_v2.ps1` وقتی بدون `-DryRun` اجرا شود. با `-DryRun` هم به سرور وصل می‌شود.

## اصول ایمنی

- بررسی فقط خواندنی است. هر DDL و DML قبل از اجرا نشان داده و صریحاً تأیید می‌شود.
- خروجی بازنویسی باید **یکسان** باشد. چون `EXCEPT` تکراری‌ها را نمی‌بیند، تعداد ردیف‌ها و تکراری‌ها جداگانه مقایسه می‌شود.
- هر بار فقط یک آبجکت روی سرور می‌رود و اسکریپت بازگشت همیشه قبل از آن ساخته می‌شود.
- ایندکس و آمار فقط به DBA پیشنهاد می‌شود و بخشی از این تغییر نیست.
- طراحی ETL عوض نمی‌شود.
- پلن‌ها، کدها و نتیجه‌ها روی سیستم خودتان می‌مانند. `.gitignore` آن‌ها را کنار می‌گذارد، ولی محتوایشان را پاک‌سازی نمی‌کند.

## مشارکت

اصلاح و الگوی جدید پذیرفته می‌شود. یک Issue یا Pull Request باز کنید و قبلش نام‌ها، متن کوئری‌ها و داده‌های واقعی را با نمونه‌ی ساختگی عوض کنید.

## مجوز

منتشرشده با [مجوز MIT](LICENSE).

</div>
