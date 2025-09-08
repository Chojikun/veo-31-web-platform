# VEO31 Google Cloud Platform Deployment Guide

This comprehensive guide provides step-by-step instructions for deploying the VEO31 AI Video Creation Platform to Google Cloud Platform using automated scripts and manual configurations.

## 🚀 **Quick Start**

### **Prerequisites**
- Google Cloud Platform account with billing enabled
- Google Cloud SDK installed and authenticated
- Docker installed locally
- Git repository with VEO31 code

### **One-Command Deployment**
```bash
# Clone the repository
git clone <your-repo-url>
cd veo31

# Run the main deployment script
PROJECT_ID=your-project-id ./deploy-gcp.sh deploy
```

## 📋 **Deployment Architecture**

### **Services Overview**
```
┌─────────────────────────────────────────────────────────────┐
│                    VEO31 GCP Architecture                   │
├─────────────────────────────────────────────────────────────┤
│  Cloud Run Services                                        │
│  ├── Frontend (Node.js)     - Port 3000                   │
│  ├── Backend (Django)       - Port 8000                    │
│  ├── Worker (Celery)        - Background Tasks             │
│  └── Scheduler (Celery Beat) - Cron Jobs                  │
├─────────────────────────────────────────────────────────────┤
│  Databases                                                  │
│  ├── Cloud SQL PostgreSQL   - Main Database               │
│  ├── Cloud SQL MySQL        - WordPress Database          │
│  └── Redis                  - Cache & Sessions            │
├─────────────────────────────────────────────────────────────┤
│  Storage & AI                                               │
│  ├── Cloud Storage          - Video & Media Files           │
│  ├── Vertex AI              - AI Video Generation           │
│  └── VEO3 API              - Video Creation Service       │
├─────────────────────────────────────────────────────────────┤
│  CI/CD & Monitoring                                         │
│  ├── Cloud Build            - Automated Deployment          │
│  ├── Artifact Registry      - Docker Images                │
│  ├── Cloud Monitoring       - Metrics & Alerts              │
│  └── Cloud Logging          - Application Logs             │
└─────────────────────────────────────────────────────────────┘
```

## 🛠️ **Step-by-Step Deployment**

### **Step 1: Project Setup**
```bash
# Set your project ID
export PROJECT_ID="your-gcp-project-id"
export REGION="us-central1"

# Authenticate with Google Cloud
gcloud auth login
gcloud config set project $PROJECT_ID
```

### **Step 2: Database Setup**
```bash
# Run database setup script
./gcp/setup-databases.sh setup

# This will create:
# - PostgreSQL instance for main application
# - MySQL instance for WordPress
# - Database encryption keys
# - Automated backups
```

### **Step 3: Storage Setup**
```bash
# Run storage setup script
./gcp/setup-storage.sh setup

# This will create:
# - Cloud Storage buckets for videos, thumbnails, uploads
# - IAM roles and permissions
# - Lifecycle policies
# - CORS configuration
```

### **Step 4: Monitoring Setup**
```bash
# Run monitoring setup script
ALERT_EMAIL="admin@yourcompany.com" ./gcp/setup-monitoring.sh setup

# This will create:
# - Monitoring dashboards
# - Alerting policies
# - Uptime checks
# - Log-based metrics
```

### **Step 5: CI/CD Setup**
```bash
# Run CI/CD setup script
REPO_URL="https://github.com/yourusername/veo31" ./gcp/setup-cicd.sh setup

# This will create:
# - Cloud Build triggers
# - Artifact Registry repository
# - Build configurations
# - GitHub integration
```

### **Step 6: Application Deployment**
```bash
# Run main deployment script
./deploy-gcp.sh deploy

# This will:
# - Build Docker images
# - Deploy to Cloud Run
# - Configure services
# - Run database migrations
```

## 🔧 **Configuration Files**

### **Environment Variables**
Create a `.env` file with the following variables:
```env
# Google Cloud Configuration
GOOGLE_CLOUD_PROJECT_ID=your-project-id
GOOGLE_CLOUD_BUCKET_NAME=veo31-videos
GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json

# VEO3 API Configuration
VEO3_API_KEY=your_veo3_api_key
VEO3_API_URL=https://api.veo3.com/v1

# Database Configuration
POSTGRES_PASSWORD=your_postgres_password
MYSQL_PASSWORD=your_mysql_password
MYSQL_ROOT_PASSWORD=your_mysql_root_password

# Security
JWT_SECRET=your-super-secret-jwt-key
DJANGO_SECRET_KEY=your-django-secret-key

# Social Media APIs
YOUTUBE_API_KEY=your_youtube_api_key
INSTAGRAM_ACCESS_TOKEN=your_instagram_token
TIKTOK_ACCESS_TOKEN=your_tiktok_token

# Email Configuration
EMAIL_HOST_USER=your-email@gmail.com
EMAIL_HOST_PASSWORD=your-app-password
```

### **Cloud Run Configuration**
The deployment uses YAML files for Cloud Run services:
- `gcp/cloud-run/frontend.yaml` - Frontend service configuration
- `gcp/cloud-run/backend.yaml` - Backend service configuration
- `gcp/cloud-run/worker.yaml` - Celery worker configuration
- `gcp/cloud-run/scheduler.yaml` - Celery beat configuration

### **Cloud Build Configuration**
- `gcp/cloudbuild.yaml` - Production build configuration
- `gcp/cloudbuild-staging.yaml` - Staging build configuration
- `gcp/cloudbuild-test.yaml` - Testing build configuration

## 📊 **Monitoring & Observability**

### **Dashboards**
- **Application Dashboard**: Request rate, error rate, response time, instance count
- **Database Dashboard**: Connection count, query performance, storage usage
- **Storage Dashboard**: Bucket usage, file counts, access patterns

