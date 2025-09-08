#!/bin/bash

# VEO31 Google Cloud Platform Deployment Script
# This script deploys the VEO31 application to Google Cloud Platform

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
SERVICE_NAME="veo31"
FRONTEND_SERVICE="veo31-frontend"
BACKEND_SERVICE="veo31-backend"
WORKER_SERVICE="veo31-worker"
SCHEDULER_SERVICE="veo31-scheduler"

# Database configuration
DB_INSTANCE_NAME="veo31-db"
DB_NAME="veo31_videos"
DB_USER="veo31_user"
DB_PASSWORD=""

# Storage configuration
BUCKET_NAME="veo31-videos"
BUCKET_LOCATION="us-central1"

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
        "cloudbuild.googleapis.com"
        "run.googleapis.com"
        "sqladmin.googleapis.com"
        "storage.googleapis.com"
        "iam.googleapis.com"
        "monitoring.googleapis.com"
        "logging.googleapis.com"
        "secretmanager.googleapis.com"
        "artifactregistry.googleapis.com"
        "cloudresourcemanager.googleapis.com"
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
            --description="Service account for VEO31 application"
        print_success "Service account created"
    fi
    
    # Grant necessary roles
    local roles=(
        "roles/cloudsql.client"
        "roles/storage.objectAdmin"
        "roles/secretmanager.secretAccessor"
        "roles/monitoring.metricWriter"
        "roles/logging.logWriter"
        "roles/aiplatform.user"
    )
    
    for role in "${roles[@]}"; do
        print_status "Granting role: $role"
        gcloud projects add-iam-policy-binding "$PROJECT_ID" \
            --member="serviceAccount:$SERVICE_ACCOUNT_EMAIL" \
            --role="$role"
    done
    
    print_success "Service account configured with necessary roles"
}

# Function to create Cloud SQL instance
create_cloud_sql() {
    print_status "Creating Cloud SQL instance..."
    
    if gcloud sql instances describe "$DB_INSTANCE_NAME" &> /dev/null; then
        print_warning "Cloud SQL instance already exists"
    else
        gcloud sql instances create "$DB_INSTANCE_NAME" \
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
            --labels=app=veo31,environment=production
        
        print_success "Cloud SQL instance created"
    fi
    
    # Create database
    print_status "Creating database..."
    gcloud sql databases create "$DB_NAME" --instance="$DB_INSTANCE_NAME" || true
    
    # Create user
    if [ -z "$DB_PASSWORD" ]; then
        print_status "Please enter a password for the database user:"
        read -s DB_PASSWORD
    fi
    
    print_status "Creating database user..."
    gcloud sql users create "$DB_USER" \
        --instance="$DB_INSTANCE_NAME" \
        --password="$DB_PASSWORD" || true
    
    print_success "Database and user created"
}

# Function to create Cloud Storage bucket
create_storage_bucket() {
    print_status "Creating Cloud Storage bucket..."
    
    if gsutil ls -b "gs://$BUCKET_NAME" &> /dev/null; then
        print_warning "Storage bucket already exists"
    else
        gsutil mb -l "$BUCKET_LOCATION" "gs://$BUCKET_NAME"
        print_success "Storage bucket created"
    fi
    
    # Set bucket permissions
    print_status "Setting bucket permissions..."
    gsutil iam ch "serviceAccount:$SERVICE_ACCOUNT_EMAIL:objectAdmin" "gs://$BUCKET_NAME"
    
    print_success "Storage bucket configured"
}

# Function to create secrets in Secret Manager
create_secrets() {
    print_status "Creating secrets in Secret Manager..."
    
    local secrets=(
        "veo3-api-key"
        "jwt-secret"
        "django-secret-key"
        "youtube-api-key"
        "instagram-access-token"
        "tiktok-access-token"
        "email-host-password"
    )
    
    for secret in "${secrets[@]}"; do
        if gcloud secrets describe "$secret" &> /dev/null; then
            print_warning "Secret $secret already exists"
        else
            print_status "Creating secret: $secret"
            echo "placeholder" | gcloud secrets create "$secret" --data-file=-
            print_success "Secret $secret created (please update with actual value)"
        fi
    done
    
    # Grant access to service account
    for secret in "${secrets[@]}"; do
        gcloud secrets add-iam-policy-binding "$secret" \
            --member="serviceAccount:$SERVICE_ACCOUNT_EMAIL" \
            --role="roles/secretmanager.secretAccessor"
    done
    
    print_success "Secrets created and configured"
}

