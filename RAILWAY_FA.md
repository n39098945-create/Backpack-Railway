<p align="center"><a href="README_FA.md">راهنمای اصلی</a></p>

<div dir="rtl">

# دیپلوی روی Railway با GitHub Actions

ورک‌فلوی **Deploy to Railway** همهٔ کارها را خودش انجام می‌دهد: پروژه و سرویس را می‌سازد (یا همان قبلی را پیدا می‌کند)، Volume را روی `/etc/x-ui` می‌گذارد، متغیرها را ثبت می‌کند، دامنه می‌سازد و پروژه را build و دیپلوی می‌کند.

> **SlipGate روی Railway اجرا نمی‌شود**، چون تونل‌های DNS آن به UDP عمومی نیاز دارند. برای آن از [Fly.io](README_FA.md#flyio) استفاده کن.

## نصب

### ۱. Fork

مخزن را **Fork** کن (اگر از قبل داری، **Sync fork ← Update branch** بزن). در تب **Actions** اجرای ورک‌فلوها را فعال کن.

### ۲. توکن Railway

در [railway.com/account/tokens](https://railway.com/account/tokens) یک توکن **اکانت** بساز: در فیلد Workspace گزینهٔ **No workspace** را انتخاب کن.

- توکن **Project** یا Workspace کافی نیست، چون ورک‌فلو باید پروژه و سرویس بسازد.
- این توکن به **همهٔ اکانت Railway** دسترسی دارد. فقط در Secrets همین مخزن نگهش دار.

### ۳. Secretها

در Fork: **Settings ← Secrets and variables ← Actions ← New repository secret**

| Secret | الزامی؟ | مقدار |
|---|---|---|
| `RAILWAY_API_TOKEN` | بله | توکن قدم ۲ |
| `TUNNEL_LINK` | بله (بار اول) | Setup Link تونل BackPack (`backpack://…`) |
| `PANEL_PASSWORD` | توصیه می‌شود | رمز پنل BackPack، ۸ تا ۱۲۸ کاراکتر |
| `TEST_LINK` | نه | لینک تست اتصال |
| `REBECCA_NODE_BUNDLE` | فقط نود ربکا | [بستهٔ نصب نود](README_FA.md#راهاندازی-نود-ربکا) |
| `REBECCA_CONTROL_BOOTSTRAP` | نه | فقط نود به مستر |

ساختن Setup Link روی سرور ایران: [راهنمای اصلی](README_FA.md#نصب-در-۵-قدم).

### ۴. اجرا

**Actions ← Deploy to Railway ← Run workflow**. بار اول همهٔ کادرها را خالی بگذار. build چند دقیقه طول می‌کشد. آخر لاگ آدرس دامنه نوشته می‌شود.

### ۵. بررسی

در Railway: پروژه ← سرویس ← **Deployments ← View Logs**. باید این‌ها را ببینی:

</div>

```text
[panel] web panel on port 7777 under /<path>/
[tunnel-setup] Tunnel is up and connected.
```

<div dir="rtl">

پنل BackPack: `https://<دامنه>/<path>/`

برای پنل 3x-ui ورک‌فلو را با `domain_port` = `2053` اجرا کن و **همان لحظه** رمز `admin` / `admin` را عوض کن. برگشت: `domain_port` = `7777`.

## کادرهای Run workflow

کادر خالی یا `default` یعنی مقدار Secret یا Variable هم‌نام. اگر آن هم خالی باشد، **مقدار قبلی روی سرویس می‌ماند**.

| کادر | کارش | پیش‌فرض بار اول |
|---|---|---|
| `project_name` | نام پروژه در Railway | `backpack-<نام-GitHub>` |
| `service_name` | نام سرویس | `backpack` |
| `workspace` | فقط برای ساخت پروژه وقتی چند workspace داری | خالی |
| `xray_panel` | `sanaei` یا `rebecca` | `sanaei` |
| `domain_port` | دامنه کدام پورت را نشان بدهد: `7777` یا `2053` | `7777` |
| `backpack_webui` | پنل وب BackPack | روشن |
| `backpack_monitor` | watchdog و بات تلگرام | روشن |
| `tunnel_link` | Setup Link | Secret |
| `test_link` | لینک تست اتصال | Secret |
| `panel_password` | رمز پنل BackPack | Secret |
| `panel_port` | پورت پنل BackPack | `7777` |
| `rebecca_node_port` | پورت نود | `62050` |
| `rebecca_node_public` | اتصال مستقیم پنل به نود؛ TCP Proxy خودکار ساخته می‌شود | `false` |
| `rebecca_node_to_master` | چاپ گواهی نود در لاگ | `false` |
| `rebecca_node_bundle` | بستهٔ نصب نود | Secret |
| `rebecca_control_bootstrap` | فایل bootstrap | Secret |

رمز و لینک را ترجیحاً در Secrets بگذار، نه در کادرها. لاگ Actions در Fork عمومی را همه می‌بینند؛ مقدارهای محرمانه در آن پنهان می‌شوند.

### Variableهای اختیاری

در تب **Variables** همان صفحه: `RAILWAY_PROJECT`، `RAILWAY_SERVICE`، `RAILWAY_WORKSPACE`، `XRAY_PANEL`، `DOMAIN_PORT`، `PANEL_PORT`، `BACKPACK_WEBUI`، `BACKPACK_MONITOR`، `REBECCA_NODE_PORT`، `REBECCA_NODE_PUBLIC`، `REBECCA_NODE_TO_MASTER` و `RAILWAY_AUTODEPLOY` = `true` (دیپلوی با هر push).

معنی هر متغیر: [جدول متغیرها](README_FA.md#متغیرها).

## اگر قبلاً دستی دیپلوی کرده‌ای

- `project_name` و `service_name` را **دقیقاً** مثل Railway بنویس (یا Variable بگذار)، وگرنه پروژهٔ دوم ساخته می‌شود و دو کانتینر تونل را از هم می‌گیرند.
- در سرویس: **Settings ← Source ← Disconnect**، تا هر commit دو بار دیپلوی نشود.
- Volume موجود باید روی `/etc/x-ui` باشد.

## آپدیت

**Sync fork** و بعد **Run workflow** (یا `RAILWAY_AUTODEPLOY`). داده‌ها روی Volume می‌مانند.

## پاک کردن یک متغیر

خالی گذاشتن کادر چیزی را پاک نمی‌کند. متغیر را در Railway (تب **Variables**) حذف کن و Secret هم‌نام را هم در GitHub پاک کن. مثلاً `TEST_LINK` بعد از تمام شدن تست.

## از روی کامپیوتر خودت

</div>

```bash
npm i -g @railway/cli
export RAILWAY_API_TOKEN=... RAILWAY_PROJECT=my-backpack
export TUNNEL_LINK='backpack://...' PANEL_PASSWORD='choose-a-strong-password'
bash railway-deploy.sh
```

<div dir="rtl">

## عیب‌یابی

| پیام | راه حل |
|---|---|
| `RAILWAY_API_TOKEN is empty` | Secret را بساز |
| `Railway did not accept the token` | توکن باید **اکانت** باشد (No workspace)، نه Project |
| `Could not create the project` | اگر چند workspace داری، کادر `workspace` را پر کن؛ پلن و سقف پروژه‌ها را هم بررسی کن |
| `TUNNEL_LINK is empty` | Secret `TUNNEL_LINK` را بساز |
| `Could not create the volume` | پلن به سقف Volume رسیده؛ Volume بی‌استفاده را پاک کن |
| `has a volume on …` | مسیر Volume را `/etc/x-ui` کن |
| `Several projects are called …` | نام یکی را عوض کن |
| `already has a TCP proxy for port …` | TCP Proxy را حذف کن یا `rebecca_node_port` را برابرش بگذار |
| `The deployment failed` | لاگ build را بالاتر در همان اجرا ببین |

خطاهای خود تونل و پنل: [عیب‌یابی اصلی](README_FA.md#عیبیابی). هزینه‌ها: [راهنمای اصلی](README_FA.md#هزینهها).

</div>
