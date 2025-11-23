#!/bin/bash

# =============================================================================
# Ultimate Server Backup Solution
# Version: 3.1
# Author: Mohamad Fekrat
# License: MIT
# Security Notice: 
# - No hardcoded credentials
# - Uses external configuration files
# - Encryption is optional and user-managed
# =============================================================================


set -euo pipefail
shopt -s nullglob

# =============================================================================
# CONFIGURATION - DYNAMIC AND AUTO-DISCOVERY
# =============================================================================

# Base Configuration
readonly SCRIPT_NAME="ultimate_backup"
readonly HOSTNAME=$(hostname -f)
readonly TIMESTAMP=$(date +%Y%m%d_%H%M%S)
readonly BACKUP_BASE_DIR="/home/backups"
readonly LOG_FILE="/var/log/${SCRIPT_NAME}.log"
readonly LOCK_FILE="/var/run/${SCRIPT_NAME}.lock"
readonly RETENTION_DAYS=7
readonly MAX_BACKUP_AGE_DAYS=30
readonly ENCRYPTION_KEY_FILE="/etc/backup/encryption.key"
readonly COMPRESSION_LEVEL=6

# Backup Strategies
readonly BACKUP_STRATEGY="${1:-full}"  # full, incremental, differential
readonly ENABLE_ENCRYPTION=true
readonly ENABLE_COMPRESSION=true
readonly VERIFY_BACKUP=true
readonly SEND_NOTIFICATIONS=true

# Colors for output
readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly BLUE='\033[0;34m'
readonly PURPLE='\033[0;35m'
readonly CYAN='\033[0;36m'
readonly NC='\033[0m'

# =============================================================================
# GLOBAL VARIABLES AND DATA STRUCTURES
# =============================================================================

declare -g BACKUP_DIR=""
declare -g BACKUP_NAME=""
declare -g START_TIME=""
declare -gA DOCKER_SERVICES
declare -gA DATABASE_SERVICES
declare -gA FILE_SYSTEM_TARGETS
declare -gA SYSTEM_CONFIGS
declare -gA BACKUP_METADATA
declare -gA PERFORMANCE_STATS

# Initialize metadata and statistics
BACKUP_METADATA=(
    ["start_time"]=""
    ["end_time"]=""
    ["strategy"]="$BACKUP_STRATEGY"
    ["hostname"]="$HOSTNAME"
    ["total_size"]="0"
    ["integrity_status"]="pending"
    ["encryption_status"]="disabled"
    ["backup_status"]="in_progress"
)

PERFORMANCE_STATS=(
    ["discovery_time"]="0"
    ["backup_time"]="0"
    ["verification_time"]="0"
    ["total_time"]="0"
)

# =============================================================================
# LOGGING AND NOTIFICATION SYSTEM
# =============================================================================

log_message() {
    local level="$1"
    local message="$2"
    local color="$NC"
    local log_level_num=0
    
    case "$level" in
        "ERROR") color="$RED"; log_level_num=3 ;;
        "WARNING") color="$YELLOW"; log_level_num=2 ;;
        "INFO") color="$BLUE"; log_level_num=1 ;;
        "SUCCESS") color="$GREEN"; log_level_num=1 ;;
        "DEBUG") color="$PURPLE"; log_level_num=0 ;;
    esac
    
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    local log_entry="$timestamp - $level: $message"
    
    # Console output with colors
    echo -e "${color}$log_entry${NC}"
    
    # File logging without colors
    echo "$log_entry" >> "$LOG_FILE"
    
    # System logger for important messages
    if [[ $log_level_num -ge 2 ]]; then
        logger -t "$SCRIPT_NAME" "$level: $message"
    fi
}

send_notification() {
    local subject="$1"
    local message="$2"
    
    if [[ "$SEND_NOTIFICATIONS" == "true" ]]; then
        # Desktop notification
        if command -v notify-send &> /dev/null && [[ -n "$DISPLAY" ]]; then
            notify-send "$subject" "$message" -u critical
        fi
        
        # Email notification (if configured)
        if command -v mail &> /dev/null && [[ -f "/etc/backup/email.conf" ]]; then
            echo "$message" | mail -s "$subject - $HOSTNAME" "$(cat /etc/backup/email.conf)"
        fi
        
        # Webhook notification (if configured)
        if command -v curl &> /dev/null && [[ -f "/etc/backup/webhook.conf" ]]; then
            local webhook_url
            webhook_url=$(cat "/etc/backup/webhook.conf")
            curl -X POST -H "Content-Type: application/json" \
                 -d "{\"subject\":\"$subject\", \"message\":\"$message\", \"hostname\":\"$HOSTNAME\"}" \
                 "$webhook_url" &> /dev/null || true
        fi
    fi
}

# =============================================================================
# SECURITY AND PRIVILEGE MANAGEMENT
# =============================================================================

