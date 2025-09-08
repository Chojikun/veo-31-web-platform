#!/bin/bash

# VEO31 CI/CD Pipeline Setup Script
# This script sets up Cloud Build triggers and CI/CD pipeline for the VEO31 application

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
REPOSITORY_NAME="veo31"
REPO_URL=""

# Build configuration
FRONTEND_SERVICE="veo31-frontend"
BACKEND_SERVICE="veo31-backend"
WORKER_SERVICE="veo31-worker"
SCHEDULER_SERVICE="veo31-scheduler"
SERVICE_ACCOUNT_EMAIL="veo31-service-account@${PROJECT_ID}.iam.gserviceaccount.com"
DB_INSTANCE_NAME="veo31-postgres"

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
        "artifactregistry.googleapis.com"
        "cloudresourcemanager.googleapis.com"
        "sourcerepo.googleapis.com"
        "cloudkms.googleapis.com"
    )
    
    for api in "${apis[@]}"; do
        print_status "Enabling $api..."
        gcloud services enable "$api"
    done
    
    print_success "All required APIs enabled"
}

# Function to create Artifact Registry repository
create_artifact_registry() {
    print_status "Creating Artifact Registry repository..."
    
    if gcloud artifacts repositories describe "$REPOSITORY_NAME" --location="$REGION" &> /dev/null; then
        print_warning "Artifact Registry repository already exists"
    else
        gcloud artifacts repositories create "$REPOSITORY_NAME" \
            --repository-format=docker \
            --location="$REGION" \
            --description="VEO31 Docker images repository"
        print_success "Artifact Registry repository created"
    fi
}

# Function to configure Docker authentication
configure_docker_auth() {
    print_status "Configuring Docker authentication..."
    
    gcloud auth configure-docker "$REGION-docker.pkg.dev"
    print_success "Docker authentication configured"
}

# Function to create Cloud Build triggers
create_build_triggers() {
    print_status "Creating Cloud Build triggers..."
    
    # Main branch trigger (production deployment)
    cat > production-trigger.yaml << EOF
name: veo31-production-trigger
description: "VEO31 Production Deployment Trigger"
github:
  owner: YOUR_GITHUB_USERNAME
  name: veo31
  push:
    branch: main
filename: gcp/cloudbuild.yaml
substitutions:
  _REGION: "$REGION"
  _REPOSITORY: "$REPOSITORY_NAME"
  _FRONTEND_SERVICE: "$FRONTEND_SERVICE"
  _BACKEND_SERVICE: "$BACKEND_SERVICE"
  _WORKER_SERVICE: "$WORKER_SERVICE"
  _SCHEDULER_SERVICE: "$SCHEDULER_SERVICE"
  _SERVICE_ACCOUNT_EMAIL: "$SERVICE_ACCOUNT_EMAIL"
  _DB_INSTANCE_NAME: "$DB_INSTANCE_NAME"
EOF
    
    gcloud builds triggers create github \
        --trigger-config=production-trigger.yaml
    
    rm production-trigger.yaml
    
    # Development branch trigger (staging deployment)
    cat > staging-trigger.yaml << EOF
name: veo31-staging-trigger
description: "VEO31 Staging Deployment Trigger"
github:
  owner: YOUR_GITHUB_USERNAME
  name: veo31
  push:
    branch: develop
filename: gcp/cloudbuild-staging.yaml
substitutions:
  _REGION: "$REGION"
  _REPOSITORY: "$REPOSITORY_NAME"
  _FRONTEND_SERVICE: "veo31-frontend-staging"
  _BACKEND_SERVICE: "veo31-backend-staging"
  _WORKER_SERVICE: "veo31-worker-staging"
  _SCHEDULER_SERVICE: "veo31-scheduler-staging"
  _SERVICE_ACCOUNT_EMAIL: "$SERVICE_ACCOUNT_EMAIL"
  _DB_INSTANCE_NAME: "veo31-postgres-staging"
EOF
    
    gcloud builds triggers create github \
        --trigger-config=staging-trigger.yaml
    
    rm staging-trigger.yaml
    
    # Pull request trigger (testing only)
    cat > pr-trigger.yaml << EOF
name: veo31-pr-trigger
description: "VEO31 Pull Request Testing Trigger"
github:
  owner: YOUR_GITHUB_USERNAME
  name: veo31
  pullRequest:
    branch: main
filename: gcp/cloudbuild-test.yaml
substitutions:
  _REGION: "$REGION"
  _REPOSITORY: "$REPOSITORY_NAME"
EOF
    
    gcloud builds triggers create github \
        --trigger-config=pr-trigger.yaml
    
    rm pr-trigger.yaml
    
    print_success "Cloud Build triggers created"
}

