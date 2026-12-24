<div dir="rtl">

# SlipGate روی Fly.io

هر ۱۰ تونل [SlipGate](https://github.com/anonvector/slipgate)، داخل **همان app** و همان ماشین BackPack روی Fly.io، ولی با **اتصال‌های کاملاً جدا**. تونل‌های SlipGate از تونل BackPack و سرور ایران رد نمی‌شوند.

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

۱. ‏**Sync fork ← Update branch** را بزنید.

۲. **Actions ← Deploy to Fly.io ← Run workflow** و این کادرها:

| کادر | چه بنویسید |
|---|---|
| `slipgate` | `yes`. ‏`default` یعنی همان وضعیت قبلی app، و `no` یعنی حذف تونل‌های SlipGate |
| `slipgate_domain` | دامنهٔ خودتان، مثلاً `mydomain.com`. بار اول اگر خالی باشد `example.com` (فقط تست) |
| `slipgate_password` | اختیاری. خالی = Secret `SLIPGATE_PASSWORD`، وگرنه خودکار |
| `slipgate_options` | اختیاری: `user=ali disable=soar-direct,naive naive_domain=n.mydomain.com` |

مقدارها روی app ذخیره می‌شوند و دیپلوی‌های بعدی نگهشان می‌دارند. بعد از دیپلوی، job به نام `slipgate-test` همهٔ تونل‌ها را از بیرون تست می‌کند.

۳. [رکوردهای DNS](#dns) را بسازید و workflow را دوباره اجرا کنید.

**با روشن کردن SlipGate این‌ها عوض می‌شود:**

- آدرس پنل BackPack می‌شود `https://<app>.fly.dev:8443/<path>/`، چون پورت 443 به NaiveProxy می‌رسد.
- حافظهٔ ماشین 1024 مگابایت می‌شود (اگر خودتان `memory` ندهید).
- یک IPv4 اختصاصی گرفته می‌شود.

اگر قبلاً app جدای `slipgate-...` ساخته‌اید، بعد از کار کردن این یکی پاکش کنید (`fly apps destroy <app>`) تا هزینه‌اش قطع شود. کلیدها و IP تازه‌اند، پس رکوردهای DNS و لینک کاربرها را عوض کنید.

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

هنگام هر بار بالا آمدن، app لینک‌های `slipnet://` همهٔ تونل‌ها را در لاگ چاپ می‌کند:

</div>

```bash
fly logs -a backpack-<github-username>
```

<div dir="rtl">

حدود ۳۰ ثانیه بعد از شروع، لینک‌های هر ۱۰ تونل (و دو لینک اضافهٔ NoizDNS) بعد از خط `[slipgate] Client configs` یکی‌یکی چاپ می‌شوند و آخرش `End of client configs` می‌آید. لینک را در SlipNet وارد کنید.

برای دیدن دوبارهٔ همهٔ لینک‌ها:

</div>

```bash
fly ssh console -a backpack-<github-username> -C slipgate-links
```

<div dir="rtl">

**لینک رمز دارد.** آن را فقط به کاربران خودتان بدهید.

**دربارهٔ `soar-direct`:** این تونل در خود SlipGate رمز ندارد. هر کسی که دامنه و کلید عمومی آن را داشته باشد می‌تواند از آن استفاده کند (فقط پورت‌های 53، 80 و 443؛ پورت 53 برای DNS اپ SlipNet لازم است). اگر لازمش ندارید، در `disable` بنویسید `soar-direct`.

<a id="متغیرها"></a>

## متغیرها

| نام | نوع | توضیح |
|---|---|---|
| `SLIPGATE` | Variable | `yes` یا `no` |
| `SLIPGATE_DOMAIN` | Variable | دامنهٔ شما |
| `SLIPGATE_PASSWORD` | Secret | ۸ تا ۶۴ کاراکتر از `A-Z a-z 0-9 . _ @ -` |
| `SLIPGATE_USER` | Variable | پیش‌فرض `user1` |
| `SLIPGATE_DISABLE` | Variable | تونل‌های خاموش، مثلاً `soar-direct,naive` |
| `SLIPGATE_NAIVE_DOMAIN` | Variable | پیش‌فرض همان دامنه |

کادرهای Run workflow بر Variableها مقدم‌اند.

<a id="هزینه"></a>

## هزینه

علاوه بر BackPack: IPv4 اختصاصی (حدود ۲ دلار در ماه)، ۵۱۲ مگابایت حافظهٔ بیشتر (حدود ۳ دلار در ماه) و ترافیک خروجی. قیمت روز: [صفحهٔ قیمت Fly](https://fly.io/docs/about/pricing/).

<a id="نگهداری"></a>

## نگه‌داری

- **آپدیت:** ‏Sync fork و بعد Run workflow.
- **کلید و رمز** روی همان Volume پنل (`/etc/x-ui/slipgate`) می‌مانند.
- **نسخهٔ SlipGate** در `Dockerfile` اصلی ثابت است (`v1.6.8`) و با checksum بررسی می‌شود.

<a id="عیبیابی"></a>

## عیب‌یابی

| نشانه | علت و راه حل |
|---|---|
| `FAIL: ... through public resolver` | رکوردهای `A` و `NS` را بررسی کنید؛ کمی صبر کنید |
| `SKIP: domain test` | دامنه داده نشده |
| `SKIP: naive-...` | رکورد `A` برای دامنهٔ NaiveProxy هنوز به app اشاره نمی‌کند |
| `[slipgate] ERROR: the firewall could not be set up` | SlipGate عمداً روشن نشده (BackPack کار می‌کند). لاگ را بفرستید |
| `401 Unauthorized` در مرحلهٔ Deploy | Secret `FLY_API_TOKEN` نامعتبر است |
| کلاینت وصل نمی‌شود | resolver دیگری در SlipNet امتحان کنید و `fly logs` را ببینید |

تونل DNS ذاتاً کند است و برای مرور سبک و پیام‌رسان مناسب است.

<a id="فنی"></a>

## جزئیات فنی

SlipGate کنار BackPack و پنل، داخل همان کانتینر و در یک محیط Debian جدا (`/opt/slipgate`) اجرا می‌شود:

| پروسه | آدرس داخلی | پورت عمومی |
|---|---|---|
| `slipgate dnsrouter` | `fly-global-services:53/udp` | 53/udp |
| `caddy-naive` | `8444` و `8081` | 443 و 80 |
| تونل‌های DNS | `127.0.0.1:5310` تا `5317` | |
| `slipgate socks` | `127.0.0.1:51080` | |
| `sshd` | `127.0.0.2:22` | |

فایروال داخل ماشین اجازه نمی‌دهد کاربران SlipGate به پنل‌ها و سرویس‌های محلی وصل شوند. شبکهٔ خصوصی سازمان Fly بسته نیست، پس رمز را فقط به افراد مطمئن بدهید.

<a id="تست"></a>

## چه چیزی تست شده

**۲۴ دسامبر ۲۰۲۶:** ایمیج کامل (BackPack + پنل + SlipGate) روی سرور GitHub ساخته و اجرا شد. هر ۱۰ تونل از بیرون کانتینر جواب دادند و کاربران SlipGate به پنل‌ها دسترسی نداشتند.

**هنوز تست نشده:** دیپلوی همین نسخه روی Fly.io واقعی، دامنه و گواهی واقعی، اپ SlipNet، و اتصال از داخل ایران.

## لایسنس و اعتبار

SlipGate از [anonvector](https://github.com/anonvector/slipgate) است (AGPL-3.0). این مخزن باینری آن را بازتوزیع نمی‌کند و هنگام build از ریلیز رسمی می‌گیرد.

</div>
