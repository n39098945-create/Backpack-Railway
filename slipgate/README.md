<div dir="rtl">

# SlipGate روی Fly.io

تونل **DNS** (DNSTT و NoizDNS) با [SlipGate](https://github.com/anonvector/slipgate)، به شکل یک **اپ جدا** روی Fly.io. از BackPack، پنل‌ها و سرور ایران استفاده نمی‌کند و آن‌ها را تغییر نمی‌دهد.

</div>

```text
SlipNet  ->  DNS resolver  ->  <dedicated IPv4>:53/udp  ->  SlipGate (Fly.io)  ->  Internet
```

<div dir="rtl">

## فهرست

- [چه چیزی لازم است](#نیازها)
- [نصب](#نصب)
- [رکوردهای DNS](#dns)
- [اتصال کاربر](#کلاینت)
- [متغیرها](#متغیرها)
- [هزینه](#هزینه)
- [نگه‌داری](#نگهداری)
- [عیب‌یابی](#عیبیابی)
- [جزئیات فنی](#فنی)
- [چه چیزی تست شده](#تست)

<a id="نیازها"></a>

## چه چیزی لازم است

- اکانت Fly.io با کارت ثبت‌شده
- یک دامنه که رکوردهای DNS آن دست شماست
- یک Fork از این مخزن

**روی Railway اجرا نمی‌شود:** تونل DNS به UDP روی پورت 53 نیاز دارد و Railway ورودی عمومی UDP ندارد.

<a id="نصب"></a>

## نصب

۱. مخزن را Fork کنید و در تب **Actions** فورک، workflowها را فعال کنید. اگر از قبل Fork دارید، **Sync fork ← Update branch** را بزنید.

۲. در Fly.io یک **Org token** بسازید.

۳. در فورک، **Settings ← Secrets and variables ← Actions**:

- در تب Secrets: ‏`FLY_API_TOKEN`
- در تب Variables: ‏`SLIPGATE_DOMAIN` (مثلاً `mydomain.com`، بدون `t.` و `https`)

توکن را هیچ‌وقت در فایل‌های مخزن یا چت ننویسید.

۴. **Actions ← SlipGate on Fly.io (deploy and test) ← Run workflow**

workflow این کارها را می‌کند: ساخت اپ، Volume و IPv4 اختصاصی، دیپلوی، و تست از بیرون. IPv4 در لاگ مرحلهٔ **Deploy** با عبارت `Dedicated IPv4` چاپ می‌شود.

۵. [رکوردهای DNS](#dns) را بسازید و workflow را دوباره اجرا کنید تا مسیر دامنه هم تست شود.

<a id="dns"></a>

## رکوردهای DNS

برای دامنهٔ `mydomain.com`:

| نوع | نام | مقدار |
|---|---|---|
| `A` | `ns` | IPv4 اختصاصی اپ |
| `NS` | `t` | `ns.mydomain.com` |

در Cloudflare رکورد `A` باید **DNS only** باشد (ابر خاکستری). انتشار رکوردها ممکن است کمی طول بکشد.

<a id="کلاینت"></a>

## اتصال کاربر

هنگام هر بار بالا آمدن، اپ لینک‌های `slipnet://` (یکی DNSTT و یکی NoizDNS) را در لاگ چاپ می‌کند:

</div>

```bash
fly logs -a slipgate-<github-username>
```

<div dir="rtl">

یا در داشبورد Fly، بخش **Logs** همان اپ. اگر لینک‌ها در لاگ اخیر نیستند، ماشین را یک بار Restart کنید. لینک را در اپ SlipNet وارد کنید.

**لینک رمز دارد.** آن را فقط به کاربران خودتان بدهید.

<a id="متغیرها"></a>

## متغیرها

همه در **Settings ← Secrets and variables ← Actions** تنظیم می‌شوند:

| نام | نوع | پیش‌فرض | توضیح |
|---|---|---|---|
| `FLY_API_TOKEN` | Secret | ندارد | الزامی |
| `SLIPGATE_DOMAIN` | Variable | `example.com` | دامنهٔ شما؛ تونل روی `t.<domain>`. مقدار پیش‌فرض فقط برای تست اولیه است |
| `SLIPGATE` | Variable | `true` | فعال‌کننده. `false` تونل را خاموش می‌کند، ولی ماشین و IP همچنان هزینه دارند |
| `SLIPGATE_PASSWORD` | Secret | خودکار | ۸ تا ۶۴ کاراکتر از `A-Z a-z 0-9 . _ @ -` |
| `SLIPGATE_APP_NAME` | Variable | `slipgate-<username>` | اگر نام تکراری بود |
| `FLY_REGION` | Variable | `fra` | فقط پیش از اولین دیپلوی انتخاب کنید؛ Volume به همان region بسته است |
| `FLY_ORG` | Variable | `personal` | نام سازمان Fly |

نام کاربری `user1` است. تغییر متغیرها با اجرای دوبارهٔ workflow اعمال می‌شود. اگر `SLIPGATE_PASSWORD` را از GitHub پاک کردید، در Fly هم `fly secrets unset SLIPGATE_PASSWORD -a <app>` را بزنید.

<a id="هزینه"></a>

## هزینه

هزینه جدا از اپ BackPack است و از اولین اجرا شروع می‌شود:

- IPv4 اختصاصی، حدود ۲ دلار در ماه
- یک ماشین `shared-cpu-1x` با ۲۵۶ مگابایت، همیشه روشن
- یک Volume یک گیگابایتی
- ترافیک خروجی

قیمت روز را در [صفحهٔ قیمت Fly](https://fly.io/docs/about/pricing/) ببینید. هر Fork که اجرا شود اپ و هزینهٔ خودش را دارد.

<a id="نگهداری"></a>

## نگه‌داری

- **آپدیت:** ‏Sync fork و بعد Run workflow. workflow خودکار با push اجرا نمی‌شود.
- **کلید و رمز** روی Volume می‌مانند، پس با دیپلوی دوباره لینک کاربرها معتبر است. تغییر دامنه یا رمز لینک تازه می‌خواهد.
- **نسخهٔ SlipGate** در `Dockerfile` ثابت است (`v1.6.8`) و با checksum بررسی می‌شود. برای ارتقا، نسخه و هر دو sha256 را با هم عوض کنید.
- **حذف کامل:** ‏`fly apps destroy <app>`. با این کار کلید هم پاک می‌شود.
- **اجرا از کامپیوتر خودتان:**

</div>

```bash
fly auth login
SLIPGATE_APP_NAME=my-slipgate SLIPGATE_DOMAIN=mydomain.com bash slipgate/deploy.sh
```

<div dir="rtl">

<a id="عیبیابی"></a>

## عیب‌یابی

| نشانه | علت و راه حل |
|---|---|
| `Add the repository secret FLY_API_TOKEN` | Secret در همین مخزن اضافه نشده |
| خطای `payment` یا `credit card` | کارت در اکانت Fly ثبت نشده |
| خطای `organization` | متغیر `FLY_ORG` را بگذارید |
| `Name has already been taken` | متغیر `SLIPGATE_APP_NAME` بگذارید |
| `FAIL: no answer through a public resolver` | رکوردهای `A` و `NS` را بررسی کنید؛ کمی صبر کنید |
| `SKIP: domain test` | `SLIPGATE_DOMAIN` تنظیم نشده |
| workflow فقط دو کادر `app name` و `region` می‌خواهد | این workflow مربوط به BackPack است، نه SlipGate |
| کلاینت وصل نمی‌شود | resolver دیگری در SlipNet امتحان کنید و `fly logs` را ببینید |

تونل DNS ذاتاً کند است و برای مرور سبک و پیام‌رسان مناسب است.

<a id="فنی"></a>

## جزئیات فنی

سه پروسه در یک کانتینر اجرا می‌شوند و اگر یکی بایستد، کانتینر دوباره راه می‌افتد:

| پروسه | آدرس |
|---|---|
| `slipgate dnsrouter` | `fly-global-services:53` (تنها ورودی عمومی) |
| `dnstt-server` (DNSTT و NoizDNS، با MTU 1232) | `127.0.0.1:5310` |
| `slipgate socks` (با نام کاربری و رمز) | `127.0.0.1:1080` |

فایل‌ها: `Dockerfile`، `entrypoint.sh`، `fly.toml`، `deploy.sh`، `test.sh` و `.github/workflows/slipgate-fly.yml`.

SSH، ‏StunTLS، ‏NaiveProxy، ‏Slipstream، ‏VayDNS و Soar در این اپ فعال نیستند.

<a id="تست"></a>

## چه چیزی تست شده

روی Fly.io واقعی (۲۲ دسامبر ۲۰۲۶)، با کلاینت `dnstt-client` و اتصال مستقیم به IP:

- عبور درخواست از تونل
- رد شدن رمز غلط
- دانلود ۲۰۰ کیلوبایت در حدود ۲ تا ۴ ثانیه

**هنوز تست نشده:** مسیر دامنه از راه resolver عمومی (با تنظیم `SLIPGATE_DOMAIN` خودکار تست می‌شود)، اپ SlipNet، و اتصال از داخل ایران.

## لایسنس و اعتبار

SlipGate از [anonvector](https://github.com/anonvector/slipgate) است (AGPL-3.0). این مخزن باینری آن را بازتوزیع نمی‌کند و هنگام build از ریلیز رسمی می‌گیرد.

</div>