# Function to create staging build configuration
create_staging_build_config() {
    print_status "Creating staging build configuration..."
    
    cat > gcp/cloudbuild-staging.yaml << EOF
# Cloud Build configuration for VEO31 Staging Environment

steps:
  # Step 1: Build and test frontend
  - name: 'node:18'
    entrypoint: 'bash'
    args:
      - '-c'
      - |
        echo "Building frontend for staging..."
        npm ci
        npm run build
        npm run test
    dir: '.'

  # Step 2: Build and test backend
  - name: 'python:3.11'
    entrypoint: 'bash'
    args:
      - '-c'
      - |
        echo "Building backend for staging..."
        pip install -r requirements.txt
        python manage.py test
        python manage.py collectstatic --noinput
    dir: './django_project'

  # Step 3: Build frontend Docker image
  - name: 'gcr.io/cloud-builders/docker'
    args:
      - 'build'
      - '-f'
      - 'Dockerfile.frontend'
      - '-t'
      - '\${_REGION}-docker.pkg.dev/\${PROJECT_ID}/\${_REPOSITORY}/frontend:staging-\${SHORT_SHA}'
      - '-t'
      - '\${_REGION}-docker.pkg.dev/\${PROJECT_ID}/\${_REPOSITORY}/frontend:staging-latest'
      - '.'

  # Step 4: Build backend Docker image
  - name: 'gcr.io/cloud-builders/docker'
    args:
      - 'build'
      - '-f'
      - 'django_project/Dockerfile.backend'
      - '-t'
      - '\${_REGION}-docker.pkg.dev/\${PROJECT_ID}/\${_REPOSITORY}/backend:staging-\${SHORT_SHA}'
      - '-t'
      - '\${_REGION}-docker.pkg.dev/\${PROJECT_ID}/\${_REPOSITORY}/backend:staging-latest'
      - './django_project'

  # Step 5: Push images
  - name: 'gcr.io/cloud-builders/docker'
    args:
      - 'push'
      - '\${_REGION}-docker.pkg.dev/\${PROJECT_ID}/\${_REPOSITORY}/frontend:staging-\${SHORT_SHA}'

  - name: 'gcr.io/cloud-builders/docker'
    args:
      - 'push'
      - '\${_REGION}-docker.pkg.dev/\${PROJECT_ID}/\${_REPOSITORY}/backend:staging-\${SHORT_SHA}'

  # Step 6: Deploy to Cloud Run (Staging)
  - name: 'gcr.io/google.com/cloudsdktool/cloud-sdk'
    entrypoint: 'gcloud'
    args:
      - 'run'
      - 'deploy'
      - '\${_FRONTEND_SERVICE}'
      - '--image'
      - '\${_REGION}-docker.pkg.dev/\${PROJECT_ID}/\${_REPOSITORY}/frontend:staging-\${SHORT_SHA}'
      - '--region'
      - '\${_REGION}'
      - '--platform'
      - 'managed'
      - '--allow-unauthenticated'
      - '--port'
      - '3000'
      - '--memory'
      - '512Mi'
      - '--cpu'
      - '1'
      - '--max-instances'
      - '5'
      - '--min-instances'
      - '0'
      - '--service-account'
      - '\${_SERVICE_ACCOUNT_EMAIL}'
      - '--set-env-vars'
      - 'NODE_ENV=staging,PORT=3000'
      - '--set-secrets'
      - 'VEO3_API_KEY=veo3-api-key:latest,JWT_SECRET=jwt-secret:latest'
      - '--set-cloudsql-instances'
      - '\${PROJECT_ID}:\${_REGION}:\${_DB_INSTANCE_NAME}'
      - '--labels'
      - 'app=veo31,service=frontend,environment=staging'

substitutions:
  _REGION: 'us-central1'
  _REPOSITORY: 'veo31'
  _FRONTEND_SERVICE: 'veo31-frontend-staging'
  _BACKEND_SERVICE: 'veo31-backend-staging'
  _WORKER_SERVICE: 'veo31-worker-staging'
  _SCHEDULER_SERVICE: 'veo31-scheduler-staging'
  _SERVICE_ACCOUNT_EMAIL: 'veo31-service-account@\${PROJECT_ID}.iam.gserviceaccount.com'
  _DB_INSTANCE_NAME: 'veo31-postgres-staging'

options:
  machineType: 'E2_HIGHCPU_4'
  diskSizeGb: 50
  logging: CLOUD_LOGGING_ONLY

timeout: '600s'

tags:
  - 'veo31'
  - 'staging'
  - 'ci-cd'
EOF
    
    print_success "Staging build configuration created"
}

