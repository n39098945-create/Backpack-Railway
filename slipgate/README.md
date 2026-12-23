<div dir="rtl">

# SlipGate روی Fly.io

هر ۱۰ تونل [SlipGate](https://github.com/anonvector/slipgate)، به شکل یک **اپ جدا** روی Fly.io. از BackPack، پنل‌ها و سرور ایران استفاده نمی‌کند و آن‌ها را تغییر نمی‌دهد.

</div>

| تونل | دامنه | نوع |
|---|---|---|
| `dnstt-socks` (و NoizDNS) | `t.example.com` | SOCKS5 |
| `dnstt-ssh` (و NoizDNS) | `ts.example.com` | SSH |
| `slipstream-socks` | `s.example.com` | SOCKS5 |
| `slipstream-ssh` | `ss.example.com` | SSH |
| `vaydns-socks` | `v.example.com` | SOCKS5 |
| `vaydns-ssh` | `vs.example.com` | SSH |
| `soar-direct` | `r.example.com` | مستقیم (بدون رمز) |
| `soar-ssh` | `rs.example.com` | SSH |
| `naive-socks` | `example.com` | SOCKS5 |
| `naive-ssh` | `example.com` | SSH |

```text
DNS tunnels:  SlipNet -> resolver -> <IPv4>:53/udp  -> SlipGate (Fly.io) -> Internet
NaiveProxy:   SlipNet ------------> <IPv4>:443/tcp -> Caddy (Fly.io)    -> Internet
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

**روی Railway اجرا نمی‌شود:** تونل‌های DNS به UDP روی پورت 53 نیاز دارند و Railway ورودی عمومی UDP ندارد.

<a id="نصب"></a>

## نصب

۱. مخزن را Fork کنید و در تب **Actions** فورک، workflowها را فعال کنید. اگر از قبل Fork دارید، **Sync fork ← Update branch** را بزنید.

۲. در Fly.io یک **Org token** بسازید.

۳. در فورک، **Settings ← Secrets and variables ← Actions ← Secrets**، ‏`FLY_API_TOKEN` را بسازید. توکن را هیچ‌وقت در فایل‌های مخزن، چت ننویسید.

۴. **Actions ← SlipGate on Fly.io (deploy and test) ← Run workflow**. کادرها:

| کادر | چه بنویسید |
|---|---|
| `domain` | دامنهٔ خودتان، مثلاً `mydomain.com` (بدون `https`). خالی = `example.com` برای تست اولیه |
| `enable` | تیک‌خورده = روشن |
| `disable` | تونل‌هایی که نمی‌خواهید، مثلاً `soar-direct,naive`. خالی = هر ۱۰ تا |
| `naive_domain` | فقط اگر NaiveProxy روی دامنهٔ دیگری باشد |
| `username` | نام کاربری تونل‌ها. خالی = `user1`. رمز در Secret `SLIPGATE_PASSWORD` است |
| `password` | رمز تونل‌ها. خالی = Secret `SLIPGATE_PASSWORD`، وگرنه خودکار. در لاگ پنهان می‌شود، ولی Secret امن‌تر است |
| `org` | سازمان Fly. خالی = `personal` |
| `app_name` | خالی = `slipgate-<username>` |
| `region` | `fra` |

کادرها ذخیره نمی‌شوند. اگر نمی‌خواهید هر بار پر کنید، در تب **Variables** مقدار `SLIPGATE_DOMAIN` (و در صورت نیاز `SLIPGATE_DISABLE`) را بگذارید.

workflow اپ، Volume و IPv4 اختصاصی را می‌سازد، دیپلوی می‌کند و همهٔ تونل‌ها را از بیرون تست می‌کند. IPv4 در لاگ مرحلهٔ **Deploy** چاپ می‌شود. اولین اجرا چند دقیقه طول می‌کشد، چون کلاینت تست Slipstream ساخته می‌شود.

۵. [رکوردهای DNS](#dns) را بسازید و workflow را دوباره اجرا کنید.

از workflow اصلی **Deploy to Fly.io** هم می‌شود: کادر `slipgate` را `yes` (همراه BackPack) یا `only` (فقط SlipGate) بگذارید و `slipgate_domain` و `slipgate_password` را پر کنید. بقیه در `slipgate_options` با فاصله: `user=ali disable=soar-direct,naive naive_domain=n.mydomain.com app=my-slipgate`. ‏`region` و `org` مشترک‌اند.

<a id="dns"></a>

## رکوردهای DNS

برای دامنهٔ `mydomain.com`:

| نوع | نام | مقدار |
|---|---|---|
| `A` | `ns` | IPv4 اختصاصی اپ |
| `NS` | `t` | `ns.mydomain.com` |
| `NS` | `ts` | `ns.mydomain.com` |
| `NS` | `s` | `ns.mydomain.com` |
| `NS` | `ss` | `ns.mydomain.com` |
| `NS` | `v` | `ns.mydomain.com` |
| `NS` | `vs` | `ns.mydomain.com` |
| `NS` | `r` | `ns.mydomain.com` |
| `NS` | `rs` | `ns.mydomain.com` |
| `A` | `@` (خود دامنه) | IPv4 اختصاصی اپ (برای NaiveProxy) |

در Cloudflare رکوردهای `A` باید **DNS only** باشند (ابر خاکستری). اگر خود دامنه سایت دارد، `naive_domain` را مثلاً `n.mydomain.com` بگذارید و رکورد `A` را برای آن بسازید. گواهی NaiveProxy خودکار گرفته می‌شود، بعد از اینکه رکورد `A` به اپ اشاره کند.

<a id="کلاینت"></a>

## اتصال کاربر

هنگام هر بار بالا آمدن، اپ لینک‌های `slipnet://` همهٔ تونل‌ها را با نامشان در لاگ چاپ می‌کند:

</div>

```bash
fly logs -a slipgate-<github-username>
```

<div dir="rtl">

یا در داشبورد Fly، بخش **Logs** همان اپ. اگر لینک‌ها در لاگ اخیر نیستند، ماشین را یک بار Restart کنید. لینک را در اپ SlipNet وارد کنید.

**لینک رمز دارد.** آن را فقط به کاربران خودتان بدهید.

**دربارهٔ `soar-direct`:** این تونل در خود SlipGate رمز ندارد. هر کسی که دامنه و کلید عمومی آن را داشته باشد می‌تواند از آن استفاده کند (فقط پورت‌های 80 و 443). اگر لازمش ندارید، در `disable` بنویسید `soar-direct`.

<a id="متغیرها"></a>

## متغیرها

در **Settings ← Secrets and variables ← Actions** تنظیم می‌شوند. کادرهای Run workflow بر Variableها مقدم‌اند:

| نام | نوع | پیش‌فرض | توضیح |
|---|---|---|---|
| `FLY_API_TOKEN` | Secret | ندارد | الزامی |
| `SLIPGATE_DOMAIN` | Variable | `example.com` | دامنهٔ شما. مقدار پیش‌فرض فقط برای تست اولیه است |
| `SLIPGATE_DISABLE` | Variable | خالی | تونل‌های خاموش |
| `SLIPGATE_NAIVE_DOMAIN` | Variable | همان دامنه | دامنهٔ NaiveProxy |
| `SLIPGATE` | Variable | `true` | فعال‌کننده. `false` تونل‌ها را خاموش می‌کند، ولی ماشین و IP همچنان هزینه دارند |
| `SLIPGATE_PASSWORD` | Secret | خودکار | ۸ تا ۶۴ کاراکتر از `A-Z a-z 0-9 . _ @ -` |
| `SLIPGATE_USER` | Variable | `user1` | نام کاربری |
| `SLIPGATE_APP_NAME` | Variable | `slipgate-<username>` | اگر نام تکراری بود |
| `FLY_REGION` | Variable | `fra` | فقط پیش از اولین دیپلوی انتخاب کنید؛ Volume به همان region بسته است |
| `FLY_ORG` | Variable | `personal` | نام سازمان Fly |

تغییر متغیرها با اجرای دوبارهٔ workflow اعمال می‌شود. اگر `SLIPGATE_PASSWORD` را از GitHub پاک کردید، در Fly هم `fly secrets unset SLIPGATE_PASSWORD -a <app>` را بزنید.

<a id="هزینه"></a>

## هزینه

هزینه جدا از اپ BackPack است و از اولین اجرا شروع می‌شود:

- IPv4 اختصاصی، حدود ۲ دلار در ماه
- یک ماشین `shared-cpu-1x` با ۵۱۲ مگابایت، همیشه روشن
- یک Volume یک گیگابایتی
- ترافیک خروجی

قیمت روز را در [صفحهٔ قیمت Fly](https://fly.io/docs/about/pricing/) ببینید. هر Fork که اجرا شود اپ و هزینهٔ خودش را دارد.

<a id="نگهداری"></a>

## نگه‌داری

- **آپدیت:** ‏Sync fork و بعد Run workflow. workflow خودکار با push اجرا نمی‌شود.
- **کلید و رمز** روی Volume می‌مانند، پس با دیپلوی دوباره لینک کاربرها معتبر است. تغییر دامنه یا رمز لینک تازه می‌خواهد.
- **نسخهٔ SlipGate** در `Dockerfile` ثابت است (`v1.6.8`) و با checksum بررسی می‌شود. برای ارتقا، نسخه و هر پنج sha256 را با هم عوض کنید.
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
| `SKIP: domain test` | دامنه داده نشده |
| `SKIP: naive-...` | رکورد `A` برای دامنهٔ NaiveProxy هنوز به اپ اشاره نمی‌کند |
| `401 Unauthorized` در مرحلهٔ Deploy | توکن Fly نامعتبر یا منقضی است؛ توکن تازه بسازید و Secret `FLY_API_TOKEN` را عوض کنید |
| workflow فقط دو کادر `app name` و `region` می‌خواهد | این workflow مربوط به BackPack است، نه SlipGate |
| کلاینت وصل نمی‌شود | resolver دیگری در SlipNet امتحان کنید و `fly logs` را ببینید |

تونل DNS ذاتاً کند است و برای مرور سبک و پیام‌رسان مناسب است.

<a id="فنی"></a>

## جزئیات فنی

همه در یک کانتینر اجرا می‌شوند و اگر یکی بایستد، کانتینر دوباره راه می‌افتد (لاگ می‌گوید کدام):

| پروسه | آدرس |
|---|---|
| `slipgate dnsrouter` | `fly-global-services:53/udp` (عمومی) |
| `caddy-naive` | `0.0.0.0:443/tcp` (عمومی) |
| تونل‌های DNS | `127.0.0.1:5310` تا `5317` |
| `slipgate socks` (با رمز) | `127.0.0.1:1080` |
| `sshd` (فقط forwarding، بدون shell) | `127.0.0.2:22` |

NaiveProxy اجازهٔ رفتن به آدرس‌های داخلی را نمی‌دهد (جز همین SSH). ولی کاربران SSH و SOCKS می‌توانند از داخل ماشین به هر مقصدی، از جمله شبکهٔ خصوصی سازمان Fly شما، وصل شوند؛ پس رمز را فقط به افراد مطمئن بدهید.

فایل‌ها: `Dockerfile`، `entrypoint.sh`، `fly.toml`، `deploy.sh`، `test.sh`، پوشهٔ `test/` و `.github/workflows/slipgate-fly.yml`.

StunTLS در این اپ فعال نیست.

<a id="تست"></a>

## چه چیزی تست شده

**هر ۱۰ تونل، ۲۲ دسامبر ۲۰۲۶:** همین image روی سرور GitHub ساخته و اجرا شد. از هر تونل درخواست اینترنت رد شد و (جز `soar-direct`) فایل ۲۰۰ کیلوبایتی دانلود شد. رمز غلط در تونل‌های SOCKS و `naive-socks` رد شد. NaiveProxy با گواهی آزمایشی و کلاینت `curl` تست شد.

**روی Fly.io واقعی:** فقط نسخهٔ قبلی (`dnstt-socks`) تست شده است. نسخهٔ ۱۰ تونلی هنوز روی Fly دیپلوی نشده، چون توکن Fly رد شد.

**هنوز تست نشده:** مسیر دامنه از راه resolver عمومی، گواهی واقعی NaiveProxy، اپ SlipNet، و اتصال از داخل ایران.

## لایسنس و اعتبار

SlipGate از [anonvector](https://github.com/anonvector/slipgate) است (AGPL-3.0). این مخزن باینری آن را بازتوزیع نمی‌کند و هنگام build از ریلیز رسمی می‌گیرد.

</div>
