#!/bin/bash

# VEO31 Cloud SQL Database Setup Script
# This script sets up PostgreSQL and MySQL databases for the VEO31 application

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
PROJECT_ID=""
REGION="us-central1"
ZONE="us-central1-a"

# PostgreSQL Configuration
POSTGRES_INSTANCE_NAME="veo31-postgres"
POSTGRES_DB_NAME="veo31_videos"
POSTGRES_USER="veo31_user"
POSTGRES_PASSWORD=""

# MySQL Configuration (for WordPress)
MYSQL_INSTANCE_NAME="veo31-mysql"
MYSQL_DB_NAME="wordpress"
MYSQL_USER="wordpress_user"
MYSQL_PASSWORD=""
MYSQL_ROOT_PASSWORD=""

# Function to print colored output
print_status() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Function to check if gcloud is installed and authenticated
check_gcloud() {
    print_status "Checking Google Cloud SDK..."
    
    if ! command -v gcloud &> /dev/null; then
        print_error "Google Cloud SDK is not installed. Please install it first:"
        echo "https://cloud.google.com/sdk/docs/install"
        exit 1
    fi
    
    if ! gcloud auth list --filter=status:ACTIVE --format="value(account)" | grep -q .; then
        print_error "You are not authenticated with Google Cloud. Please run:"
        echo "gcloud auth login"
        exit 1
    fi
    
    print_success "Google Cloud SDK is installed and authenticated"
}

# Function to set project ID
set_project() {
    if [ -z "$PROJECT_ID" ]; then
        print_status "Please enter your Google Cloud Project ID:"
        read -r PROJECT_ID
    fi
    
    print_status "Setting project to: $PROJECT_ID"
    gcloud config set project "$PROJECT_ID"
    print_success "Project set to: $PROJECT_ID"
}

# Function to enable required APIs
enable_apis() {
    print_status "Enabling required Google Cloud APIs..."
    
    local apis=(
        "sqladmin.googleapis.com"
        "cloudresourcemanager.googleapis.com"
    )
    
    for api in "${apis[@]}"; do
        print_status "Enabling $api..."
        gcloud services enable "$api"
    done
    
    print_success "All required APIs enabled"
}

# Function to create PostgreSQL instance
create_postgres_instance() {
    print_status "Creating PostgreSQL Cloud SQL instance..."
    
    if gcloud sql instances describe "$POSTGRES_INSTANCE_NAME" &> /dev/null; then
        print_warning "PostgreSQL instance already exists"
    else
        gcloud sql instances create "$POSTGRES_INSTANCE_NAME" \
            --database-version=POSTGRES_15 \
            --tier=db-f1-micro \
            --region="$REGION" \
            --storage-type=SSD \
            --storage-size=10GB \
            --storage-auto-increase \
            --backup-start-time=03:00 \
            --enable-bin-log \
            --maintenance-window-day=SUN \
            --maintenance-window-hour=04 \
            --authorized-networks=0.0.0.0/0 \
            --labels=app=veo31,environment=production,database=postgresql \
            --availability-type=REGIONAL \
            --disk-encryption-key=projects/$PROJECT_ID/locations/$REGION/keyRings/veo31-keyring/cryptoKeys/veo31-db-key
        
        print_success "PostgreSQL instance created"
    fi
    
    # Create database
    print_status "Creating PostgreSQL database..."
    gcloud sql databases create "$POSTGRES_DB_NAME" --instance="$POSTGRES_INSTANCE_NAME" || true
    
    # Create user
    if [ -z "$POSTGRES_PASSWORD" ]; then
        print_status "Please enter a password for the PostgreSQL user:"
        read -s POSTGRES_PASSWORD
    fi
    
    print_status "Creating PostgreSQL user..."
    gcloud sql users create "$POSTGRES_USER" \
        --instance="$POSTGRES_INSTANCE_NAME" \
        --password="$POSTGRES_PASSWORD" || true
    
    print_success "PostgreSQL database and user created"
}

