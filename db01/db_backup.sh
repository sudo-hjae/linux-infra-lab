#!/bin/bash
umask 077
BACKUP_DIR=/backup/mariadb
DATE=$(date +%Y%m%d_%H%M%S)

mkdir -p $BACKUP_DIR
mysqldump --databases infradb > $BACKUP_DIR/infradb_$DATE.sql
find $BACKUP_DIR -name "*.sql" -mtime +7 -delete
echo "$(date) backup done: infradb_$DATE.sql" >> /var/log/db_backup.log