### **Alerts**
- **High Error Rate**: >5% error rate for 5 minutes
- **High Latency**: >5 second response time for 5 minutes
- **Low Availability**: <99% uptime for 5 minutes
- **Resource Usage**: High CPU/memory usage

### **Logging**
- **Application Logs**: Stored in Cloud Logging
- **Error Logs**: Stored in Cloud Storage
- **Access Logs**: Stored in BigQuery for analysis

## 🔄 **CI/CD Pipeline**

### **Build Triggers**
1. **Production**: Triggered on `main` branch
2. **Staging**: Triggered on `develop` branch
3. **Testing**: Triggered on pull requests
4. **Nightly**: Scheduled builds for testing

### **Build Process**
1. **Code Checkout**: Clone repository
2. **Dependency Installation**: Install Node.js and Python dependencies
3. **Testing**: Run unit tests and linting
4. **Security Scanning**: Run security checks
5. **Docker Build**: Build frontend and backend images
6. **Image Push**: Push to Artifact Registry
7. **Deployment**: Deploy to Cloud Run
8. **Migration**: Run database migrations
9. **Smoke Tests**: Verify deployment

## 🚨 **Troubleshooting**

### **Common Issues**

#### **1. Authentication Errors**
```bash
# Re-authenticate
gcloud auth login
gcloud auth application-default login

# Check service account permissions
gcloud projects get-iam-policy $PROJECT_ID
```

#### **2. Build Failures**
```bash
# Check build logs
gcloud builds log --stream

# Check trigger configuration
gcloud builds triggers list
```

#### **3. Deployment Issues**
```bash
# Check service status
gcloud run services list

# Check service logs
gcloud run services logs $SERVICE_NAME --region=$REGION
```

#### **4. Database Connection Issues**
```bash
# Check database status
gcloud sql instances list

# Test connection
gcloud sql connect $INSTANCE_NAME --user=$USER_NAME --database=$DATABASE_NAME
```

### **Debug Commands**
```bash
# Check all services
gcloud run services list

# Check build triggers
gcloud builds triggers list

# Check monitoring
gcloud monitoring dashboards list

# Check storage
gsutil ls -la gs://$BUCKET_NAME
```

## 🔒 **Security Best Practices**

### **IAM Roles**
- **Service Account**: Minimal required permissions
- **Cloud Build**: Deployment permissions only
- **Monitoring**: Read-only access to metrics

### **Secrets Management**
- **Secret Manager**: Store API keys and passwords
- **Encryption**: All data encrypted at rest and in transit
- **Access Control**: Role-based access control

### **Network Security**
- **VPC**: Private network for internal communication
- **Firewall**: Restrict access to necessary ports
- **SSL/TLS**: All external communication encrypted

## 💰 **Cost Optimization**

### **Resource Sizing**
- **Cloud Run**: Auto-scaling based on demand
- **Cloud SQL**: Right-sized instances
- **Storage**: Lifecycle policies for cost reduction

### **Monitoring Costs**
- **Budget Alerts**: Set up cost alerts
- **Usage Reports**: Regular cost analysis
- **Resource Optimization**: Regular review of unused resources

## 📈 **Scaling**

### **Horizontal Scaling**
- **Cloud Run**: Auto-scaling based on traffic
- **Load Balancer**: Distribute traffic across instances
- **Database**: Read replicas for read-heavy workloads

### **Vertical Scaling**
- **Memory**: Increase memory for memory-intensive tasks
- **CPU**: Increase CPU for compute-intensive tasks
- **Storage**: Increase storage as needed

## 🔄 **Updates & Maintenance**

### **Application Updates**
```bash
# Deploy new version
git push origin main

# Monitor deployment
gcloud builds log --stream

# Rollback if needed
gcloud run services update-traffic $SERVICE_NAME --to-revisions=REVISION_NAME=100
```

### **Database Maintenance**
```bash
# Create backup
gcloud sql backups create --instance=$INSTANCE_NAME

# Update database
gcloud sql instances patch $INSTANCE_NAME --database-version=POSTGRES_15

# Monitor performance
gcloud sql instances describe $INSTANCE_NAME
```

### **Security Updates**
```bash
# Update base images
docker pull node:18-alpine
docker pull python:3.11-slim

# Rebuild and deploy
gcloud builds submit --config=gcp/cloudbuild.yaml
```

## 📞 **Support & Resources**

### **Documentation**
- [Google Cloud Run Documentation](https://cloud.google.com/run/docs)
- [Cloud SQL Documentation](https://cloud.google.com/sql/docs)
- [Cloud Storage Documentation](https://cloud.google.com/storage/docs)
- [Cloud Build Documentation](https://cloud.google.com/build/docs)

### **Community**
- [Google Cloud Community](https://cloud.google.com/community)
- [Stack Overflow](https://stackoverflow.com/questions/tagged/google-cloud-platform)
- [GitHub Issues](https://github.com/your-repo/veo31/issues)

### **Professional Support**
- [Google Cloud Support](https://cloud.google.com/support)
- [Professional Services](https://cloud.google.com/professional-services)

## 🎯 **Next Steps**

1. **Custom Domain**: Set up custom domain with SSL
2. **CDN**: Implement Cloud CDN for better performance
3. **Advanced Monitoring**: Set up custom metrics and dashboards
4. **Backup Strategy**: Implement automated backup policies
5. **Disaster Recovery**: Set up cross-region replication
6. **Performance Optimization**: Implement caching strategies
7. **Security Hardening**: Regular security audits and updates

This deployment guide provides a comprehensive foundation for running the VEO31 platform on Google Cloud Platform with enterprise-grade reliability, security, and scalability.