# Function to build and push Docker images
build_and_push_images() {
    print_status "Building and pushing Docker images..."
    
    # Create Artifact Registry repository
    if ! gcloud artifacts repositories describe veo31 --location="$REGION" &> /dev/null; then
        print_status "Creating Artifact Registry repository..."
        gcloud artifacts repositories create veo31 \
            --repository-format=docker \
            --location="$REGION" \
            --description="VEO31 Docker images"
    fi
    
    # Configure Docker authentication
    gcloud auth configure-docker "$REGION-docker.pkg.dev"
    
    # Build and push frontend image
    print_status "Building frontend image..."
    docker build -f Dockerfile.frontend -t "$REGION-docker.pkg.dev/$PROJECT_ID/veo31/frontend:latest" .
    docker push "$REGION-docker.pkg.dev/$PROJECT_ID/veo31/frontend:latest"
    
    # Build and push backend image
    print_status "Building backend image..."
    docker build -f django_project/Dockerfile.backend -t "$REGION-docker.pkg.dev/$PROJECT_ID/veo31/backend:latest" ./django_project
    docker push "$REGION-docker.pkg.dev/$PROJECT_ID/veo31/backend:latest"
    
    print_success "Docker images built and pushed"
}

# Function to deploy to Cloud Run
deploy_to_cloud_run() {
    print_status "Deploying to Cloud Run..."
    
    # Deploy frontend
    print_status "Deploying frontend service..."
    gcloud run deploy "$FRONTEND_SERVICE" \
        --image="$REGION-docker.pkg.dev/$PROJECT_ID/veo31/frontend:latest" \
        --platform=managed \
        --region="$REGION" \
        --allow-unauthenticated \
        --port=3000 \
        --memory=512Mi \
        --cpu=1 \
        --max-instances=10 \
        --min-instances=0 \
        --service-account="$SERVICE_ACCOUNT_EMAIL" \
        --set-env-vars="NODE_ENV=production,PORT=3000" \
        --set-secrets="VEO3_API_KEY=veo3-api-key:latest,JWT_SECRET=jwt-secret:latest" \
        --set-cloudsql-instances="$PROJECT_ID:$REGION:$DB_INSTANCE_NAME" \
        --labels=app=veo31,service=frontend
    
    # Deploy backend
    print_status "Deploying backend service..."
    gcloud run deploy "$BACKEND_SERVICE" \
        --image="$REGION-docker.pkg.dev/$PROJECT_ID/veo31/backend:latest" \
        --platform=managed \
        --region="$REGION" \
        --no-allow-unauthenticated \
        --port=8000 \
        --memory=1Gi \
        --cpu=1 \
        --max-instances=5 \
        --min-instances=1 \
        --service-account="$SERVICE_ACCOUNT_EMAIL" \
        --set-env-vars="DEBUG=False,DJANGO_SETTINGS_MODULE=veo31.settings" \
        --set-secrets="DJANGO_SECRET_KEY=django-secret-key:latest,VEO3_API_KEY=veo3-api-key:latest" \
        --set-cloudsql-instances="$PROJECT_ID:$REGION:$DB_INSTANCE_NAME" \
        --labels=app=veo31,service=backend
    
    # Deploy worker
    print_status "Deploying worker service..."
    gcloud run deploy "$WORKER_SERVICE" \
        --image="$REGION-docker.pkg.dev/$PROJECT_ID/veo31/backend:latest" \
        --platform=managed \
        --region="$REGION" \
        --no-allow-unauthenticated \
        --command="celery" \
        --args="-A,veo31,worker,-l,info" \
        --memory=1Gi \
        --cpu=1 \
        --max-instances=3 \
        --min-instances=0 \
        --service-account="$SERVICE_ACCOUNT_EMAIL" \
        --set-env-vars="DEBUG=False" \
        --set-secrets="DJANGO_SECRET_KEY=django-secret-key:latest,VEO3_API_KEY=veo3-api-key:latest" \
        --set-cloudsql-instances="$PROJECT_ID:$REGION:$DB_INSTANCE_NAME" \
        --labels=app=veo31,service=worker
    
    # Deploy scheduler
    print_status "Deploying scheduler service..."
    gcloud run deploy "$SCHEDULER_SERVICE" \
        --image="$REGION-docker.pkg.dev/$PROJECT_ID/veo31/backend:latest" \
        --platform=managed \
        --region="$REGION" \
        --no-allow-unauthenticated \
        --command="celery" \
        --args="-A,veo31,beat,-l,info" \
        --memory=512Mi \
        --cpu=0.5 \
        --max-instances=1 \
        --min-instances=1 \
        --service-account="$SERVICE_ACCOUNT_EMAIL" \
        --set-env-vars="DEBUG=False" \
        --set-secrets="DJANGO_SECRET_KEY=django-secret-key:latest" \
        --set-cloudsql-instances="$PROJECT_ID:$REGION:$DB_INSTANCE_NAME" \
        --labels=app=veo31,service=scheduler
    
    print_success "All services deployed to Cloud Run"
}

