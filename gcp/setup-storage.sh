#!/bin/bash

# VEO31 Cloud Storage and IAM Setup Script
# This script sets up Cloud Storage buckets and IAM permissions for the VEO31 application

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
LOCATION="us-central1"

# Storage bucket configuration
VIDEOS_BUCKET="veo31-videos"
THUMBNAILS_BUCKET="veo31-thumbnails"
UPLOADS_BUCKET="veo31-uploads"
BACKUPS_BUCKET="veo31-backups"
LOGS_BUCKET="veo31-logs"

# Service account configuration
SERVICE_ACCOUNT_NAME="veo31-service-account"
SERVICE_ACCOUNT_EMAIL="${SERVICE_ACCOUNT_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"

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
        "storage.googleapis.com"
        "iam.googleapis.com"
        "cloudresourcemanager.googleapis.com"
        "secretmanager.googleapis.com"
    )
    
    for api in "${apis[@]}"; do
        print_status "Enabling $api..."
        gcloud services enable "$api"
    done
    
    print_success "All required APIs enabled"
}

# Function to create service account
create_service_account() {
    print_status "Creating service account..."
    
    if gcloud iam service-accounts describe "$SERVICE_ACCOUNT_EMAIL" &> /dev/null; then
        print_warning "Service account already exists"
    else
        gcloud iam service-accounts create "$SERVICE_ACCOUNT_NAME" \
            --display-name="VEO31 Service Account" \
            --description="Service account for VEO31 application with storage and AI permissions"
        print_success "Service account created"
    fi
}

# Function to create storage buckets
create_storage_buckets() {
    print_status "Creating Cloud Storage buckets..."
    
    local buckets=(
        "$VIDEOS_BUCKET"
        "$THUMBNAILS_BUCKET"
        "$UPLOADS_BUCKET"
        "$BACKUPS_BUCKET"
        "$LOGS_BUCKET"
    )
    
    for bucket in "${buckets[@]}"; do
        if gsutil ls -b "gs://$bucket" &> /dev/null; then
            print_warning "Bucket gs://$bucket already exists"
        else
            print_status "Creating bucket: gs://$bucket"
            gsutil mb -l "$LOCATION" -c "STANDARD" "gs://$bucket"
            
            # Set bucket labels
            gsutil label ch -l app:veo31 -l environment:production -l bucket-type:$(echo $bucket | cut -d'-' -f2) "gs://$bucket"
            
            print_success "Bucket gs://$bucket created"
        fi
    done
}

# Function to configure bucket permissions
configure_bucket_permissions() {
    print_status "Configuring bucket permissions..."
    
    # Videos bucket - read/write for service account
    gsutil iam ch "serviceAccount:$SERVICE_ACCOUNT_EMAIL:objectAdmin" "gs://$VIDEOS_BUCKET"
    gsutil iam ch "serviceAccount:$SERVICE_ACCOUNT_EMAIL:legacyBucketReader" "gs://$VIDEOS_BUCKET"
    
    # Thumbnails bucket - read/write for service account
    gsutil iam ch "serviceAccount:$SERVICE_ACCOUNT_EMAIL:objectAdmin" "gs://$THUMBNAILS_BUCKET"
    gsutil iam ch "serviceAccount:$SERVICE_ACCOUNT_EMAIL:legacyBucketReader" "gs://$THUMBNAILS_BUCKET"
    
    # Uploads bucket - read/write for service account
    gsutil iam ch "serviceAccount:$SERVICE_ACCOUNT_EMAIL:objectAdmin" "gs://$UPLOADS_BUCKET"
    gsutil iam ch "serviceAccount:$SERVICE_ACCOUNT_EMAIL:legacyBucketReader" "gs://$UPLOADS_BUCKET"
    
    # Backups bucket - read/write for service account
    gsutil iam ch "serviceAccount:$SERVICE_ACCOUNT_EMAIL:objectAdmin" "gs://$BACKUPS_BUCKET"
    gsutil iam ch "serviceAccount:$SERVICE_ACCOUNT_EMAIL:legacyBucketReader" "gs://$BACKUPS_BUCKET"
    
    # Logs bucket - write for service account
    gsutil iam ch "serviceAccount:$SERVICE_ACCOUNT_EMAIL:objectCreator" "gs://$LOGS_BUCKET"
    gsutil iam ch "serviceAccount:$SERVICE_ACCOUNT_EMAIL:legacyBucketReader" "gs://$LOGS_BUCKET"
    
    print_success "Bucket permissions configured"
}

