# Click2Ray

کلاینت اندروید فارسی Click2Ray با رابط مدیریت سرور و موتور اتصال مبتنی بر Xray از طریق افزونه Flutter V2Ray.

## امکانات فعلی
- دریافت اشتراک از سه منبع پیش‌فرض RadarHub، Verified Iran و Mixed Iran
- پشتیبانی از لینک‌های VLESS، VMess، Trojan، Shadowsocks، SOCKS و Hysteria/Hysteria2
- افزودن کانفیگ دستی، از کلیپ‌بورد یا QR
- گروه‌های شخصی و امکان حذف گروه/کانفیگ شخصی
- سه گروه منبع اصلی دائمی هستند و قابل حذف نیستند
- نگهداری کانفیگ‌های ذخیره‌شده هنگام خطای موقت منبع
- تست تأخیری سرورها با timeout کوتاه‌تر و استفاده مجدد از نتایج تازه
- اتصال از طریق موتور Xray افزونه flutter_v2ray_client
- نگهداری رمزگذاری‌شده کانفیگ‌ها و اطلاعات حساس با Android Keystore؛ مهاجرت خودکار داده‌های قدیمی از SharedPreferences

## منابع پیش‌فرض
1. https://radarhub.top/v2ray.txt
2. https://raw.githubusercontent.com/morpheusadam/v2ray-config/main/subs/bundles/verified-iran.txt
3. https://raw.githubusercontent.com/miladtahanian/Config-Collector/main/mixed_iran.txt

## بررسی کیفیت کد
با هر push به شاخه main، GitHub Actions تحلیل استاتیک و تست‌های واحد Flutter را اجرا می‌کند. این workflow عمداً APK تولید نمی‌کند.

برای ساخت APK فقط پس از تکمیل اصلاحات و تأیید نهایی پروژه، workflow ساخت جداگانه فعال خواهد شد.

## نکات
- نتیجه تست تأخیر به‌تنهایی تضمین‌کننده سرعت دانلود یا پایداری بلندمدت نیست.
- DNS انتخاب‌شده در پیکربندی Xray تنظیم می‌شود.
- گزینه عبور LAN از فهرست subnetهای مستندشده توسط افزونه flutter_v2ray_client استفاده می‌کند؛ رفتار واقعی آن باید روی دستگاه Android و شبکه‌های مختلف بررسی شود.
- ذخیره‌سازی امن Android به API 23 یا بالاتر نیاز دارد؛ در پیکربندی نهایی باید minSdk روی 23 تنظیم و Android Auto Backup غیرفعال شود تا داده رمزگذاری‌شده با کلید Keystore ناسازگار نشود.
- پشتیبان کپی‌شده شامل لینک‌های دسترسی است و رمزگذاری نشده؛ آن را مثل رمز عبور نگه‌داری کنید.
- برای امنیت، کانفیگ‌ها و لینک اشتراک را فقط از منابع مورد اعتماد وارد کنید.