# Function to create test build configuration
create_test_build_config() {
    print_status "Creating test build configuration..."
    
    cat > gcp/cloudbuild-test.yaml << EOF
# Cloud Build configuration for VEO31 Testing

steps:
  # Step 1: Install dependencies
  - name: 'node:18'
    entrypoint: 'bash'
    args:
      - '-c'
      - |
        echo "Installing frontend dependencies..."
        npm ci
    dir: '.'

  - name: 'python:3.11'
    entrypoint: 'bash'
    args:
      - '-c'
      - |
        echo "Installing backend dependencies..."
        pip install -r requirements.txt
    dir: './django_project'

  # Step 2: Run linting
  - name: 'node:18'
    entrypoint: 'bash'
    args:
      - '-c'
      - |
        echo "Running frontend linting..."
        npm run lint
    dir: '.'

  - name: 'python:3.11'
    entrypoint: 'bash'
    args:
      - '-c'
      - |
        echo "Running backend linting..."
        flake8 .
        black --check .
    dir: './django_project'

  # Step 3: Run tests
  - name: 'node:18'
    entrypoint: 'bash'
    args:
      - '-c'
      - |
        echo "Running frontend tests..."
        npm run test
    dir: '.'

  - name: 'python:3.11'
    entrypoint: 'bash'
    args:
      - '-c'
      - |
        echo "Running backend tests..."
        python manage.py test
    dir: './django_project'

  # Step 4: Security scanning
  - name: 'gcr.io/google.com/cloudsdktool/cloud-sdk'
    entrypoint: 'bash'
    args:
      - '-c'
      - |
        echo "Running security scan..."
        # Install security scanning tools
        pip install safety bandit
        
        # Run safety check
        safety check -r requirements.txt
        
        # Run bandit security scan
        bandit -r django_project/ -f json -o bandit-report.json || true
        
        echo "Security scan completed"

  # Step 5: Build test images
  - name: 'gcr.io/cloud-builders/docker'
    args:
      - 'build'
      - '-f'
      - 'Dockerfile.frontend'
      - '-t'
      - '\${_REGION}-docker.pkg.dev/\${PROJECT_ID}/\${_REPOSITORY}/frontend:test-\${SHORT_SHA}'
      - '.'

  - name: 'gcr.io/cloud-builders/docker'
    args:
      - 'build'
      - '-f'
      - 'django_project/Dockerfile.backend'
      - '-t'
      - '\${_REGION}-docker.pkg.dev/\${PROJECT_ID}/\${_REPOSITORY}/backend:test-\${SHORT_SHA}'
      - './django_project'

  # Step 6: Push test images
  - name: 'gcr.io/cloud-builders/docker'
    args:
      - 'push'
      - '\${_REGION}-docker.pkg.dev/\${PROJECT_ID}/\${_REPOSITORY}/frontend:test-\${SHORT_SHA}'

  - name: 'gcr.io/cloud-builders/docker'
    args:
      - 'push'
      - '\${_REGION}-docker.pkg.dev/\${PROJECT_ID}/\${_REPOSITORY}/backend:test-\${SHORT_SHA}'

substitutions:
  _REGION: 'us-central1'
  _REPOSITORY: 'veo31'

options:
  machineType: 'E2_HIGHCPU_2'
  diskSizeGb: 20
  logging: CLOUD_LOGGING_ONLY

timeout: '300s'

tags:
  - 'veo31'
  - 'testing'
  - 'ci-cd'
EOF
    
    print_success "Test build configuration created"
}

# Function to set up GitHub integration
setup_github_integration() {
    print_status "Setting up GitHub integration..."
    
    if [ -z "$REPO_URL" ]; then
        print_status "Please enter your GitHub repository URL (e.g., https://github.com/username/veo31):"
        read -r REPO_URL
    fi
    
    # Extract repository information
    local repo_owner=$(echo "$REPO_URL" | sed 's|https://github.com/||' | cut -d'/' -f1)
    local repo_name=$(echo "$REPO_URL" | sed 's|https://github.com/||' | cut -d'/' -f2)
    
    print_status "Repository: $repo_owner/$repo_name"
    
    # Connect GitHub repository
    gcloud source repos create "$REPOSITORY_NAME" || true
    
    # Add GitHub remote
    git remote add google "https://source.developers.google.com/p/$PROJECT_ID/r/$REPOSITORY_NAME" || true
    
    print_success "GitHub integration configured"
}

# Function to create build notifications
create_build_notifications() {
    print_status "Creating build notifications..."
    
    # Create Pub/Sub topic for build notifications
    gcloud pubsub topics create cloud-builds || true
    
    # Create notification channel
    cat > build-notification-channel.json << EOF
{
  "displayName": "VEO31 Build Notifications",
  "type": "pubsub",
  "labels": {
    "topic": "projects/$PROJECT_ID/topics/cloud-builds"
  }
}
EOF
    
    gcloud alpha monitoring channels create \
        --channel-content-from-file=build-notification-channel.json
    
    rm build-notification-channel.json
    
    print_success "Build notifications configured"
}