# Function to set up bucket lifecycle policies
setup_lifecycle_policies() {
    print_status "Setting up bucket lifecycle policies..."
    
    # Videos bucket lifecycle policy
    cat > videos-lifecycle.json << EOF
{
  "rule": [
    {
      "action": {
        "type": "SetStorageClass",
        "storageClass": "NEARLINE"
      },
      "condition": {
        "age": 30,
        "matchesStorageClass": ["STANDARD"]
      }
    },
    {
      "action": {
        "type": "SetStorageClass",
        "storageClass": "COLDLINE"
      },
      "condition": {
        "age": 90,
        "matchesStorageClass": ["NEARLINE"]
      }
    },
    {
      "action": {
        "type": "Delete"
      },
      "condition": {
        "age": 365,
        "matchesStorageClass": ["COLDLINE"]
      }
    }
  ]
}
EOF
    
    gsutil lifecycle set videos-lifecycle.json "gs://$VIDEOS_BUCKET"
    rm videos-lifecycle.json
    
    # Thumbnails bucket lifecycle policy
    cat > thumbnails-lifecycle.json << EOF
{
  "rule": [
    {
      "action": {
        "type": "SetStorageClass",
        "storageClass": "NEARLINE"
      },
      "condition": {
        "age": 7,
        "matchesStorageClass": ["STANDARD"]
      }
    },
    {
      "action": {
        "type": "Delete"
      },
      "condition": {
        "age": 90,
        "matchesStorageClass": ["NEARLINE"]
      }
    }
  ]
}
EOF
    
    gsutil lifecycle set thumbnails-lifecycle.json "gs://$THUMBNAILS_BUCKET"
    rm thumbnails-lifecycle.json
    
    # Logs bucket lifecycle policy
    cat > logs-lifecycle.json << EOF
{
  "rule": [
    {
      "action": {
        "type": "SetStorageClass",
        "storageClass": "NEARLINE"
      },
      "condition": {
        "age": 1,
        "matchesStorageClass": ["STANDARD"]
      }
    },
    {
      "action": {
        "type": "SetStorageClass",
        "storageClass": "COLDLINE"
      },
      "condition": {
        "age": 30,
        "matchesStorageClass": ["NEARLINE"]
      }
    },
    {
      "action": {
        "type": "Delete"
      },
      "condition": {
        "age": 90,
        "matchesStorageClass": ["COLDLINE"]
      }
    }
  ]
}
EOF
    
    gsutil lifecycle set logs-lifecycle.json "gs://$LOGS_BUCKET"
    rm logs-lifecycle.json
    
    print_success "Lifecycle policies configured"
}

# Function to set up CORS policies
setup_cors_policies() {
    print_status "Setting up CORS policies..."
    
    # CORS configuration for uploads bucket
    cat > cors-config.json << EOF
[
  {
    "origin": ["https://veo31-frontend-*.a.run.app", "https://veo31.com", "https://www.veo31.com"],
    "method": ["GET", "POST", "PUT", "DELETE", "HEAD"],
    "responseHeader": ["Content-Type", "Access-Control-Allow-Origin"],
    "maxAgeSeconds": 3600
  }
]
EOF
    
    gsutil cors set cors-config.json "gs://$UPLOADS_BUCKET"
    gsutil cors set cors-config.json "gs://$VIDEOS_BUCKET"
    gsutil cors set cors-config.json "gs://$THUMBNAILS_BUCKET"
    
    rm cors-config.json
    
    print_success "CORS policies configured"
}