check_privileges() {
    local required_commands=("docker" "tar")
    local missing_commands=()
    
    for cmd in "${required_commands[@]}"; do
        if ! command -v "$cmd" &> /dev/null; then
            missing_commands+=("$cmd")
        fi
    done
    
    if [[ ${#missing_commands[@]} -gt 0 ]]; then
        log_message "ERROR" "Missing required commands: ${missing_commands[*]}"
        exit 1
    fi
    
    # Check if we have sufficient privileges for system operations
    if [[ $EUID -ne 0 ]]; then
        log_message "WARNING" "Running without root privileges - some system backups may be limited"
    fi
}

setup_encryption() {
    if [[ "$ENABLE_ENCRYPTION" == "true" ]]; then
        if [[ ! -f "$ENCRYPTION_KEY_FILE" ]]; then
            log_message "INFO" "Generating new encryption key..."
            mkdir -p "$(dirname "$ENCRYPTION_KEY_FILE")"
            openssl rand -base64 32 > "$ENCRYPTION_KEY_FILE"
            chmod 600 "$ENCRYPTION_KEY_FILE"
            log_message "SUCCESS" "Encryption key generated and stored securely"
        fi
        BACKUP_METADATA["encryption_status"]="enabled"
    fi
}

acquire_lock() {
    if [[ -f "$LOCK_FILE" ]]; then
        local lock_pid
        lock_pid=$(cat "$LOCK_FILE" 2>/dev/null)
        if kill -0 "$lock_pid" 2>/dev/null; then
            log_message "ERROR" "Backup is already running (PID: $lock_pid)"
            exit 1
        else
            log_message "WARNING" "Removing stale lock file"
            rm -f "$LOCK_FILE"
        fi
    fi
    
    echo $$ > "$LOCK_FILE"
    trap 'rm -f "$LOCK_FILE"; exit' INT TERM EXIT
}

# =============================================================================
# ENVIRONMENT VALIDATION AND RESOURCE MANAGEMENT
# =============================================================================

validate_environment() {
    log_message "INFO" "Validating backup environment..."
    
    # Check disk space
    local available_space required_space
    available_space=$(df "$BACKUP_BASE_DIR" | awk 'NR==2 {print $4}')
    required_space=$((available_space / 4))  # Require 25% free space
    
    if [[ "$available_space" -lt "$required_space" ]]; then
        log_message "ERROR" "Insufficient disk space. Available: ${available_space}KB, Required: ${required_space}KB"
        exit 1
    fi
    
    # Check memory availability
    local available_memory
    available_memory=$(free -m | awk 'NR==2 {print $7}')
    if [[ "$available_memory" -lt 512 ]]; then
        log_message "WARNING" "Low memory available: ${available_memory}MB"
    fi
    
    # Create backup directory structure
    mkdir -p "$BACKUP_BASE_DIR"/{temp,archives,logs}
    chmod 700 "$BACKUP_BASE_DIR"
    
    log_message "SUCCESS" "Environment validation completed"
}

# =============================================================================
# INTELLIGENT AUTO-DISCOVERY SYSTEM
# =============================================================================

discover_docker_environment() {
    local discovery_start=$(date +%s)
    log_message "INFO" "Discovering Docker environment..."
    
    # Clear the array first
    DOCKER_SERVICES=()
    
    # Method 1: Find Docker Compose projects without subshell issues
    local dirs=("/home" "/opt" "/srv" "/var")
    
    for base_dir in "${dirs[@]}"; do
        if [[ -d "$base_dir" ]]; then
            while IFS= read -r -d '' dir; do
                for compose_file in "$dir/docker-compose.yml" "$dir/docker-compose.yaml" "$dir/docker-compose/"*.yml "$dir/docker-compose/"*.yaml; do
                    if [[ -f "$compose_file" ]]; then
                        local project_name
                        project_name=$(basename "$dir")
                        DOCKER_SERVICES["$project_name"]="$compose_file"
                        log_message "DEBUG" "Discovered Docker project: $project_name ($compose_file)"
                    fi
                done
            done < <(find "$base_dir" -maxdepth 2 -type d -print0 2>/dev/null)
        fi
    done
    
    # Method 2: Discover standalone Docker containers
    if command -v docker &> /dev/null; then
        while IFS=$'\t' read -r container_id container_image container_name; do
            if [[ -n "$container_name" && -n "$container_image" ]]; then
                DOCKER_SERVICES["standalone_$container_name"]="$container_image"
                log_message "DEBUG" "Discovered standalone container: $container_name ($container_image)"
            fi
        done < <(docker ps --format "table {{.ID}}\t{{.Image}}\t{{.Names}}" | tail -n +2)
    fi
    
    PERFORMANCE_STATS["discovery_time"]=$(( $(date +%s) - discovery_start ))
    log_message "SUCCESS" "Discovered ${#DOCKER_SERVICES[@]} Docker services"
    
    # Debug: List all discovered services
    for service in "${!DOCKER_SERVICES[@]}"; do
        log_message "DEBUG" "Service: $service -> ${DOCKER_SERVICES[$service]}"
    done
}

discover_databases() {
    log_message "INFO" "Discovering database services..."
    
    # Initialize the array
    DATABASE_SERVICES=()
    
    # Docker-based databases
    for service in "${!DOCKER_SERVICES[@]}"; do
        local image="${DOCKER_SERVICES[$service]}"
        
        # For compose files, we need to check the actual running containers
        if [[ "$image" == *.yml ]] || [[ "$image" == *.yaml ]]; then
            # This is a compose file, check the actual containers in the project
            local compose_file="$image"
            if [[ -f "$compose_file" ]] && command -v docker-compose &> /dev/null; then
                # Get services from compose file
                local compose_services
                compose_services=$(docker-compose -f "$compose_file" ps --services 2>/dev/null || true)
                
                while IFS= read -r svc; do
                    [[ -z "$svc" ]] && continue
                    
                    # Get container image for this service
                    local container_image
                    container_image=$(docker-compose -f "$compose_file" images "$svc" 2>/dev/null | awk 'NR==3 {print $2}' || true)
                    
                    case "$container_image" in
                        *mongo*|*mongodb*)
                            DATABASE_SERVICES["${service}_${svc}_mongodb"]="mongodb"
                            log_message "DEBUG" "Discovered MongoDB in service: ${service}_${svc}"
                            ;;
                        *postgres*|*postgresql*)
                            DATABASE_SERVICES["${service}_${svc}_postgresql"]="postgresql"
                            log_message "DEBUG" "Discovered PostgreSQL in service: ${service}_${svc}"
                            ;;
                        *mysql*|*mariadb*)
                            DATABASE_SERVICES["${service}_${svc}_mysql"]="mysql"
                            log_message "DEBUG" "Discovered MySQL in service: ${service}_${svc}"
                            ;;
                        *redis*)
                            DATABASE_SERVICES["${service}_${svc}_redis"]="redis"
                            log_message "DEBUG" "Discovered Redis in service: ${service}_${svc}"
                            ;;
                        *elasticsearch*)
                            DATABASE_SERVICES["${service}_${svc}_elasticsearch"]="elasticsearch"
                            log_message "DEBUG" "Discovered Elasticsearch in service: ${service}_${svc}"
                            ;;
                        *meilisearch*)
                            DATABASE_SERVICES["${service}_${svc}_meilisearch"]="meilisearch"
                            log_message "DEBUG" "Discovered Meilisearch in service: ${service}_${svc}"
                            ;;
                    esac
                done <<< "$compose_services"
            fi
        else
            # This is a standalone container image
            case "$image" in
                *mongo*|*mongodb*)
                    DATABASE_SERVICES["${service}_mongodb"]="mongodb"
                    log_message "DEBUG" "Discovered MongoDB container: $service"
                    ;;
                *postgres*|*postgresql*)
                    DATABASE_SERVICES["${service}_postgresql"]="postgresql"
                    log_message "DEBUG" "Discovered PostgreSQL container: $service"
                    ;;
                *mysql*|*mariadb*)
                    DATABASE_SERVICES["${service}_mysql"]="mysql"
                    log_message "DEBUG" "Discovered MySQL container: $service"
                    ;;
                *redis*)
                    DATABASE_SERVICES["${service}_redis"]="redis"
                    log_message "DEBUG" "Discovered Redis container: $service"
                    ;;
                *elasticsearch*)
                    DATABASE_SERVICES["${service}_elasticsearch"]="elasticsearch"
                    log_message "DEBUG" "Discovered Elasticsearch container: $service"
                    ;;
                *meilisearch*)
                    DATABASE_SERVICES["${service}_meilisearch"]="meilisearch"
                    log_message "DEBUG" "Discovered Meilisearch container: $service"
                    ;;
            esac
        fi
    done
    
    # System-level databases
    if systemctl is-active --quiet postgresql 2>/dev/null; then
        DATABASE_SERVICES["system_postgresql"]="postgresql"
        log_message "DEBUG" "Discovered system PostgreSQL"
    fi
    
    if systemctl is-active --quiet mysql 2>/dev/null; then
        DATABASE_SERVICES["system_mysql"]="mysql"
        log_message "DEBUG" "Discovered system MySQL"
    fi
    
    if systemctl is-active --quiet mongod 2>/dev/null; then
        DATABASE_SERVICES["system_mongodb"]="mongodb"
        log_message "DEBUG" "Discovered system MongoDB"
    fi
    
    # Also check running containers directly for databases
    while IFS=$'\t' read -r container_name container_image; do
        case "$container_image" in
            *mongo*|*mongodb*)
                if [[ ! " ${DATABASE_SERVICES[@]} " =~ " ${container_name}_mongodb " ]]; then
                    DATABASE_SERVICES["direct_${container_name}_mongodb"]="mongodb"
                    log_message "DEBUG" "Discovered direct MongoDB container: $container_name"
                fi
                ;;
            *postgres*|*postgresql*)
                if [[ ! " ${DATABASE_SERVICES[@]} " =~ " ${container_name}_postgresql " ]]; then
                    DATABASE_SERVICES["direct_${container_name}_postgresql"]="postgresql"
                    log_message "DEBUG" "Discovered direct PostgreSQL container: $container_name"
                fi
                ;;
            *mysql*|*mariadb*)
                if [[ ! " ${DATABASE_SERVICES[@]} " =~ " ${container_name}_mysql " ]]; then
                    DATABASE_SERVICES["direct_${container_name}_mysql"]="mysql"
                    log_message "DEBUG" "Discovered direct MySQL container: $container_name"
                fi
                ;;
            *redis*)
                if [[ ! " ${DATABASE_SERVICES[@]} " =~ " ${container_name}_redis " ]]; then
                    DATABASE_SERVICES["direct_${container_name}_redis"]="redis"
                    log_message "DEBUG" "Discovered direct Redis container: $container_name"
                fi
                ;;
        esac
    done < <(docker ps --format "table {{.Names}}\t{{.Image}}" | tail -n +2)
    
    log_message "SUCCESS" "Discovered ${#DATABASE_SERVICES[@]} database services"
    
    # Debug: List all discovered databases
    for db in "${!DATABASE_SERVICES[@]}"; do
        log_message "DEBUG" "Database: $db -> ${DATABASE_SERVICES[$db]}"
    done
}