# Function to create MySQL instance
create_mysql_instance() {
    print_status "Creating MySQL Cloud SQL instance..."
    
    if gcloud sql instances describe "$MYSQL_INSTANCE_NAME" &> /dev/null; then
        print_warning "MySQL instance already exists"
    else
        gcloud sql instances create "$MYSQL_INSTANCE_NAME" \
            --database-version=MYSQL_8_0 \
            --tier=db-f1-micro \
            --region="$REGION" \
            --storage-type=SSD \
            --storage-size=10GB \
            --storage-auto-increase \
            --backup-start-time=03:00 \
            --enable-bin-log \
            --maintenance-window-day=SUN \
            --maintenance-window-hour=04 \
            --authorized-networks=0.0.0.0/0 \
            --labels=app=veo31,environment=production,database=mysql \
            --availability-type=REGIONAL \
            --disk-encryption-key=projects/$PROJECT_ID/locations/$REGION/keyRings/veo31-keyring/cryptoKeys/veo31-db-key
        
        print_success "MySQL instance created"
    fi
    
    # Create database
    print_status "Creating MySQL database..."
    gcloud sql databases create "$MYSQL_DB_NAME" --instance="$MYSQL_INSTANCE_NAME" || true
    
    # Create user
    if [ -z "$MYSQL_PASSWORD" ]; then
        print_status "Please enter a password for the MySQL user:"
        read -s MYSQL_PASSWORD
    fi
    
    if [ -z "$MYSQL_ROOT_PASSWORD" ]; then
        print_status "Please enter a password for the MySQL root user:"
        read -s MYSQL_ROOT_PASSWORD
    fi
    
    print_status "Creating MySQL user..."
    gcloud sql users create "$MYSQL_USER" \
        --instance="$MYSQL_INSTANCE_NAME" \
        --password="$MYSQL_PASSWORD" || true
    
    # Set root password
    print_status "Setting MySQL root password..."
    gcloud sql users set-password root \
        --instance="$MYSQL_INSTANCE_NAME" \
        --password="$MYSQL_ROOT_PASSWORD" || true
    
    print_success "MySQL database and user created"
}

# Function to create database encryption key
create_encryption_key() {
    print_status "Creating database encryption key..."
    
    # Create keyring
    if ! gcloud kms keyrings describe veo31-keyring --location="$REGION" &> /dev/null; then
        gcloud kms keyrings create veo31-keyring --location="$REGION"
        print_success "Keyring created"
    else
        print_warning "Keyring already exists"
    fi
    
    # Create key
    if ! gcloud kms keys describe veo31-db-key --keyring=veo31-keyring --location="$REGION" &> /dev/null; then
        gcloud kms keys create veo31-db-key \
            --keyring=veo31-keyring \
            --location="$REGION" \
            --purpose=encryption
        print_success "Encryption key created"
    else
        print_warning "Encryption key already exists"
    fi
}