# Function to set up load balancer
setup_load_balancer() {
    print_status "Setting up load balancer..."
    
    # Create backend services
    gcloud compute backend-services create veo31-backend \
        --global \
        --protocol=HTTP \
        --port-name=http \
        --health-checks=veo31-health-check
    
    # Create health check
    gcloud compute health-checks create http veo31-health-check \
        --port=8000 \
        --request-path=/api/health/ \
        --check-interval=30s \
        --timeout=10s \
        --unhealthy-threshold=3 \
        --healthy-threshold=2
    
    # Create URL map
    gcloud compute url-maps create veo31-url-map \
        --default-service=veo31-backend
    
    # Create HTTP proxy
    gcloud compute target-http-proxies create veo31-http-proxy \
        --url-map=veo31-url-map
    
    # Create forwarding rule
    gcloud compute forwarding-rules create veo31-forwarding-rule \
        --global \
        --target-http-proxy=veo31-http-proxy \
        --ports=80
    
    print_success "Load balancer configured"
}

# Function to set up monitoring
setup_monitoring() {
    print_status "Setting up monitoring and alerting..."
    
    # Create notification channel (email)
    print_status "Please enter an email for monitoring alerts:"
    read -r ALERT_EMAIL
    
    # Create uptime check
    gcloud monitoring uptime-checks create http \
        --display-name="VEO31 Frontend Uptime Check" \
        --hostname="$(gcloud run services describe $FRONTEND_SERVICE --region=$REGION --format='value(status.url)' | sed 's|https://||')" \
        --path="/api/health" \
        --check-interval=60s \
        --timeout=10s
    
    # Create alerting policy
    gcloud alpha monitoring policies create \
        --policy-from-file=monitoring/alert-policy.yaml \
        --notification-channels="projects/$PROJECT_ID/notificationChannels/$(gcloud monitoring channels list --filter="type:email" --format='value(name)' | head -1)"
    
    print_success "Monitoring and alerting configured"
}

# Function to run database migrations
run_migrations() {
    print_status "Running database migrations..."
    
    # Get the backend service URL
    local backend_url=$(gcloud run services describe "$BACKEND_SERVICE" --region="$REGION" --format='value(status.url)')
    
    # Run migrations using Cloud Run Jobs
    gcloud run jobs create veo31-migrate \
        --image="$REGION-docker.pkg.dev/$PROJECT_ID/veo31/backend:latest" \
        --region="$REGION" \
        --service-account="$SERVICE_ACCOUNT_EMAIL" \
        --set-secrets="DJANGO_SECRET_KEY=django-secret-key:latest" \
        --set-cloudsql-instances="$PROJECT_ID:$REGION:$DB_INSTANCE_NAME" \
        --command="python" \
        --args="manage.py,migrate" \
        --memory=512Mi \
        --cpu=1
    
    # Execute the job
    gcloud run jobs execute veo31-migrate --region="$REGION" --wait
    
    print_success "Database migrations completed"
}

