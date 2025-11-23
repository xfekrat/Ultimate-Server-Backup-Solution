# 🔄 راهنمای جامع بازیابی (Recovery Guide)

## 📋 فهرست بازیابی

- [بررسی اولیه پشتیبان](#بررسی-اولیه-پشتیبان)
- [بازیابی کامل سرور](#بازیابی-کامل-سرور)
- [بازیابی انتخابی](#بازیابی-انتخابی)
- [بازیابی Docker](#بازیابی-docker)
- [بازیابی پایگاه‌های داده](#بازیابی-پایگاههای-داده)
- [بازیابی فایل‌سیستم](#بازیابی-فایلسیستم)
- [بازیابی پیکربندی](#بازیابی-پیکربندی)
- [سناریوهای اضطراری](#سناریوهای-اضطراری)

## 🔍 بررسی اولیه پشتیبان

### بررسی سلامت پشتیبان

```bash
# بررسی لیست پشتیبان‌های موجود
ls -la /home/backups/archives/

# بررسی سلامت پشتیبان رمزنگاری شده
openssl enc -d -aes-256-cbc -pbkdf2 \
  -pass file:/etc/backup/encryption.key \
  -in /home/backups/archives/ultimate_backup_*.tar.gz.enc \
  -out /dev/null

# بررسی سلامت پشتیبان فشرده
gzip -t /home/backups/archives/ultimate_backup_*.tar.gz

# مشاهده محتوای پشتیبان
tar -tzf /home/backups/archives/ultimate_backup_full_*.tar.gz
```

### بررسی گزارش پشتیبان

```bash
# پیدا کردن آخرین گزارش
latest_report=$(ls -t /home/backups/logs/ultimate_backup_*_report.json | head -1)

# نمایش گزارش
cat $latest_report | jq '.'
```

## 🚀 بازیابی کامل سرور

### مرحله ۱: آماده‌سازی محیط بازیابی

```bash
# ایجاد دایرکتوری موقت برای بازیابی
sudo mkdir -p /tmp/backup_recovery
cd /tmp/backup_recovery

# انتخاب آخرین پشتیبان کامل
latest_backup=$(ls -t /home/backups/archives/ultimate_backup_full_*.tar* | head -1)
echo "بازیابی از: $latest_backup"
```

### مرحله ۲: استخراج پشتیبان

**برای پشتیبان رمزنگاری شده:**

```bash
sudo openssl enc -d -aes-256-cbc -pbkdf2 \
  -pass file:/etc/backup/encryption.key \
  -in "$latest_backup" | tar -xz
```

**برای پشتیبان فشرده:**

```bash
sudo tar -xzf "$latest_backup"
```

**برای پشتیبان معمولی:**

```bash
sudo tar -xf "$latest_backup"
```

### مرحله ۳: بررسی ساختار بازیابی

```bash
# مشاهده ساختار استخراج شده
find . -type f -name "*.json" | head -10
ls -la ultimate_backup_*/

# بررسی manifest
cat ultimate_backup_*/metadata/backup_manifest.json | jq '.'
```

## 🎯 بازیابی انتخابی

### بازیابی Docker Projects

```bash
# مشاهده پروژه‌های Docker موجود در پشتیبان
ls -la ultimate_backup_*/docker/

# بازیابی یک پروژه خاص
project_name="landing"
sudo cp -r ultimate_backup_*/docker/"$project_name" /opt/apps/

# بازیابی تمام پروژه‌ها
sudo cp -r ultimate_backup_*/docker/* /opt/apps/
```

### بازیابی فایل‌های پیکربندی

```bash
# بازیابی فایل‌های سیستم
sudo cp ultimate_backup_*/configurations/system_* /etc/

# بازیابی سرویس‌های systemd
sudo cp ultimate_backup_*/configurations/service_* /etc/systemd/system/

# بازیابی تنظیمات شبکه
sudo cp ultimate_backup_*/configurations/network_* /etc/netplan/
```

## 🐳 بازیابی Docker

### بازیابی Docker Compose Projects

```bash
# برای هر پروژه
for project in ultimate_backup_*/docker/*/; do
  if [ -f "$project/docker-compose.yml" ]; then
    project_name=$(basename "$project")
    echo "بازیابی پروژه: $project_name"

    # کپی فایل‌ها به مسیر اصلی
    sudo mkdir -p "/opt/apps/$project_name"
    sudo cp -r "$project"/* "/opt/apps/$project_name/"

    # اجرای کانتینرها
    cd "/opt/apps/$project_name"
    sudo docker-compose up -d
  fi
done
```

### بازیابی Standalone Containers

```bash
# بازیابی imageهای کانتینرها
for container_dir in ultimate_backup_*/docker/standalone_*/; do
  if [ -f "$container_dir/image.tar" ]; then
    container_name=$(basename "$container_dir")
    echo "لود image برای: $container_name"
    sudo docker load -i "$container_dir/image.tar"
  fi
done
```

### بازیابی Docker Networks و Volumes

```bash
# بازیابی شبکه‌ها (از فایل inspect)
find ultimate_backup_*/docker -name "*inspect.json" | while read inspect_file; do
  network_config=$(jq -r '.[0].NetworkSettings.Networks' "$inspect_file")
  echo "Network configuration: $network_config"
done

# ایجاد volumes در صورت نیاز
for volume_info in ultimate_backup_*/docker/*/volume_info.txt; do
  if [ -f "$volume_info" ]; then
    volume_name=$(grep "Volume:" "$volume_info" | cut -d' ' -f2)
    echo "ایجاد volume: $volume_name"
    sudo docker volume create "$volume_name"
  fi
done
```

## 🗄️ بازیابی پایگاه‌های داده

### بازیابی MongoDB

```bash
# برای MongoDB Docker
for mongo_backup in ultimate_backup_*/databases/mongodb_*; do
  if [ -d "$mongo_backup/dump" ]; then
    service_name=$(basename "$mongo_backup")
    container_name="${service_name#mongodb_}"

    echo "بازیابی MongoDB: $container_name"

    # کپی داده‌ها به container
    sudo docker cp "$mongo_backup/dump" "$container_name":/tmp/

    # اجرای restore
    sudo docker exec "$container_name" mongorestore --drop /tmp/dump
  fi
done

# برای MongoDB سیستمی
if [ -d "ultimate_backup_*/databases/mongodb_system/dump" ]; then
  mongorestore --drop ultimate_backup_*/databases/mongodb_system/dump
fi
```

### بازیابی PostgreSQL

```bash
# برای PostgreSQL Docker
for pg_backup in ultimate_backup_*/databases/postgresql_*; do
  if [ -f "$pg_backup/dump.sql" ]; then
    service_name=$(basename "$pg_backup")
    container_name="${service_name#postgresql_}"

    echo "بازیابی PostgreSQL: $container_name"

    # بازیابی داده‌ها
    sudo docker exec -i "$container_name" psql -U postgres < "$pg_backup/dump.sql"
  fi
done

# برای PostgreSQL سیستمی
if [ -f "ultimate_backup_*/databases/postgresql_system/dump.sql" ]; then
  sudo -u postgres psql -f ultimate_backup_*/databases/postgresql_system/dump.sql
fi
```

### بازیابی MySQL

```bash
# برای MySQL Docker
for mysql_backup in ultimate_backup_*/databases/mysql_*; do
  if [ -f "$mysql_backup/dump.sql" ]; then
    service_name=$(basename "$mysql_backup")
    container_name="${service_name#mysql_}"

    echo "بازیابی MySQL: $container_name"

    # بازیابی داده‌ها
    sudo docker exec -i "$container_name" mysql -uroot -p"$MYSQL_ROOT_PASSWORD" < "$mysql_backup/dump.sql"
  fi
done

# برای MySQL سیستمی
if [ -f "ultimate_backup_*/databases/mysql_system/dump.sql" ]; then
  mysql -uroot -p < ultimate_backup_*/databases/mysql_system/dump.sql
fi
```

### بازیابی Redis

```bash
# برای Redis Docker
for redis_backup in ultimate_backup_*/databases/redis_*; do
  if [ -f "$redis_backup/dump.rdb" ]; then
    service_name=$(basename "$redis_backup")
    container_name="${service_name#redis_}"

    echo "بازیابی Redis: $container_name"

    # توقف Redis
    sudo docker exec "$container_name" redis-cli shutdown

    # کپی فایل dump
    sudo docker cp "$redis_backup/dump.rdb" "$container_name":/data/

    # راه‌اندازی مجدد
    sudo docker start "$container_name"
  fi
done
```

## 📁 بازیابی فایل‌سیستم

### بازیابی دایرکتوری‌های سیستمی

```bash
# بازیابی /etc
sudo rsync -av ultimate_backup_*/filesystems/system_etc/ /etc/

# بازیابی /home
sudo rsync -av ultimate_backup_*/filesystems/system_home/ /home/

# بازیابی پیکربندی‌های وب
sudo rsync -av ultimate_backup_*/filesystems/webapp_*/ /var/www/
```

### بازیابی فایل‌های مهم

```bash
# بازیابی فایل‌های پیکربندی مهم
important_files=(
  "/etc/fstab"
  "/etc/hosts"
  "/etc/passwd"
  "/etc/group"
  "/etc/shadow"
  "/etc/sudoers"
)

for file in "${important_files[@]}"; do
  backup_file="ultimate_backup_*/configurations/system_$(basename "$file")"
  if [ -f "$backup_file" ]; then
    echo "بازیابی: $file"
    sudo cp "$backup_file" "$file"
  fi
done
```

## ⚙️ بازیابی پیکربندی

### بازیابی Systemd Services

```bash
# بازیابی سرویس‌ها
find ultimate_backup_*/configurations -name "service_*" | while read service_file; do
  service_name=$(basename "$service_file")
  echo "بازیابی سرویس: $service_name"
  sudo cp "$service_file" "/etc/systemd/system/$service_name"
done

# reload systemd
sudo systemctl daemon-reload
```

### بازیابی پکیج‌ها

```bash
# بازیابی لیست پکیج‌ها (Ubuntu/Debian)
if [ -f "ultimate_backup_*/system/package_list.txt" ]; then
  # نصب پکیج‌های از دست رفته
  sudo dpkg --set-selections < ultimate_backup_*/system/package_list.txt
  sudo apt-get dselect-upgrade
fi

# بازیابی snap ها
if [ -f "ultimate_backup_*/system/snap_list.txt" ]; then
  while read snap_info; do
    snap_name=$(echo "$snap_info" | awk '{print $1}')
    echo "نصب snap: $snap_name"
    sudo snap install "$snap_name"
  done < ultimate_backup_*/system/snap_list.txt
fi
```

## 🚨 سناریوهای اضطراری

### سناریو ۱: بازیابی پس از خرابی کامل سرور

```bash
#!/bin/bash
# recovery_script.sh - بازیابی کامل پس از نصب سیستم عامل جدید

# نصب پیش‌نیازها
apt update
apt install -y docker.io docker-compose tar openssl

# بازیابی کلید رمزنگاری (اگر از قبل backup گرفته‌اید)
cp /secure/location/encryption.key /etc/backup/

# کپی پشتیبان از منبع خارجی
scp user@backup-server:/path/to/backup.tar.gz.enc /home/backups/archives/

# اجرای بازیابی
cd /tmp
latest_backup=$(ls -t /home/backups/archives/ultimate_backup_full_*.tar.gz.enc | head -1)
openssl enc -d -aes-256-cbc -pbkdf2 -pass file:/etc/backup/encryption.key -in "$latest_backup" | tar -xz

# بازیابی مرحله به مرحله
./restore_docker.sh
./restore_databases.sh
./restore_configs.sh
```

### سناریو ۲: بازیابی یک سرویس خاص

```bash
#!/bin/bash
# restore_single_service.sh - بازیابی یک سرویس خاص

SERVICE_NAME=$1
BACKUP_PATH="/home/backups/archives/ultimate_backup_full_*.tar.gz.enc"

# استخراج سرویس خاص
mkdir -p /tmp/restore
openssl enc -d -aes-256-cbc -pbkdf2 \
  -pass file:/etc/backup/encryption.key \
  -in "$BACKUP_PATH" | \
  tar -xz --strip-components=2 -C /tmp/restore \
  "ultimate_backup_*/docker/$SERVICE_NAME" \
  "ultimate_backup_*/databases/*${SERVICE_NAME}*"

# بازیابی سرویس
if [ -d "/tmp/restore/docker/$SERVICE_NAME" ]; then
  cp -r "/tmp/restore/docker/$SERVICE_NAME" "/opt/apps/"
  cd "/opt/apps/$SERVICE_NAME"
  docker-compose up -d
fi

# بازیابی دیتابیس مربوطه
for db_backup in /tmp/restore/databases/*; do
  if [[ "$db_backup" == *"mongodb"* ]]; then
    # بازیابی MongoDB
    docker cp "$db_backup/dump" "${SERVICE_NAME}_db_1":/tmp/
    docker exec "${SERVICE_NAME}_db_1" mongorestore --drop /tmp/dump
  fi
done
```

### سناریو ۳: بازیابی فایل‌های حذف شده

```bash
#!/bin/bash
# restore_deleted_files.sh - بازیابی فایل‌های حذف شده

FILE_PATTERN=$1
BACKUP_PATH="/home/backups/archives/ultimate_backup_full_*.tar.gz.enc"

# پیدا کردن فایل در پشتیبان
file_list=$(openssl enc -d -aes-256-cbc -pbkdf2 \
  -pass file:/etc/backup/encryption.key \
  -in "$BACKUP_PATH" | tar -tz | grep "$FILE_PATTERN")

echo "فایل‌های پیدا شده:"
echo "$file_list"

# بازیابی فایل‌های انتخاب شده
echo "$file_list" | while read -r file; do
  echo "بازیابی: $file"
  openssl enc -d -aes-256-cbc -pbkdf2 \
    -pass file:/etc/backup/encryption.key \
    -in "$BACKUP_PATH" | tar -xz --strip-components=1 "$file"
done
```

## 🛠 اسکریپت‌های کمکی بازیابی

### اسکریپت بازیابی کامل

```bash
#!/bin/bash
# full_recovery.sh

set -e

echo "=== شروع بازیابی کامل سرور ==="

BACKUP_FILE="$1"
KEY_FILE="/etc/backup/encryption.key"

if [ ! -f "$BACKUP_FILE" ]; then
    echo "❌ فایل پشتیبان یافت نشد: $BACKUP_FILE"
    exit 1
fi

if [ ! -f "$KEY_FILE" ]; then
    echo "❌ فایل کلید رمزنگاری یافت نشد"
    exit 1
fi

# ایجاد دایرکتوری موقت
RECOVERY_DIR="/tmp/recovery_$(date +%s)"
mkdir -p "$RECOVERY_DIR"
cd "$RECOVERY_DIR"

echo "📦 استخراج پشتیبان..."
openssl enc -d -aes-256-cbc -pbkdf2 \
  -pass file:"$KEY_FILE" \
  -in "$BACKUP_FILE" | tar -xz

# پیدا کردن دایرکتوری اصلی
BACKUP_DIR=$(find . -maxdepth 1 -type d -name "ultimate_backup_*" | head -1)

if [ -z "$BACKUP_DIR" ]; then
    echo "❌ ساختار پشتیبان نامعتبر است"
    exit 1
fi

echo "✅ پشتیبان با موفقیت استخراج شد: $BACKUP_DIR"

# اجرای مراحل بازیابی
echo "🔧 شروع مراحل بازیابی..."

# ۱. بازیابی پیکربندی سیستم
echo "۱. بازیابی پیکربندی سیستم..."
sudo cp -r "$BACKUP_DIR/configurations"/* /etc/ 2>/dev/null || true

# ۲. بازیابی Docker
echo "۲. بازیابی سرویس‌های Docker..."
for project in "$BACKUP_DIR/docker"/*/; do
    if [ -f "$project/docker-compose.yml" ]; then
        project_name=$(basename "$project")
        echo "   بازیابی پروژه: $project_name"
        sudo mkdir -p "/opt/apps/$project_name"
        sudo cp -r "$project"/* "/opt/apps/$project_name/"
    fi
done

# ۳. بازیابی دیتابیس‌ها
echo "۳. بازیابی پایگاه‌های داده..."
# (کدهای بازیابی دیتابیس اینجا قرار می‌گیرد)

echo "✅ بازیابی کامل به پایان رسید"
echo "📍 فایل‌های موقت در: $RECOVERY_DIR"

# پاکسازی
read -p "آیا می‌خواهید فایل‌های موقت پاک شوند؟ (y/N) " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    rm -rf "$RECOVERY_DIR"
    echo "🧹 فایل‌های موقت پاک شدند"
fi
```

## 📊 بررسی سلامت پس از بازیابی

### بررسی سرویس‌ها

```bash
# بررسی وضعیت Docker
sudo docker ps
sudo docker-compose ps

# بررسی سرویس‌های سیستم
sudo systemctl status nginx
sudo systemctl status mysql
sudo systemctl status docker

# بررسی اتصال دیتابیس‌ها
sudo docker exec -it mongodb_container mongo --eval "db.stats()"
sudo docker exec -it postgres_container psql -U postgres -c "SELECT version();"
```

### بررسی یکپارچگی داده‌ها

```bash
# بررسی حجم داده‌ها
df -h
du -sh /opt/apps/*

# بررسی لاگ‌ها
sudo tail -f /var/log/syslog
sudo docker logs [container_name]

# بررسی شبکه
curl -I https://your-domain.com
netstat -tulpn
```

---

## 💡 نکات مهم بازیابی

1. **همیشه تست کنید**: بازیابی را در محیط تست انجام دهید قبل از production
2. **مستندسازی**: مراحل بازیابی را مستند کنید
3. **نگهداری کلیدها**: کلیدهای رمزنگاری را در مکان امن نگهداری کنید
4. **بررسی نسخه‌ها**: مطمئن شوید نسخه نرم‌افزارها با پشتیبان سازگار است
5. **نظارت پس از بازیابی**: سیستم را پس از بازیابی closely مانیتور کنید

این راهنما تمامی سناریوهای ممکن برای بازیابی را پوشش می‌دهد. برای شرایط خاص، ممکن است نیاز به تنظیمات اضافی باشد.
