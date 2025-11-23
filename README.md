# Ultimate-Server-Backup-Solution

Ultimate Server Backup Solution - Comprehensive Auto-Discovery Backup

# Ultimate Server Backup Solution - مستندات جامع

````markdown
# 🚀 Ultimate Server Backup Solution

یک راه‌حل جامع و خودکار برای پشتیبان‌گیری از سرورهای لینوکس با قابلیت کشف خودکار سرویس‌ها

## 📋 فهرست مطالب

- [معرفی](#معرفی)
- [ویژگی‌های کلیدی](#ویژگیهای-کلیدی)
- [نصب و راه‌اندازی](#نصب-و-راهاندازی)
- [پیکربندی](#پیکربندی)
- [استفاده](#استفاده)
- [استراتژی‌های پشتیبان‌گیری](#استراتژیهای-پشتیبانگیری)
- [ساختار فایل‌ها](#ساختار-فایلها)
- [لاگ و گزارش‌ها](#لاگ-و-گزارشها)
- [اعلان‌ها](#اعلانها)
- [بازیابی](#بازیابی)
- [اتوماسیون](#اتوماسیون)
- [عیب‌یابی](#عیبیابی)
- [امنیت](#امنیت)

## 🎯 معرفی

**Ultimate Server Backup Solution** یک اسکریپت پیشرفته پشتیبان‌گیری است که به صورت خودکار تمامی سرویس‌های سرور شامل:

- 🐳 سرویس‌های Docker و Docker Compose
- 🗄️ پایگاه‌های داده (MongoDB, PostgreSQL, MySQL, Redis, Elasticsearch)
- 📁 سیستم فایل و پیکربندی‌های مهم
- ⚙️ تنظیمات سیستم و شبکه

را کشف و پشتیبان‌گیری می‌کند.

## ✨ ویژگی‌های کلیدی

### 🔍 کشف خودکار

- تشخیص خودکار پروژه‌های Docker Compose
- شناسایی containerهای مستقل
- کشف پایگاه‌های داده در حال اجرا
- تشخیص فایل‌سیستم‌های حیاتی

### 🔒 امنیت پیشرفته

- رمزنگاری AES-256 با PBKDF2
- مدیریت خودکار کلیدهای رمزنگاری
- بررسی دسترسی‌ها و مجوزها
- لاگ‌گیری امن

### 📊 مدیریت هوشمند

- فشرده‌سازی با سطوح مختلف
- تأیید سلامت پشتیبان
- مدیریت نگهداری خودکار
- گزارش‌دهی جامع JSON

### 🔄 قابلیت اطمینان

- جلوگیری از اجرای همزمان
- مدیریت خطای پیشرفته
- بازیابی از شکست
- نظارت بر منابع سیستم

## 🛠 نصب و راه‌اندازی

### پیش‌نیازها

```bash
# ابزارهای مورد نیاز
sudo apt update
sudo apt install docker.io docker-compose tar openssl rsync

# بررسی نسخه‌ها
docker --version
docker-compose --version
tar --version
openssl version
```
````

### نصب اسکریپت

```bash
# دانلود اسکریپت
sudo wget -O /usr/local/bin/ultimate_backup.sh https://raw.githubusercontent.com/your-repo/ultimate-backup/main/ultimate_backup.sh

# دادن مجوز اجرا
sudo chmod +x /usr/local/bin/ultimate_backup.sh

# ایجاد دایرکتوری‌های لازم
sudo mkdir -p /home/backups/{temp,archives,logs}
sudo mkdir -p /etc/backup

# ایجاد سیملینک برای دسترسی آسان
sudo ln -s /usr/local/bin/ultimate_backup.sh /usr/local/bin/ubackup
```

### راه‌اندازی اولیه

```bash
# اجرای اولیه برای تولید کلید رمزنگاری
sudo /usr/local/bin/ultimate_backup.sh

# بررسی لاگ
sudo tail -f /var/log/ultimate_backup.log
```

## ⚙️ پیکربندی

### پیکربندی اصلی

مقادیر پیش‌فرض در اسکریپت قابل تغییر هستند:

```bash
# مسیر اصلی پشتیبان‌گیری
readonly BACKUP_BASE_DIR="/home/backups"

# مدت نگهداری پشتیبان‌ها (روز)
readonly RETENTION_DAYS=7

# سطح فشرده‌سازی (1-9)
readonly COMPRESSION_LEVEL=6

# فعال/غیرفعال کردن ویژگی‌ها
readonly ENABLE_ENCRYPTION=true
readonly ENABLE_COMPRESSION=true
readonly VERIFY_BACKUP=true
readonly SEND_NOTIFICATIONS=true
```

### پیکربندی اعلان‌ها

**ایمیل:**

```bash
sudo mkdir -p /etc/backup
echo "admin@yourdomain.com" | sudo tee /etc/backup/email.conf
```

**Webhook:**

```bash
echo "https://hooks.slack.com/services/your/webhook/url" | sudo tee /etc/backup/webhook.conf
```

### پیکربندی محیط

برای تغییر مسیرهای جستجو، متغیرهای محیطی تنظیم کنید:

```bash
# اضافه کردن به ~/.bashrc یا /etc/environment
export BACKUP_BASE_DIR="/opt/backups"
export COMPRESSION_LEVEL=9
```

## 🚀 استفاده

### اجرای پایه

```bash
# پشتیبان‌گیری کامل
sudo ultimate_backup.sh full

# پشتیبان‌گیری افزایشی
sudo ultimate_backup.sh incremental

# پشتیبان‌گیری دیفرانسیلی
sudo ultimate_backup.sh differential
```

### اجرای پیشرفته

```bash
# اجرای ساده‌شده
sudo ubackup

# اجرا با خروجی جزئیات
sudo ubackup full | tee backup_output.log

# اجرا در پس‌زمینه
sudo nohup ubackup full > /dev/null 2>&1 &

# بررسی وضعیت اجرا
sudo ps aux | grep ultimate_backup
sudo tail -f /var/log/ultimate_backup.log
```

### گزینه‌های خط فرمان

```bash
# نمایش کمک
ultimate_backup.sh --help

# اجرا با استراتژی مختلف
ultimate_backup.sh [full|incremental|differential]

# اجرا با لاگ سطح دیباگ
DEBUG=true ultimate_backup.sh full
```

## 📈 استراتژی‌های پشتیبان‌گیری

### 🔄 Full Backup

- پشتیبان‌گیری کامل از تمام داده‌ها
- مناسب برای پشتیبان‌گیری هفتگی
- حجم بیشتر، بازیابی سریع‌تر

### 📊 Incremental Backup

- پشتیبان‌گیری فقط از داده‌های تغییر کرده
- مناسب برای پشتیبان‌گیری روزانه
- حجم کمتر، نیاز به زنجیره پشتیبان

### ⚡ Differential Backup

- پشتیبان‌گیری از تغییرات از آخرین پشتیبان کامل
- تعادل بین حجم و سرعت بازیابی

## 📁 ساختار فایل‌ها

```
/home/backups/
├── archives/           # پشتیبان‌های فشرده و رمزنگاری شده
│   └── ultimate_backup_full_srv2565604228_20241123_090347.tar.gz.enc
├── temp/              # فایل‌های موقت
├── logs/              # گزارش‌های JSON
│   └── ultimate_backup_full_srv2565604228_20241123_090347_report.json
└── .backup_key       # کلید رمزنگاری (در /etc/backup)
```

### ساختار پشتیبان

```
backup_name/
├── metadata/
│   ├── backup_manifest.json
│   └── backup_info.json
├── docker/
│   ├── project1/
│   │   ├── docker-compose.yml
│   │   ├── .env
│   │   ├── service1_inspect.json
│   │   └── service1_logs.txt
│   └── standalone_container/
├── databases/
│   ├── mongodb_project1/
│   ├── postgresql_system/
│   └── redis_container/
├── filesystems/
│   ├── system_etc/
│   ├── webapp_var_www/
│   └── config_etc_nginx/
├── configurations/
│   ├── system_fstab
│   ├── service_nginx.service
│   └── network_netplan.yaml
└── system/
    ├── package_list.txt
    ├── hostname.txt
    └── network_config.txt
```

## 📋 لاگ و گزارش‌ها

### لاگ فایل

```bash
# مشاهده لاگ زنده
sudo tail -f /var/log/ultimate_backup.log

# جستجو در لاگ
sudo grep "ERROR" /var/log/ultimate_backup.log
sudo grep "SUCCESS" /var/log/ultimate_backup.log

# لاگ سیستم
sudo journalctl -t ultimate_backup
```

### گزارش JSON

```json
{
  "backup_report": {
    "metadata": {
      "name": "ultimate_backup_full_srv2565604228_20241123_090347",
      "status": "completed",
      "strategy": "full",
      "hostname": "srv2565604228.bitcommand.net",
      "total_size": "2.1G",
      "integrity_status": "verified",
      "encryption_status": "enabled"
    },
    "performance": {
      "total_duration_seconds": "45",
      "discovery_duration_seconds": "2",
      "backup_duration_seconds": "40",
      "verification_duration_seconds": "3"
    },
    "summary": {
      "docker_services_backed_up": 9,
      "databases_backed_up": 3,
      "file_systems_backed_up": 15,
      "configurations_backed_up": 23
    }
  }
}
```

## 🔔 اعلان‌ها

### انواع اعلان

1. **اعلان دسکتاپ** (در صورت وجود GUI)
2. **ایمیل** (در صورت پیکربندی)
3. **Webhook** (برای Slack, Discord, etc.)
4. **System Logger**

### پیکربندی اعلان

```bash
# غیرفعال کردن اعلان‌ها
sudo sed -i 's/readonly SEND_NOTIFICATIONS=true/readonly SEND_NOTIFICATIONS=false/' /usr/local/bin/ultimate_backup.sh

# پیکربندی ایمیل
echo "backup-alerts@company.com" | sudo tee /etc/backup/email.conf

# پیکربندی وب‌هوک
echo "https://discord.com/api/webhooks/..." | sudo tee /etc/backup/webhook.conf
```

## 🔄 بازیابی

### بازیابی کامل سرور

```bash
# استخراج پشتیبان
sudo tar -xzf ultimate_backup_full_*.tar.gz -C /tmp/restore

# یا برای پشتیبان رمزنگاری شده
sudo openssl enc -d -aes-256-cbc -pbkdf2 \
  -pass file:/etc/backup/encryption.key \
  -in ultimate_backup_full_*.tar.gz.enc | tar -xz -C /tmp/restore
```

### بازیابی انتخابی

```bash
# مشاهده محتوای پشتیبان
tar -tzf ultimate_backup_full_*.tar.gz

# استخراج بخش خاص
tar -xzf ultimate_backup_full_*.tar.gz \
  --strip-components=2 \
  ultimate_backup_full_*/databases/mongodb_project1/
```

### بازیابی Docker

```bash
# بازیابی پروژه Docker Compose
cp /tmp/restore/docker/project1/docker-compose.yml /opt/apps/project1/
cd /opt/apps/project1
docker-compose up -d

# بازیابی پایگاه داده
docker exec -i project1_db mongorestore --drop < /tmp/restore/databases/mongodb_project1/dump.bson
```

## 🤖 اتوماسیون

### Cron Job

```bash
# ویرایش cron
sudo crontab -e

# پشتیبان‌گیری کامل هر یکشنبه ساعت 2 بامداد
0 2 * * 0 /usr/local/bin/ultimate_backup.sh full

# پشتیبان‌گیری افزایشی روزانه ساعت 1 بامداد
0 1 * * 1-6 /usr/local/bin/ultimate_backup.sh incremental

# پشتیبان‌گیری دیفرانسیلی روزانه ساعت 3 بامداد
0 3 * * 1-6 /usr/local/bin/ultimate_backup.sh differential
```

### Systemd Service

```bash
# ایجاد سرویس
sudo tee /etc/systemd/system/ultimate-backup.service > /dev/null << EOF
[Unit]
Description=Ultimate Server Backup Service
Requires=docker.service
After=docker.service

[Service]
Type=oneshot
ExecStart=/usr/local/bin/ultimate_backup.sh full
User=root
EOF

# ایجاد تایمر
sudo tee /etc/systemd/system/ultimate-backup.timer > /dev/null << EOF
[Unit]
Description=Run Ultimate Backup Weekly
Requires=ultimate-backup.service

[Timer]
OnCalendar=Sun 02:00:00
Persistent=true

[Install]
WantedBy=timers.target
EOF

# فعال‌سازی
sudo systemctl enable ultimate-backup.timer
sudo systemctl start ultimate-backup.timer
```

## 🐛 عیب‌یابی

### مشکلات متداول

**خطای دسترسی:**

```bash
sudo chmod +x /usr/local/bin/ultimate_backup.sh
sudo mkdir -p /home/backups
```

**خطای Docker:**

```bash
sudo systemctl status docker
sudo usermod -aG docker $USER
```

**خطای فضای دیسک:**

```bash
df -h /home/backups
sudo find /home/backups/archives -name "*.tar*" -mtime +30 -delete
```

### حالت دیباگ

```bash
# اجرا با لاگ مفصل
DEBUG=true ultimate_backup.sh full

# یا تغییر در اسکریپت
log_message "DEBUG" "Variable value: $VALUE"
```

### بررسی سلامت

```bash
# بررسی پشتیبان
sudo ultimate_backup.sh --verify

# بررسی فضای دیسک
sudo ultimate_backup.sh --disk-check

# نمایش وضعیت
sudo ultimate_backup.sh --status
```

## 🔒 امنیت

### مدیریت کلید

```bash
# تولید کلید جدید
sudo rm /etc/backup/encryption.key
sudo ultimate_backup.sh full

# پشتیبان‌گیری از کلید
sudo cp /etc/backup/encryption.key /secure/location/
sudo chmod 600 /secure/location/encryption.key
```

### محافظت از داده‌ها

- پشتیبان‌ها به صورت پیش‌فرض رمزنگاری می‌شوند
- کلیدها با مجوز 600 ذخیره می‌شوند
- لاگ‌ها در مسیرهای امن نگهداری می‌شوند
- انتقال امن پشتیبان‌ها توصیه می‌شود

### بهترین روش‌ها

1. **ذخیره‌سازی خارجی:** پشتیبان‌ها را در مکان فیزیکی متفاوت نگهداری کنید
2. **تست بازیابی:**定期 بازیابی را تست کنید
3. **نظارت:** فضای دیسک و اجرای پشتیبان را مانیتور کنید
4. **آپدیت:** اسکریپت را 定期 به روز کنید

## 📞 پشتیبانی

### منابع

- 📚 [مستندات کامل](docs/)
- 🐛 [گزارش مشکل](https://github.com/your-repo/ultimate-backup/issues)
- 💡 [درخواست ویژگی](https://github.com/your-repo/ultimate-backup/pulls)

### جامعه

- 💬 [گروه بحث](https://t.me/ultimate_backup)
- 📰 [بلاگ](https://blog.yourdomain.com/backup)
- 🎥 [آموزش‌های ویدیویی](https://youtube.com/playlist?list=...)

---

**توسعه داده شده با ❤️ برای جامعه متن‌باز**

```bash
# بررسی نسخه
ultimate_backup.sh --version

# نمایش اطلاعات
ultimate_backup.sh --info
```

این مستندات به صورت منظم به روز می‌شوند. برای آخرین نسخه، همیشه به ریپوزیتوری اصلی مراجعه کنید.

```

این مستندات جامع تمامی جنبه‌های استفاده از سرویس پشتیبان‌گیری را پوشش می‌دهد و به کاربران کمک می‌کند تا به بهترین شکل از این راه‌حل قدرتمند استفاده کنند.
```