# Function to run database migrations
run_migrations() {
    print_status "Running database migrations..."
    
    # Get connection details
    local postgres_ip=$(gcloud sql instances describe "$POSTGRES_INSTANCE_NAME" --format='value(ipAddresses[0].ipAddress)')
    
    print_status "PostgreSQL connection details:"
    echo "Host: $postgres_ip"
    echo "Database: $POSTGRES_DB_NAME"
    echo "User: $POSTGRES_USER"
    echo "Port: 5432"
    
    # Create migration script
    cat > migrate.sql << EOF
-- VEO31 Database Schema Migration

-- Create users table
CREATE TABLE IF NOT EXISTS users (
    id SERIAL PRIMARY KEY,
    username VARCHAR(150) UNIQUE NOT NULL,
    email VARCHAR(254) UNIQUE NOT NULL,
    first_name VARCHAR(150),
    last_name VARCHAR(150),
    is_active BOOLEAN DEFAULT TRUE,
    is_staff BOOLEAN DEFAULT FALSE,
    is_admin BOOLEAN DEFAULT FALSE,
    subscription_level VARCHAR(50) DEFAULT 'free',
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Create videos table
CREATE TABLE IF NOT EXISTS videos (
    id SERIAL PRIMARY KEY,
    user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
    title VARCHAR(255) NOT NULL,
    description TEXT,
    video_url TEXT,
    thumbnail_url TEXT,
    duration INTEGER,
    status VARCHAR(50) DEFAULT 'pending',
    veo3_request_id VARCHAR(255),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Create video_series table
CREATE TABLE IF NOT EXISTS video_series (
    id SERIAL PRIMARY KEY,
    user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
    title VARCHAR(255) NOT NULL,
    description TEXT,
    series_type VARCHAR(50) NOT NULL,
    topics TEXT[],
    duration INTEGER DEFAULT 60,
    voice VARCHAR(100),
    media_url TEXT,
    status VARCHAR(50) DEFAULT 'pending',
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Create release_schedules table
CREATE TABLE IF NOT EXISTS release_schedules (
    id SERIAL PRIMARY KEY,
    user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
    video_id INTEGER REFERENCES videos(id) ON DELETE CASCADE,
    platform VARCHAR(50) NOT NULL,
    scheduled_time TIMESTAMP WITH TIME ZONE NOT NULL,
    status VARCHAR(50) DEFAULT 'scheduled',
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Create social_connections table
CREATE TABLE IF NOT EXISTS social_connections (
    id SERIAL PRIMARY KEY,
    user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
    platform VARCHAR(50) NOT NULL,
    access_token TEXT,
    refresh_token TEXT,
    expires_at TIMESTAMP WITH TIME ZONE,
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(user_id, platform)
);

-- Create user_settings table
CREATE TABLE IF NOT EXISTS user_settings (
    id SERIAL PRIMARY KEY,
    user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
    setting_key VARCHAR(100) NOT NULL,
    setting_value TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(user_id, setting_key)
);

-- Create indexes for better performance
CREATE INDEX IF NOT EXISTS idx_videos_user_id ON videos(user_id);
CREATE INDEX IF NOT EXISTS idx_videos_status ON videos(status);
CREATE INDEX IF NOT EXISTS idx_videos_created_at ON videos(created_at);
CREATE INDEX IF NOT EXISTS idx_video_series_user_id ON video_series(user_id);
CREATE INDEX IF NOT EXISTS idx_release_schedules_user_id ON release_schedules(user_id);
CREATE INDEX IF NOT EXISTS idx_release_schedules_scheduled_time ON release_schedules(scheduled_time);
CREATE INDEX IF NOT EXISTS idx_social_connections_user_id ON social_connections(user_id);
CREATE INDEX IF NOT EXISTS idx_user_settings_user_id ON user_settings(user_id);

-- Create updated_at trigger function
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS \$\$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
\$\$ language 'plpgsql';

-- Create triggers for updated_at
CREATE TRIGGER update_users_updated_at BEFORE UPDATE ON users FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE TRIGGER update_videos_updated_at BEFORE UPDATE ON videos FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE TRIGGER update_video_series_updated_at BEFORE UPDATE ON video_series FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE TRIGGER update_release_schedules_updated_at BEFORE UPDATE ON release_schedules FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE TRIGGER update_social_connections_updated_at BEFORE UPDATE ON social_connections FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
CREATE TRIGGER update_user_settings_updated_at BEFORE UPDATE ON user_settings FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- Insert default admin user
INSERT INTO users (username, email, first_name, last_name, is_active, is_staff, is_admin, subscription_level)
VALUES ('admin', 'admin@veo31.com', 'Admin', 'User', TRUE, TRUE, TRUE, 'premium')
ON CONFLICT (username) DO NOTHING;

-- Insert default settings
INSERT INTO user_settings (user_id, setting_key, setting_value)
SELECT id, 'default_voice', 'en-US-Standard-A'
FROM users WHERE username = 'admin'
ON CONFLICT (user_id, setting_key) DO NOTHING;

INSERT INTO user_settings (user_id, setting_key, setting_value)
SELECT id, 'default_duration', '60'
FROM users WHERE username = 'admin'
ON CONFLICT (user_id, setting_key) DO NOTHING;

COMMIT;
EOF
    
    # Run migration
    print_status "Executing migration script..."
    PGPASSWORD="$POSTGRES_PASSWORD" psql -h "$postgres_ip" -U "$POSTGRES_USER" -d "$POSTGRES_DB_NAME" -f migrate.sql
    
    # Clean up
    rm migrate.sql
    
    print_success "Database migrations completed"
}

# Function to create database backup
create_backup() {
    print_status "Creating database backup..."
    
    local backup_name="veo31-backup-$(date +%Y%m%d-%H%M%S)"
    
    gcloud sql backups create "$backup_name" \
        --instance="$POSTGRES_INSTANCE_NAME" \
        --description="VEO31 database backup"
    
    print_success "Backup created: $backup_name"
}

# Function to set up automated backups
setup_automated_backups() {
    print_status "Setting up automated backups..."
    
    # Enable automated backups
    gcloud sql instances patch "$POSTGRES_INSTANCE_NAME" \
        --backup-start-time=03:00 \
        --enable-bin-log \
        --retained-backups-count=7 \
        --retained-transaction-log-days=7
    
    print_success "Automated backups configured"
}

# Function to display database information
show_database_info() {
    print_success "Database setup completed successfully!"
    echo
    echo "=== VEO31 Database Information ==="
    echo "Project ID: $PROJECT_ID"
    echo "Region: $REGION"
    echo
    echo "PostgreSQL Instance:"
    echo "- Instance Name: $POSTGRES_INSTANCE_NAME"
    echo "- Database: $POSTGRES_DB_NAME"
    echo "- User: $POSTGRES_USER"
    echo "- Connection String: postgresql://$POSTGRES_USER:$POSTGRES_PASSWORD@$(gcloud sql instances describe $POSTGRES_INSTANCE_NAME --format='value(ipAddresses[0].ipAddress)'):5432/$POSTGRES_DB_NAME"
    echo
    echo "MySQL Instance:"
    echo "- Instance Name: $MYSQL_INSTANCE_NAME"
    echo "- Database: $MYSQL_DB_NAME"
    echo "- User: $MYSQL_USER"
    echo "- Connection String: mysql://$MYSQL_USER:$MYSQL_PASSWORD@$(gcloud sql instances describe $MYSQL_INSTANCE_NAME --format='value(ipAddresses[0].ipAddress)'):3306/$MYSQL_DB_NAME"
    echo
    echo "Next steps:"
    echo "1. Update your application configuration with the connection strings"
    echo "2. Test database connectivity"
    echo "3. Set up monitoring and alerting"
    echo "4. Configure backup retention policies"
}

# Function to clean up databases
cleanup() {
    print_warning "This will delete all VEO31 database instances. Are you sure? (y/N)"
    read -r confirm
    if [[ $confirm == [yY] ]]; then
        print_status "Cleaning up database instances..."
        
        # Delete PostgreSQL instance
        gcloud sql instances delete "$POSTGRES_INSTANCE_NAME" --quiet
        
        # Delete MySQL instance
        gcloud sql instances delete "$MYSQL_INSTANCE_NAME" --quiet
        
        # Delete encryption key
        gcloud kms keys delete veo31-db-key --keyring=veo31-keyring --location="$REGION" --quiet
        
        # Delete keyring
        gcloud kms keyrings delete veo31-keyring --location="$REGION" --quiet
        
        print_success "Database cleanup completed"
    fi
}

# Main setup function
setup_databases() {
    print_status "Starting VEO31 database setup..."
    
    check_gcloud
    set_project
    enable_apis
    create_encryption_key
    create_postgres_instance
    create_mysql_instance
    run_migrations
    setup_automated_backups
    create_backup
    show_database_info
    
    print_success "VEO31 database setup completed successfully!"
}

# Help function
show_help() {
    echo "VEO31 Cloud SQL Database Setup Script"
    echo
    echo "Usage: $0 [COMMAND]"
    echo
    echo "Commands:"
    echo "  setup      Set up PostgreSQL and MySQL databases"
    echo "  migrate    Run database migrations only"
    echo "  backup     Create a database backup"
    echo "  cleanup    Remove all database instances"
    echo "  help       Show this help message"
    echo
    echo "Environment Variables:"
    echo "  PROJECT_ID           Google Cloud Project ID"
    echo "  REGION               Deployment region (default: us-central1)"
    echo "  POSTGRES_PASSWORD    PostgreSQL user password"
    echo "  MYSQL_PASSWORD       MySQL user password"
    echo "  MYSQL_ROOT_PASSWORD  MySQL root password"
    echo
    echo "Examples:"
    echo "  PROJECT_ID=my-project $0 setup"
    echo "  $0 migrate"
    echo "  $0 cleanup"
}

# Main script logic
case "${1:-setup}" in
    setup)
        setup_databases
        ;;
    migrate)
        check_gcloud
        set_project
        run_migrations
        ;;
    backup)
        check_gcloud
        set_project
        create_backup
        ;;
    cleanup)
        cleanup
        ;;
    help|--help|-h)
        show_help
        ;;
    *)
        print_error "Unknown command: $1"
        show_help
        exit 1
        ;;
esac