# Function to display deployment information
show_deployment_info() {
    print_success "Deployment completed successfully!"
    echo
    echo "=== VEO31 Deployment Information ==="
    echo "Project ID: $PROJECT_ID"
    echo "Region: $REGION"
    echo
    echo "Services:"
    echo "- Frontend: $(gcloud run services describe $FRONTEND_SERVICE --region=$REGION --format='value(status.url)')"
    echo "- Backend: $(gcloud run services describe $BACKEND_SERVICE --region=$REGION --format='value(status.url)')"
    echo "- Worker: $(gcloud run services describe $WORKER_SERVICE --region=$REGION --format='value(status.url)')"
    echo "- Scheduler: $(gcloud run services describe $SCHEDULER_SERVICE --region=$REGION --format='value(status.url)')"
    echo
    echo "Database:"
    echo "- Instance: $DB_INSTANCE_NAME"
    echo "- Database: $DB_NAME"
    echo "- User: $DB_USER"
    echo
    echo "Storage:"
    echo "- Bucket: gs://$BUCKET_NAME"
    echo
    echo "Monitoring:"
    echo "- Prometheus: https://console.cloud.google.com/monitoring"
    echo "- Logs: https://console.cloud.google.com/logs"
    echo
    echo "Next steps:"
    echo "1. Update secrets in Secret Manager with actual values"
    echo "2. Configure custom domain (optional)"
    echo "3. Set up SSL certificates"
    echo "4. Configure backup policies"
    echo "5. Test the application"
}

# Function to clean up resources
cleanup() {
    print_warning "This will delete all VEO31 resources. Are you sure? (y/N)"
    read -r confirm
    if [[ $confirm == [yY] ]]; then
        print_status "Cleaning up resources..."
        
        # Delete Cloud Run services
        gcloud run services delete "$FRONTEND_SERVICE" --region="$REGION" --quiet
        gcloud run services delete "$BACKEND_SERVICE" --region="$REGION" --quiet
        gcloud run services delete "$WORKER_SERVICE" --region="$REGION" --quiet
        gcloud run services delete "$SCHEDULER_SERVICE" --region="$REGION" --quiet
        
        # Delete Cloud SQL instance
        gcloud sql instances delete "$DB_INSTANCE_NAME" --quiet
        
        # Delete storage bucket
        gsutil rm -r "gs://$BUCKET_NAME"
        
        # Delete service account
        gcloud iam service-accounts delete "$SERVICE_ACCOUNT_EMAIL" --quiet
        
        # Delete secrets
        gcloud secrets delete veo3-api-key --quiet
        gcloud secrets delete jwt-secret --quiet
        gcloud secrets delete django-secret-key --quiet
        
        print_success "Cleanup completed"
    fi
}

# Main deployment function
deploy() {
    print_status "Starting VEO31 deployment to Google Cloud Platform..."
    
    check_gcloud
    set_project
    enable_apis
    create_service_account
    create_cloud_sql
    create_storage_bucket
    create_secrets
    build_and_push_images
    deploy_to_cloud_run
    setup_load_balancer
    setup_monitoring
    run_migrations
    show_deployment_info
    
    print_success "VEO31 deployment completed successfully!"
}

# Help function
show_help() {
    echo "VEO31 Google Cloud Platform Deployment Script"
    echo
    echo "Usage: $0 [COMMAND]"
    echo
    echo "Commands:"
    echo "  deploy     Deploy the complete VEO31 application"
    echo "  cleanup    Remove all VEO31 resources"
    echo "  help       Show this help message"
    echo
    echo "Environment Variables:"
    echo "  PROJECT_ID     Google Cloud Project ID"
    echo "  REGION         Deployment region (default: us-central1)"
    echo "  DB_PASSWORD    Database password"
    echo
    echo "Examples:"
    echo "  PROJECT_ID=my-project $0 deploy"
    echo "  $0 cleanup"
}

# Main script logic
case "${1:-deploy}" in
    deploy)
        deploy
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
