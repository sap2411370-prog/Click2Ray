# Click2Ray

کلاینت اندروید فارسی Click2Ray با رابط مدیریت سرور و موتور اتصال مبتنی بر Xray از طریق افزونه Flutter V2Ray.

## امکانات فعلی
- دریافت اشتراک از سه منبع پیش‌فرض RadarHub، Verified Iran و Mixed Iran
- پشتیبانی از لینک‌های VLESS، VMess، Trojan، Shadowsocks، Hysteria2 و TUIC
- افزودن کانفیگ دستی، از کلیپ‌بورد یا QR
- گروه‌های شخصی و امکان حذف گروه/کانفیگ شخصی
- سه گروه منبع اصلی دائمی هستند و قابل حذف نیستند
- نگهداری کانفیگ‌های ذخیره‌شده هنگام خطای موقت منبع
- تست تأخیری سرورها با timeout کوتاه‌تر و استفاده مجدد از نتایج تازه
- اتصال از طریق موتور Xray افزونه flutter_v2ray_client

## منابع پیش‌فرض
1. https://radarhub.top/v2ray.txt
2. https://raw.githubusercontent.com/morpheusadam/v2ray-config/main/subs/bundles/verified-iran.txt
3. https://raw.githubusercontent.com/miladtahanian/Config-Collector/main/mixed_iran.txt

## ساخت APK
با هر push به شاخه main، GitHub Actions ابتدا تحلیل و تست Flutter را اجرا می‌کند و سپس APK نسخه release را می‌سازد. فایل APK در بخش Artifacts همان اجرای workflow قرار می‌گیرد.

## نکات
- نتیجه تست تأخیر به‌تنهایی تضمین‌کننده سرعت دانلود یا پایداری بلندمدت نیست.
- تنظیمات DNS و عبور LAN در نسخه فعلی به‌صورت گزینه‌های ذخیره‌شونده در رابط کاربری هستند؛ اعمال واقعی آن‌ها به پیکربندی موتور نیازمند پیاده‌سازی و تست مستقل است.
- برای امنیت، کانفیگ‌ها و لینک اشتراک را فقط از منابع مورد اعتماد وارد کنید.