discover_file_systems() {
    log_message "INFO" "Discovering important file systems..."
    
    # Critical system directories
    local critical_dirs=(
        "/etc"
        "/home"
        "/opt"
        "/srv"
        "/var"
        "/root"
        "/usr/local"
    )
    
    for dir in "${critical_dirs[@]}"; do
        if [[ -d "$dir" ]]; then
            FILE_SYSTEM_TARGETS["$dir"]="system"
            log_message "DEBUG" "Added system directory: $dir"
        fi
    done
    
    # Web application directories
    find /var/www /srv /home -name "public_html" -type d 2>/dev/null | while read -r web_dir; do
        if [[ -d "$web_dir" ]]; then
            local app_name
            app_name=$(basename "$web_dir")
            FILE_SYSTEM_TARGETS["$web_dir"]="webapp"
            log_message "DEBUG" "Discovered web application: $app_name ($web_dir)"
        fi
    done
    
    # Application configuration directories
    find /etc /opt /usr/local/etc -name "*.d" -type d 2>/dev/null | while read -r config_dir; do
        local app_name
        app_name=$(basename "$(dirname "$config_dir")")
        FILE_SYSTEM_TARGETS["$config_dir"]="config"
        log_message "DEBUG" "Discovered config directory: $app_name ($config_dir)"
    done
    
    log_message "SUCCESS" "Discovered ${#FILE_SYSTEM_TARGETS[@]} file system targets"
}