# Function to create bucket folders
create_bucket_folders() {
    print_status "Creating bucket folder structure..."
    
    # Create folder structure in videos bucket
    echo "" | gsutil cp - "gs://$VIDEOS_BUCKET/processed/"
    echo "" | gsutil cp - "gs://$VIDEOS_BUCKET/raw/"
    echo "" | gsutil cp - "gs://$VIDEOS_BUCKET/exports/"
    
    # Create folder structure in uploads bucket
    echo "" | gsutil cp - "gs://$UPLOADS_BUCKET/images/"
    echo "" | gsutil cp - "gs://$UPLOADS_BUCKET/audio/"
    echo "" | gsutil cp - "gs://$UPLOADS_BUCKET/documents/"
    
    # Create folder structure in backups bucket
    echo "" | gsutil cp - "gs://$BACKUPS_BUCKET/database/"
    echo "" | gsutil cp - "gs://$BACKUPS_BUCKET/config/"
    echo "" | gsutil cp - "gs://$BACKUPS_BUCKET/logs/"
    
    # Create folder structure in logs bucket
    echo "" | gsutil cp - "gs://$LOGS_BUCKET/application/"
    echo "" | gsutil cp - "gs://$LOGS_BUCKET/access/"
    echo "" | gsutil cp - "gs://$LOGS_BUCKET/error/"
    
    print_success "Bucket folder structure created"
}

# Function to set up IAM roles
setup_iam_roles() {
    print_status "Setting up IAM roles..."
    
    # Grant necessary roles to service account
    local roles=(
        "roles/storage.objectAdmin"
        "roles/storage.objectViewer"
        "roles/storage.objectCreator"
        "roles/storage.legacyBucketReader"
        "roles/cloudsql.client"
        "roles/secretmanager.secretAccessor"
        "roles/monitoring.metricWriter"
        "roles/logging.logWriter"
        "roles/aiplatform.user"
        "roles/cloudbuild.builds.builder"
    )
    
    for role in "${roles[@]}"; do
        print_status "Granting role: $role"
        gcloud projects add-iam-policy-binding "$PROJECT_ID" \
            --member="serviceAccount:$SERVICE_ACCOUNT_EMAIL" \
            --role="$role"
    done
    
    print_success "IAM roles configured"
}

# Function to create custom IAM roles
create_custom_iam_roles() {
    print_status "Creating custom IAM roles..."
    
    # VEO31 Video Manager role
    cat > veo31-video-manager.yaml << EOF
title: "VEO31 Video Manager"
description: "Custom role for VEO31 video management operations"
stage: "GA"
includedPermissions:
- storage.objects.create
- storage.objects.delete
- storage.objects.get
- storage.objects.list
- storage.objects.update
- storage.buckets.get
- storage.buckets.list
- aiplatform.endpoints.predict
- aiplatform.models.predict
- secretmanager.versions.access
EOF
    
    gcloud iam roles create veo31VideoManager \
        --project="$PROJECT_ID" \
        --file=veo31-video-manager.yaml
    
    rm veo31-video-manager.yaml
    
    # Grant custom role to service account
    gcloud projects add-iam-policy-binding "$PROJECT_ID" \
        --member="serviceAccount:$SERVICE_ACCOUNT_EMAIL" \
        --role="projects/$PROJECT_ID/roles/veo31VideoManager"
    
    print_success "Custom IAM roles created"
}

# Function to set up bucket notifications
setup_bucket_notifications() {
    print_status "Setting up bucket notifications..."
    
    # Create Pub/Sub topic for bucket notifications
    gcloud pubsub topics create veo31-bucket-notifications || true
    
    # Create notification configuration for uploads bucket
    gsutil notification create -t veo31-bucket-notifications \
        -f json \
        -e OBJECT_FINALIZE \
        "gs://$UPLOADS_BUCKET"
    
    # Create notification configuration for videos bucket
    gsutil notification create -t veo31-bucket-notifications \
        -f json \
        -e OBJECT_FINALIZE \
        "gs://$VIDEOS_BUCKET"
    
    print_success "Bucket notifications configured"
}

# Function to create service account key
create_service_account_key() {
    print_status "Creating service account key..."
    
    local key_file="veo31-service-account-key.json"
    
    if [ -f "$key_file" ]; then
        print_warning "Service account key file already exists"
    else
        gcloud iam service-accounts keys create "$key_file" \
            --iam-account="$SERVICE_ACCOUNT_EMAIL"
        
        print_success "Service account key created: $key_file"
        print_warning "Keep this key file secure and do not commit it to version control"
    fi
}

