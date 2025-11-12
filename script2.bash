#!/bin/bash

echo "=== БЫСТРЫЙ АУДИТ БЕЗОПАСНОСТИ СИСТЕМЫ ==="
echo "Сбор информации: $(date)"
echo "=========================================="

SECURITY_REPORT="security_audit_$(date +%Y%m%d_%H%M%S).txt"

# Функция для проверки доступности команд
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

{
echo "ОТЧЕТ АУДИТА БЕЗОПАСНОСТИ"
echo "=========================="
echo "Время создания: $(date)"
echo "Система: $(hostname)"
echo ""

echo "=== 1. АКТИВНЫЕ СЕТЕВЫЕ СОЕДИНЕНИЯ ==="
echo "--- Открытые порты ---"
if command_exists netstat; then
    netstat -tulpn 2>/dev/null
else
    ss -tulpn
fi
echo ""
echo "--- Активные соединения ---"
if command_exists netstat; then
    netstat -anp 2>/dev/null | grep ESTABLISHED || ss -anp | grep ESTABLISHED
else
    ss -anp | grep ESTABLISHED
fi
echo ""
echo "--- Необычные сетевые службы ---"
if command_exists netstat; then
    netstat -anp 2>/dev/null | grep LISTEN | grep -v ":22\|:80\|:443\|:53" || ss -anp | grep LISTEN | grep -v ":22\|:80\|:443\|:53"
else
    ss -anp | grep LISTEN | grep -v ":22\|:80\|:443\|:53"
fi
echo ""

echo "=== 2. ПОДОЗРИТЕЛЬНЫЕ ПРОЦЕССЫ ==="
echo "--- Процессы с сетевыми соединениями ---"
ps auxf | head -1
if command_exists netstat; then
    netstat -anp 2>/dev/null | grep -v "127.0.0.1\|::1" | awk '/ESTAB/{print $7}' | cut -d/ -f1 | sort -u | while read pid; do
        ps -p $pid -o pid,user,command 2>/dev/null
    done
else
    ss -anp | grep -v "127.0.0.1\|::1" | awk '/ESTAB/{print $6}' | cut -d: -f2 | sort -u | while read pid; do
        ps -p $pid -o pid,user,command 2>/dev/null
    done
fi
echo ""
echo "--- Скрытые процессы ---"
ps aux | awk '{$1=$1};1' | grep -E "(\\[|\\])" | head -10
echo ""

echo "=== 3. ПОЛЬЗОВАТЕЛИ И ДОСТУПЫ ==="
echo "--- Текущие пользователи ---"
who -a
echo ""
echo "--- Последние логины ---"
if command_exists last; then
    last -a | head -20
else
    echo "Команда 'last' не установлена"
    find /var/log -name "*auth*" -o -name "*secure*" -o -name "*login*" 2>/dev/null | head -5
fi
echo ""
echo "--- Неудачные попытки входа ---"
if command_exists lastb; then
    lastb -a 2>/dev/null | head -20
else
    echo "Команда 'lastb' не установлена"
    grep -i "failed\|invalid" /var/log/auth.log /var/log/secure 2>/dev/null | tail -10
fi
echo ""
echo "--- Пользователи с привилегиями sudo ---"
getent group sudo | cut -d: -f4 2>/dev/null || getent group wheel | cut -d: -f4 2>/dev/null
echo ""
echo "--- Новые пользователи ---"
find /home -type d -maxdepth 1 -mtime -30 2>/dev/null
echo ""

echo "=== 4. АВТОЗАГРУЗКА И СЛУЖБЫ ==="
echo "--- Автозагрузка systemd ---"
if command_exists systemctl; then
    systemctl list-unit-files --state=enabled 2>/dev/null | grep -v "static"
else
    echo "systemctl не доступен"
    ls -la /etc/rc*.d/ /etc/init.d/ 2>/dev/null | head -10
fi
echo ""
echo "--- Службы с сетевыми портами ---"
if command_exists systemctl; then
    systemctl list-units --type=service --state=running 2>/dev/null | grep -E "(ssh|apache|nginx|mysql|postgres|ftp)"
else
    ps aux | grep -E "(ssh|apache|nginx|mysql|postgres|ftp)" | grep -v grep
fi
echo ""
echo "--- Cron задачи ---"
ls -la /etc/cron.*/* 2>/dev/null
for user in $(cut -f1 -d: /etc/passwd); do
    if command_exists crontab; then
        crontab -l -u $user 2>/dev/null | grep -v "^#"
    fi
done
echo ""

echo "=== 5. ФАЙЛЫ БЕЗОПАСНОСТИ ==="
echo "--- SUID файлы (опасные) ---"
find / -perm -4000 -type f 2>/dev/null | grep -E "(bash|sh|python|perl|ruby|php)" | head -20
echo ""
echo "--- Файлы с небезопасными правами ---"
find /home /tmp /var/tmp -type f -perm /o=w 2>/dev/null | head -10
echo ""
echo "--- Недавно измененные исполняемые файлы ---"
find /usr/bin /usr/sbin /bin /sbin -type f -mtime -7 2>/dev/null | head -10
echo ""

echo "=== 6. СИСТЕМНЫЕ ЛОГИ (ОШИБКИ И ПРЕДУПРЕЖДЕНИЯ) ==="
echo "--- Критические ошибки за последние 24 часа ---"
if command_exists journalctl; then
    journalctl -p 3 --since "24 hours ago" 2>/dev/null | head -20
else
    find /var/log -type f -name "*.log" -exec tail -100 {} \; 2>/dev/null | grep -E -i "(error|fail|critical)" | head -20
fi
echo ""
echo "--- Подозрительная активность SSH ---"
if [ -f "/var/log/auth.log" ]; then
    tail -50 /var/log/auth.log | grep -E "(Failed|Invalid|Accepted)" | tail -20
elif [ -f "/var/log/secure" ]; then
    tail -50 /var/log/secure | grep -E "(Failed|Invalid|Accepted)" | tail -20
else
    echo "Файлы логов аутентификации не найдены"
fi
echo ""

echo "=== 7. СЕТЕВАЯ БЕЗОПАСНОСТЬ ==="
echo "--- Firewall статус ---"
if command_exists iptables; then
    iptables -L -n 2>/dev/null | head -20
elif command_exists ufw; then
    ufw status 2>/dev/null
else
    echo "Фаервол не настроен или не доступен"
fi
echo ""
echo "--- ARP таблица ---"
if command_exists arp; then
    arp -a 2>/dev/null | head -10
else
    ip neigh show 2>/dev/null | head -10
fi
echo ""
echo "--- DNS запросы (активные) ---"
ss -anp | grep ":53 " | head -5
echo ""

echo "=== 8. АНТИВИРУСНАЯ ЗАЩИТА ==="
echo "--- Антивирусные службы ---"
if command_exists systemctl; then
    systemctl status clamav 2>/dev/null | head -5 || systemctl status avast 2>/dev/null | head -5 || echo "Антивирус не обнаружен"
else
    echo "systemctl не доступен для проверки антивируса"
fi
echo ""
echo "--- Процессы безопасности ---"
ps aux | grep -E "(clam|avast|avira|kaspersky|bitdefender|malware)" | grep -v grep
echo ""

echo "=== 9. ВЕБ-БРАУЗЕРЫ И ПРИЛОЖЕНИЯ ==="
echo "--- Активные браузерные процессы ---"
ps aux | grep -E "(firefox|chrome|chromium|opera|safari)" | grep -v grep
echo ""
echo "--- Сетевые соединения браузеров ---"
if command_exists netstat; then
    netstat -anp 2>/dev/null | grep -E "(firefox|chrome|chromium)" | head -10
else
    ss -anp | grep -E "(firefox|chrome|chromium)" | head -10
fi
echo ""

echo "=== 10. БЫСТРЫЕ ИНДИКАТОРЫ КОМПРОМЕТАЦИИ ==="
echo "--- Необычные родительские процессы ---"
ps aux --forest | grep -v "systemd\|sshd" | awk 'length($3)>4' | head -10
echo ""
echo "--- Скрытые файлы и директории ---"
find /home /tmp /var/tmp -name ".*" -type f 2>/dev/null | grep -v "\.bash\|\.profile\|\.ssh" | head -10
echo ""
echo "--- Файлы с двойными расширениями ---"
find /home /tmp -name "*.*.*" -type f 2>/dev/null | head -10
echo ""

echo "=== РЕКОМЕНДАЦИИ ПО БЕЗОПАСНОСТИ ==="
echo "1. Проверить незнакомые сетевые соединения"
echo "2. Исследовать подозрительные процессы" 
echo "3. Проверить автозагрузку на неизвестные службы"
echo "4. Убедиться в отсутствии неавторизованных пользователей"
echo "5. Проверить SUID файлы на уязвимости"
echo "6. Мониторить логи на предмет атак"
echo ""

echo "КРИТИЧЕСКИЕ ИНДИКАТОРЫ:"
echo "- Неизвестные процессы с сетевыми соединениями"
echo "- Неавторизованные пользователи в системе"
echo "- Необычные службы в автозагрузке"
echo "- SUID файлы с интерпретаторами"
echo "- Множественные неудачные попытки входа"

} > "$SECURITY_REPORT"

echo "АУДИТ ЗАВЕРШЕН"
echo "Отчет сохранен: $SECURITY_REPORT"
echo ""
echo "Для просмотра: cat $SECURITY_REPORT | less"
echo "Для быстрой проверки: grep -E '(ПОДОЗРИТЕЛЬНЫЕ|КРИТИЧЕСКИЕ|НЕИЗВЕСТНЫЕ)' $SECURITY_REPORT"