discover_system_configs() {
    log_message "INFO" "Discovering system configurations..."
    
    # System configuration files
    local config_files=(
        "/etc/fstab"
        "/etc/hosts"
        "/etc/hostname"
        "/etc/resolv.conf"
        "/etc/ssh/sshd_config"
        "/etc/crontab"
        "/etc/passwd"
        "/etc/group"
        "/etc/sudoers"
    )
    
    for config_file in "${config_files[@]}"; do
        if [[ -f "$config_file" ]]; then
            SYSTEM_CONFIGS["$config_file"]="system"
        fi
    done
    
    # Service configurations
    find /etc/systemd/system /lib/systemd/system -name "*.service" -type f 2>/dev/null | while read -r service_file; do
        SYSTEM_CONFIGS["$service_file"]="service"
    done
    
    # Network configurations
    find /etc/netplan /etc/network -name "*.yaml" -o -name "*.yml" -o -name "interfaces" 2>/dev/null | while read -r net_config; do
        SYSTEM_CONFIGS["$net_config"]="network"
    done
    
    log_message "SUCCESS" "Discovered ${#SYSTEM_CONFIGS[@]} system configuration files"
}

# =============================================================================
# BACKUP STRATEGY MANAGEMENT
# =============================================================================

setup_backup_structure() {
    BACKUP_NAME="${SCRIPT_NAME}_${BACKUP_STRATEGY}_${HOSTNAME}_${TIMESTAMP}"
    BACKUP_DIR="$BACKUP_BASE_DIR/temp/$BACKUP_NAME"
    
    # Create comprehensive directory structure
    local dirs=(
        "$BACKUP_DIR"
        "$BACKUP_DIR/metadata"
        "$BACKUP_DIR/system"
        "$BACKUP_DIR/docker"
        "$BACKUP_DIR/databases"
        "$BACKUP_DIR/filesystems"
        "$BACKUP_DIR/configurations"
        "$BACKUP_DIR/logs"
        "$BACKUP_DIR/verification"
    )
    
    for dir in "${dirs[@]}"; do
        mkdir -p "$dir"
    done
    
    log_message "INFO" "Backup structure created: $BACKUP_DIR"
}