# Function to test bucket access
test_bucket_access() {
    print_status "Testing bucket access..."
    
    # Test write access
    echo "test file" | gsutil cp - "gs://$UPLOADS_BUCKET/test-access.txt"
    
    # Test read access
    gsutil cat "gs://$UPLOADS_BUCKET/test-access.txt"
    
    # Clean up test file
    gsutil rm "gs://$UPLOADS_BUCKET/test-access.txt"
    
    print_success "Bucket access test completed"
}

# Function to display storage information
show_storage_info() {
    print_success "Cloud Storage setup completed successfully!"
    echo
    echo "=== VEO31 Cloud Storage Information ==="
    echo "Project ID: $PROJECT_ID"
    echo "Location: $LOCATION"
    echo
    echo "Storage Buckets:"
    echo "- Videos: gs://$VIDEOS_BUCKET"
    echo "- Thumbnails: gs://$THUMBNAILS_BUCKET"
    echo "- Uploads: gs://$UPLOADS_BUCKET"
    echo "- Backups: gs://$BACKUPS_BUCKET"
    echo "- Logs: gs://$LOGS_BUCKET"
    echo
    echo "Service Account:"
    echo "- Email: $SERVICE_ACCOUNT_EMAIL"
    echo "- Key File: veo31-service-account-key.json"
    echo
    echo "Next steps:"
    echo "1. Update your application configuration with bucket names"
    echo "2. Test file uploads and downloads"
    echo "3. Set up monitoring for storage usage"
    echo "4. Configure backup policies"
    echo "5. Set up cost alerts"
}

# Function to clean up storage resources
cleanup() {
    print_warning "This will delete all VEO31 storage buckets. Are you sure? (y/N)"
    read -r confirm
    if [[ $confirm == [yY] ]]; then
        print_status "Cleaning up storage resources..."
        
        # Delete buckets
        local buckets=(
            "$VIDEOS_BUCKET"
            "$THUMBNAILS_BUCKET"
            "$UPLOADS_BUCKET"
            "$BACKUPS_BUCKET"
            "$LOGS_BUCKET"
        )
        
        for bucket in "${buckets[@]}"; do
            gsutil rm -r "gs://$bucket"
        done
        
        # Delete service account
        gcloud iam service-accounts delete "$SERVICE_ACCOUNT_EMAIL" --quiet
        
        # Delete service account key file
        rm -f veo31-service-account-key.json
        
        # Delete Pub/Sub topic
        gcloud pubsub topics delete veo31-bucket-notifications --quiet
        
        print_success "Storage cleanup completed"
    fi
}

# Main setup function
setup_storage() {
    print_status "Starting VEO31 Cloud Storage setup..."
    
    check_gcloud
    set_project
    enable_apis
    create_service_account
    create_storage_buckets
    configure_bucket_permissions
    setup_lifecycle_policies
    setup_cors_policies
    create_bucket_folders
    setup_iam_roles
    create_custom_iam_roles
    setup_bucket_notifications
    create_service_account_key
    test_bucket_access
    show_storage_info
    
    print_success "VEO31 Cloud Storage setup completed successfully!"
}

# Help function
show_help() {
    echo "VEO31 Cloud Storage and IAM Setup Script"
    echo
    echo "Usage: $0 [COMMAND]"
    echo
    echo "Commands:"
    echo "  setup      Set up Cloud Storage buckets and IAM"
    echo "  test       Test bucket access"
    echo "  cleanup    Remove all storage resources"
    echo "  help       Show this help message"
    echo
    echo "Environment Variables:"
    echo "  PROJECT_ID    Google Cloud Project ID"
    echo "  REGION        Deployment region (default: us-central1)"
    echo "  LOCATION      Storage location (default: us-central1)"
    echo
    echo "Examples:"
    echo "  PROJECT_ID=my-project $0 setup"
    echo "  $0 test"
    echo "  $0 cleanup"
}

# Main script logic
case "${1:-setup}" in
    setup)
        setup_storage
        ;;
    test)
        check_gcloud
        set_project
        test_bucket_access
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