# Function to set up build permissions
setup_build_permissions() {
    print_status "Setting up build permissions..."
    
    # Grant Cloud Build service account necessary permissions
    local build_sa="${PROJECT_ID}@cloudbuild.gserviceaccount.com"
    
    local roles=(
        "roles/run.admin"
        "roles/iam.serviceAccountUser"
        "roles/cloudsql.client"
        "roles/secretmanager.secretAccessor"
        "roles/storage.objectAdmin"
        "roles/artifactregistry.writer"
        "roles/cloudbuild.builds.builder"
    )
    
    for role in "${roles[@]}"; do
        print_status "Granting role: $role"
        gcloud projects add-iam-policy-binding "$PROJECT_ID" \
            --member="serviceAccount:$build_sa" \
            --role="$role"
    done
    
    print_success "Build permissions configured"
}

# Function to create build schedules
create_build_schedules() {
    print_status "Creating build schedules..."
    
    # Nightly build schedule
    gcloud builds triggers create github \
        --name="veo31-nightly-build" \
        --repo-name="veo31" \
        --repo-owner="YOUR_GITHUB_USERNAME" \
        --branch-pattern="main" \
        --build-config="gcp/cloudbuild.yaml" \
        --schedule="0 2 * * *" \
        --substitutions="_REGION=$REGION,_REPOSITORY=$REPOSITORY_NAME"
    
    print_success "Build schedules created"
}

# Function to display CI/CD information
show_cicd_info() {
    print_success "CI/CD pipeline setup completed successfully!"
    echo
    echo "=== VEO31 CI/CD Information ==="
    echo "Project ID: $PROJECT_ID"
    echo "Region: $REGION"
    echo "Repository: $REPOSITORY_NAME"
    echo
    echo "Build Triggers:"
    echo "- Production: Triggered on main branch"
    echo "- Staging: Triggered on develop branch"
    echo "- Testing: Triggered on pull requests"
    echo "- Nightly: Scheduled builds"
    echo
    echo "Build URLs:"
    echo "- Cloud Build Console: https://console.cloud.google.com/cloud-build"
    echo "- Artifact Registry: https://console.cloud.google.com/artifacts"
    echo
    echo "Next steps:"
    echo "1. Update GitHub repository URLs in trigger configurations"
    echo "2. Set up branch protection rules"
    echo "3. Configure build notifications"
    echo "4. Test the pipeline with a sample commit"
    echo "5. Set up deployment approvals"
}

# Function to clean up CI/CD resources
cleanup() {
    print_warning "This will delete all VEO31 CI/CD resources. Are you sure? (y/N)"
    read -r confirm
    if [[ $confirm == [yY] ]]; then
        print_status "Cleaning up CI/CD resources..."
        
        # Delete build triggers
        gcloud builds triggers list --filter="name:veo31" --format="value(name)" | xargs -I {} gcloud builds triggers delete {} --quiet
        
        # Delete Artifact Registry repository
        gcloud artifacts repositories delete "$REPOSITORY_NAME" --location="$REGION" --quiet
        
        # Delete Pub/Sub topic
        gcloud pubsub topics delete cloud-builds --quiet
        
        print_success "CI/CD cleanup completed"
    fi
}

# Main setup function
setup_cicd() {
    print_status "Starting VEO31 CI/CD pipeline setup..."
    
    check_gcloud
    set_project
    enable_apis
    create_artifact_registry
    configure_docker_auth
    create_staging_build_config
    create_test_build_config
    create_build_triggers
    setup_github_integration
    create_build_notifications
    setup_build_permissions
    create_build_schedules
    show_cicd_info
    
    print_success "VEO31 CI/CD pipeline setup completed successfully!"
}

# Help function
show_help() {
    echo "VEO31 CI/CD Pipeline Setup Script"
    echo
    echo "Usage: $0 [COMMAND]"
    echo
    echo "Commands:"
    echo "  setup      Set up CI/CD pipeline"
    echo "  cleanup    Remove all CI/CD resources"
    echo "  help       Show this help message"
    echo
    echo "Environment Variables:"
    echo "  PROJECT_ID     Google Cloud Project ID"
    echo "  REGION         Deployment region (default: us-central1)"
    echo "  REPO_URL       GitHub repository URL"
    echo
    echo "Examples:"
    echo "  PROJECT_ID=my-project REPO_URL=https://github.com/user/veo31 $0 setup"
    echo "  $0 cleanup"
}

# Main script logic
case "${1:-setup}" in
    setup)
        setup_cicd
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