create_backup_manifest() {
    local manifest_file="$BACKUP_DIR/metadata/backup_manifest.json"
    
    cat > "$manifest_file" << EOF
{
    "backup_info": {
        "name": "$BACKUP_NAME",
        "strategy": "$BACKUP_STRATEGY",
        "hostname": "$HOSTNAME",
        "timestamp": "$TIMESTAMP",
        "start_time": "${BACKUP_METADATA[start_time]}",
        "system_info": {
            "os": "$(lsb_release -d 2>/dev/null | cut -f2- || echo "Unknown")",
            "kernel": "$(uname -r)",
            "architecture": "$(uname -m)"
        }
    },
    "discovery_results": {
        "docker_services": ${#DOCKER_SERVICES[@]},
        "database_services": ${#DATABASE_SERVICES[@]},
        "file_systems": ${#FILE_SYSTEM_TARGETS[@]},
        "system_configs": ${#SYSTEM_CONFIGS[@]}
    }
}
EOF
    
    log_message "DEBUG" "Backup manifest created: $manifest_file"
}

# =============================================================================
# COMPREHENSIVE BACKUP EXECUTION
# =============================================================================

backup_docker_services() {
    local backup_start=$(date +%s)
    log_message "INFO" "Starting Docker services backup..."
    
    for service in "${!DOCKER_SERVICES[@]}"; do
        local target="${DOCKER_SERVICES[$service]}"
        
        if [[ "$target" == *.yml ]] || [[ "$target" == *.yaml ]]; then
            backup_docker_compose_project "$service" "$target"
        else
            backup_standalone_container "$service" "$target"
        fi
    done
    
    PERFORMANCE_STATS["docker_backup_time"]=$(( $(date +%s) - backup_start ))
    log_message "SUCCESS" "Docker services backup completed"
}

backup_docker_compose_project() {
    local project_name="$1"
    local compose_file="$2"
    local project_dir="$BACKUP_DIR/docker/$project_name"
    
    mkdir -p "$project_dir"
    
    log_message "INFO" "Backing up Docker Compose project: $project_name"
    
    # Backup compose files
    cp "$compose_file" "$project_dir/"
    
    # Backup environment files
    find "$(dirname "$compose_file")" -maxdepth 1 -name "*.env*" -type f | while read -r env_file; do
        cp "$env_file" "$project_dir/"
    done
    
    # Backup service configurations
    if command -v docker-compose &> /dev/null; then
        docker-compose -f "$compose_file" config > "$project_dir/docker-compose.resolved.yml" 2>/dev/null || true
    fi
    
    # Backup container data
    if command -v docker-compose &> /dev/null; then
        docker-compose -f "$compose_file" ps --services 2>/dev/null | while read -r service; do
            local container_id
            container_id=$(docker-compose -f "$compose_file" ps -q "$service" 2>/dev/null)
            
            if [[ -n "$container_id" ]]; then
                # Export container configuration
                docker inspect "$container_id" > "$project_dir/${service}_inspect.json" 2>/dev/null || true
                
                # Export container logs
                docker logs "$container_id" > "$project_dir/${service}_logs.txt" 2>&1 || true
            fi
        done
    fi
}

backup_standalone_container() {
    local container_name="$1"
    local image="$2"
    local container_dir="$BACKUP_DIR/docker/standalone_$container_name"
    
    mkdir -p "$container_dir"
    
    log_message "INFO" "Backing up standalone container: $container_name"
    
    # Get container ID
    local container_id
    container_id=$(docker ps -q --filter "name=$container_name")
    
    if [[ -n "$container_id" ]]; then
        # Export container configuration
        docker inspect "$container_id" > "$container_dir/inspect.json" 2>/dev/null || true
        
        # Export container logs
        docker logs "$container_id" > "$container_dir/logs.txt" 2>&1 || true
        
        # Export container image
        docker save "$image" > "$container_dir/image.tar" 2>/dev/null || true
    fi
}

backup_databases() {
    local backup_start=$(date +%s)
    log_message "INFO" "Starting database backups..."
    
    for db_service in "${!DATABASE_SERVICES[@]}"; do
        local db_type="${DATABASE_SERVICES[$db_service]}"
        
        case "$db_type" in
            "mongodb") backup_mongodb "$db_service" ;;
            "postgresql") backup_postgresql "$db_service" ;;
            "mysql") backup_mysql "$db_service" ;;
            "redis") backup_redis "$db_service" ;;
            "elasticsearch") backup_elasticsearch "$db_service" ;;
        esac
    done
    
    PERFORMANCE_STATS["database_backup_time"]=$(( $(date +%s) - backup_start ))
    log_message "SUCCESS" "Database backups completed"
}

backup_mongodb() {
    local service="$1"
    local backup_dir="$BACKUP_DIR/databases/mongodb_${service}"
    mkdir -p "$backup_dir"
    
    log_message "INFO" "Backing up MongoDB: $service"
    
    if [[ "$service" == system_* ]]; then
        # System-level MongoDB
        if command -v mongodump &> /dev/null; then
            mongodump --out "$backup_dir/dump" --quiet 2>/dev/null || true
        fi
    else
        # Docker-based MongoDB
        local container_name="${service#*_}"
        if docker ps --format "table {{.Names}}" | grep -q "$container_name"; then
            docker exec "$container_name" mongodump --out /tmp/mongodump --quiet 2>/dev/null || true
            docker cp "$container_name:/tmp/mongodump" "$backup_dir/" 2>/dev/null || true
            docker exec "$container_name" rm -rf /tmp/mongodump 2>/dev/null || true
        fi
    fi
}

backup_postgresql() {
    local service="$1"
    local backup_dir="$BACKUP_DIR/databases/postgresql_${service}"
    mkdir -p "$backup_dir"
    
    log_message "INFO" "Backing up PostgreSQL: $service"
    
    if [[ "$service" == system_* ]]; then
        # System-level PostgreSQL
        if command -v pg_dumpall &> /dev/null; then
            pg_dumpall -U postgres > "$backup_dir/dump.sql" 2>/dev/null || true
        fi
    else
        # Docker-based PostgreSQL
        local container_name="${service#*_}"
        if docker ps --format "table {{.Names}}" | grep -q "$container_name"; then
            docker exec "$container_name" pg_dumpall -U postgres > "$backup_dir/dump.sql" 2>/dev/null || true
        fi
    fi
}

backup_mysql() {
    local service="$1"
    local backup_dir="$BACKUP_DIR/databases/mysql_${service}"
    mkdir -p "$backup_dir"
    
    log_message "INFO" "Backing up MySQL: $service"
    
    if [[ "$service" == system_* ]]; then
        # System-level MySQL
        if command -v mysqldump &> /dev/null; then
            mysqldump --all-databases > "$backup_dir/dump.sql" 2>/dev/null || true
        fi
    else
        # Docker-based MySQL
        local container_name="${service#*_}"
        if docker ps --format "table {{.Names}}" | grep -q "$container_name"; then
            docker exec "$container_name" mysqldump --all-databases > "$backup_dir/dump.sql" 2>/dev/null || true
        fi
    fi
}

backup_redis() {
    local service="$1"
    local backup_dir="$BACKUP_DIR/databases/redis_${service}"
    mkdir -p "$backup_dir"
    
    log_message "INFO" "Backing up Redis: $service"
    
    if [[ "$service" == system_* ]]; then
        # System-level Redis
        if command -v redis-cli &> /dev/null; then
            redis-cli SAVE >/dev/null 2>&1 || true
            cp /var/lib/redis/dump.rdb "$backup_dir/" 2>/dev/null || true
        fi
    else
        # Docker-based Redis
        local container_name="${service#*_}"
        if docker ps --format "table {{.Names}}" | grep -q "$container_name"; then
            docker exec "$container_name" redis-cli SAVE >/dev/null 2>&1 || true
            docker cp "$container_name:/data/dump.rdb" "$backup_dir/" 2>/dev/null || true
        fi
    fi
}

backup_elasticsearch() {
    local service="$1"
    local backup_dir="$BACKUP_DIR/databases/elasticsearch_${service}"
    mkdir -p "$backup_dir"
    
    log_message "INFO" "Backing up Elasticsearch: $service"
    
    local container_name="${service#*_}"
    if docker ps --format "table {{.Names}}" | grep -q "$container_name"; then
        # Create snapshot repository
        docker exec "$container_name" curl -s -X PUT "http://localhost:9200/_snapshot/backup" \
            -H 'Content-Type: application/json' \
            -d '{"type": "fs", "settings": {"location": "/tmp/backup"}}' >/dev/null 2>&1 || true
        
        # Create snapshot
        docker exec "$container_name" curl -s -X PUT "http://localhost:9200/_snapshot/backup/snapshot_1?wait_for_completion=true" >/dev/null 2>&1 || true
        
        # Copy snapshot data
        docker cp "$container_name:/tmp/backup" "$backup_dir/" 2>/dev/null || true
    fi
}

backup_file_systems() {
    local backup_start=$(date +%s)
    log_message "INFO" "Starting file system backups..."
    
    for target in "${!FILE_SYSTEM_TARGETS[@]}"; do
        local type="${FILE_SYSTEM_TARGETS[$target]}"
        local safe_name
        safe_name=$(echo "$target" | tr '/' '_' | sed 's/^_//')
        local backup_path="$BACKUP_DIR/filesystems/${type}_${safe_name}"
        
        log_message "INFO" "Backing up $type: $target"
        
        if [[ -d "$target" ]]; then
            # Use rsync for efficient directory copying
            mkdir -p "$backup_path"
            rsync -a "$target/" "$backup_path/" 2>/dev/null || true
        elif [[ -f "$target" ]]; then
            mkdir -p "$(dirname "$backup_path")"
            cp "$target" "$backup_path" 2>/dev/null || true
        fi
    done
    
    PERFORMANCE_STATS["filesystem_backup_time"]=$(( $(date +%s) - backup_start ))
    log_message "SUCCESS" "File system backups completed"
}

backup_system_configurations() {
    log_message "INFO" "Backing up system configurations..."
    
    for config_file in "${!SYSTEM_CONFIGS[@]}"; do
        local type="${SYSTEM_CONFIGS[$config_file]}"
        local backup_path="$BACKUP_DIR/configurations/${type}_$(basename "$config_file")"
        
        if [[ -f "$config_file" ]]; then
            mkdir -p "$(dirname "$backup_path")"
            cp "$config_file" "$backup_path" 2>/dev/null || true
        fi
    done
    
    # Backup package lists
    if command -v dpkg &> /dev/null; then
        dpkg --get-selections > "$BACKUP_DIR/system/package_list.txt" 2>/dev/null || true
    fi
    
    if command -v snap &> /dev/null; then
        snap list > "$BACKUP_DIR/system/snap_list.txt" 2>/dev/null || true
    fi
    
    # Backup system information
    hostname > "$BACKUP_DIR/system/hostname.txt" 2>/dev/null || true
    ip addr show > "$BACKUP_DIR/system/network_config.txt" 2>/dev/null || true
    df -h > "$BACKUP_DIR/system/disk_usage.txt" 2>/dev/null || true
    
    log_message "SUCCESS" "System configurations backup completed"
}

# =============================================================================
# COMPRESSION AND ENCRYPTION
# =============================================================================

create_final_archive() {
    local archive_start=$(date +%s)
    log_message "INFO" "Creating final backup archive..."
    
    local final_archive="$BACKUP_BASE_DIR/archives/${BACKUP_NAME}.tar"
    
    # Create archive
    if tar -cf "$final_archive" -C "$BACKUP_BASE_DIR/temp" "$BACKUP_NAME" 2>/dev/null; then
        log_message "DEBUG" "Base archive created successfully"
    else
        log_message "ERROR" "Failed to create base archive"
        return 1
    fi
    
    # Compress if enabled
    if [[ "$ENABLE_COMPRESSION" == "true" ]]; then
        log_message "INFO" "Compressing final archive..."
        if command -v pigz &> /dev/null; then
            pigz -$COMPRESSION_LEVEL "$final_archive" 2>/dev/null || \
            gzip -$COMPRESSION_LEVEL "$final_archive" 2>/dev/null
        else
            gzip -$COMPRESSION_LEVEL "$final_archive" 2>/dev/null
        fi
        final_archive="${final_archive}.gz"
    fi
    
    # Encrypt if enabled
    if [[ "$ENABLE_ENCRYPTION" == "true" ]]; then
        log_message "INFO" "Encrypting final archive..."
        local encrypted_archive="${final_archive}.enc"
        if openssl enc -aes-256-cbc -salt -pbkdf2 \
            -pass file:"$ENCRYPTION_KEY_FILE" \
            -in "$final_archive" \
            -out "$encrypted_archive" 2>/dev/null; then
            rm -f "$final_archive"
            final_archive="$encrypted_archive"
        else
            log_message "ERROR" "Encryption failed, keeping unencrypted version"
        fi
    fi
    
    # Calculate size
    if [[ -f "$final_archive" ]]; then
        BACKUP_METADATA["total_size"]=$(du -h "$final_archive" | cut -f1)
    else
        BACKUP_METADATA["total_size"]="0B"
    fi
    
    PERFORMANCE_STATS["archive_time"]=$(( $(date +%s) - archive_start ))
    
    log_message "SUCCESS" "Final archive created: $final_archive (${BACKUP_METADATA[total_size]})"
    echo "$final_archive"
}

# =============================================================================
# VERIFICATION AND INTEGRITY CHECKS
# =============================================================================

verify_backup_integrity() {
    local verify_start=$(date +%s)
    
    if [[ "$VERIFY_BACKUP" != "true" ]]; then
        log_message "INFO" "Backup verification skipped"
        BACKUP_METADATA["integrity_status"]="skipped"
        return 0
    fi
    
    log_message "INFO" "Verifying backup integrity..."
    
    local final_archive="$1"
    
    if [[ ! -f "$final_archive" ]]; then
        log_message "ERROR" "Backup archive not found: $final_archive"
        BACKUP_METADATA["integrity_status"]="failed"
        return 1
    fi
    
    # Test archive integrity based on type
    if [[ "$final_archive" == *.enc ]]; then
        # Encrypted archive
        if openssl enc -d -aes-256-cbc -pbkdf2 \
            -pass file:"$ENCRYPTION_KEY_FILE" \
            -in "$final_archive" \
            -out /dev/null 2>/dev/null; then
            BACKUP_METADATA["integrity_status"]="verified"
            log_message "SUCCESS" "Encrypted backup integrity verified"
        else
            BACKUP_METADATA["integrity_status"]="failed"
            log_message "ERROR" "Encrypted backup integrity verification failed"
            return 1
        fi
    elif [[ "$final_archive" == *.gz ]]; then
        # Compressed archive
        if gzip -t "$final_archive" 2>/dev/null; then
            BACKUP_METADATA["integrity_status"]="verified"
            log_message "SUCCESS" "Compressed backup integrity verified"
        else
            BACKUP_METADATA["integrity_status"]="failed"
            log_message "ERROR" "Compressed backup integrity verification failed"
            return 1
        fi
    else
        # Plain tar archive
        if tar -tf "$final_archive" >/dev/null 2>&1; then
            BACKUP_METADATA["integrity_status"]="verified"
            log_message "SUCCESS" "Backup integrity verified successfully"
        else
            BACKUP_METADATA["integrity_status"]="failed"
            log_message "ERROR" "Backup integrity verification failed"
            return 1
        fi
    fi
    
    PERFORMANCE_STATS["verification_time"]=$(( $(date +%s) - verify_start ))
}

# =============================================================================
# CLEANUP AND RETENTION MANAGEMENT
# =============================================================================

apply_retention_policy() {
    log_message "INFO" "Applying retention policy..."
    
    # Remove old backup archives
    find "$BACKUP_BASE_DIR/archives" -name "*.tar*" -mtime +$RETENTION_DAYS -delete 2>/dev/null || true
    
    # Cleanup temporary directories older than 1 day
    find "$BACKUP_BASE_DIR/temp" -type d -mtime +1 -exec rm -rf {} + 2>/dev/null || true
    
    # Cleanup old log files
    find "$(dirname "$LOG_FILE")" -name "${SCRIPT_NAME}*.log*" -mtime +30 -delete 2>/dev/null || true
    
    log_message "SUCCESS" "Retention policy applied"
}

cleanup_backup() {
    log_message "INFO" "Performing final cleanup..."
    
    # Remove temporary backup directory
    if [[ -d "$BACKUP_DIR" ]]; then
        rm -rf "$BACKUP_DIR"
    fi
    
    # Remove lock file
    rm -f "$LOCK_FILE"
    
    log_message "DEBUG" "Cleanup completed"
}

# =============================================================================
# REPORTING AND METRICS
# =============================================================================

generate_backup_report() {
    local report_file="$BACKUP_BASE_DIR/logs/${BACKUP_NAME}_report.json"
    
    PERFORMANCE_STATS["total_time"]=$(( $(date +%s) - ${START_TIME//[!0-9]/} ))
    
    cat > "$report_file" << EOF
{
    "backup_report": {
        "metadata": {
            "name": "$BACKUP_NAME",
            "status": "${BACKUP_METADATA[backup_status]}",
            "strategy": "${BACKUP_METADATA[strategy]}",
            "hostname": "${BACKUP_METADATA[hostname]}",
            "start_time": "${BACKUP_METADATA[start_time]}",
            "end_time": "${BACKUP_METADATA[end_time]}",
            "total_size": "${BACKUP_METADATA[total_size]}",
            "integrity_status": "${BACKUP_METADATA[integrity_status]}",
            "encryption_status": "${BACKUP_METADATA[encryption_status]}"
        },
        "performance": {
            "total_duration_seconds": "${PERFORMANCE_STATS[total_time]}",
            "discovery_duration_seconds": "${PERFORMANCE_STATS[discovery_time]}",
            "backup_duration_seconds": "$(( PERFORMANCE_STATS[docker_backup_time] + PERFORMANCE_STATS[database_backup_time] + PERFORMANCE_STATS[filesystem_backup_time] ))",
            "verification_duration_seconds": "${PERFORMANCE_STATS[verification_time]}"
        },
        "summary": {
            "docker_services_backed_up": ${#DOCKER_SERVICES[@]},
            "databases_backed_up": ${#DATABASE_SERVICES[@]},
            "file_systems_backed_up": ${#FILE_SYSTEM_TARGETS[@]},
            "configurations_backed_up": ${#SYSTEM_CONFIGS[@]}
        }
    }
}
EOF
    
    log_message "INFO" "Backup report generated: $report_file"
}

# =============================================================================
# MAIN EXECUTION FLOW
# =============================================================================

main() {
    local main_start=$(date +%s)
    START_TIME=$(date -Iseconds)
    BACKUP_METADATA["start_time"]="$START_TIME"
    
    log_message "INFO" "=== Starting Ultimate Server Backup Solution ==="
    log_message "INFO" "Backup Strategy: $BACKUP_STRATEGY"
    log_message "INFO" "Hostname: $HOSTNAME"
    
    # Phase 1: Initialization
    acquire_lock
    check_privileges
    setup_encryption
    validate_environment
    
    # Phase 2: Discovery
    discover_docker_environment
    discover_databases
    discover_file_systems
    discover_system_configs
    
    # Phase 3: Backup Setup
    setup_backup_structure
    create_backup_manifest
    
    # Phase 4: Backup Execution
    backup_docker_services
    backup_databases
    backup_file_systems
    backup_system_configurations
    
    # Phase 5: Finalization
    local final_archive
    final_archive=$(create_final_archive)
    if [[ -n "$final_archive" ]]; then
        verify_backup_integrity "$final_archive"
    else
        log_message "ERROR" "Failed to create final archive"
        BACKUP_METADATA["backup_status"]="failed"
    fi
    
    # Phase 6: Cleanup and Reporting
    cleanup_backup
    apply_retention_policy
    
    # Finalize metadata
    BACKUP_METADATA["end_time"]=$(date -Iseconds)
    if [[ "${BACKUP_METADATA[backup_status]}" != "failed" ]]; then
        BACKUP_METADATA["backup_status"]="completed"
    fi
    
    generate_backup_report
    
    local total_duration=$(( $(date +%s) - main_start ))
    if [[ "${BACKUP_METADATA[backup_status]}" == "completed" ]]; then
        log_message "SUCCESS" "=== Backup Completed Successfully ==="
        log_message "INFO" "Total duration: ${total_duration} seconds"
        log_message "INFO" "Final archive: $final_archive"
        log_message "INFO" "Backup size: ${BACKUP_METADATA[total_size]}"
        
        send_notification "Backup Completed" "Backup completed successfully in ${total_duration} seconds. Size: ${BACKUP_METADATA[total_size]}"
    else
        log_message "ERROR" "=== Backup Failed ==="
        send_notification "Backup Failed" "Backup failed after ${total_duration} seconds. Check logs for details."
        exit 1
    fi
}

# Enhanced error handling
trap 'log_message "ERROR" "Backup interrupted by signal"; cleanup_backup; exit 1' INT TERM
trap 'log_message "ERROR" "Script error occurred at line $LINENO"; cleanup_backup; exit 1' ERR

# Execute main function
main "$@"