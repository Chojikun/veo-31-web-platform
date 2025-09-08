# VEO31 Docker Deployment Guide

This guide explains how to deploy the VEO31 AI Video Creation Platform using Docker containers.

## 🐳 Docker Architecture Overview

The VEO31 platform uses a microservices architecture with the following containers:

### Core Services
- **Frontend**: Node.js/Express application (Port 3000)
- **Backend**: Django REST API (Port 8000)
- **Celery Worker**: Background task processing
- **Celery Beat**: Scheduled task scheduler

### Databases
- **PostgreSQL**: Main application database (Port 5432)
- **MongoDB**: Analytics and logging (Port 27017)
- **Redis**: Caching and session storage (Port 6379)

### Additional Services
- **Nginx**: Reverse proxy and load balancer (Ports 80/443)
- **WordPress**: User authentication (Port 8080)
- **WordPress DB**: MySQL database for WordPress
- **Prometheus**: Metrics collection (Port 9090)
- **Grafana**: Monitoring dashboard (Port 3001)

## 📋 Prerequisites

### System Requirements
- Docker Engine 20.10+
- Docker Compose 2.0+
- At least 4GB RAM
- 20GB free disk space
- Internet connection for pulling images

### Required API Keys
- VEO3 API key
- Google Cloud Platform credentials
- Social media API keys (YouTube, Instagram, TikTok)

## 🚀 Quick Start Deployment

### 1. Clone and Setup
```bash
# Clone the repository
git clone <repository-url>
cd veo31

# Make deployment script executable
chmod +x deploy.sh

# Run Docker deployment
./deploy.sh docker
```

### 2. Manual Docker Deployment

#### Step 1: Environment Configuration
```bash
# Copy environment template
cp env.example .env

# Edit configuration
nano .env
```

Required environment variables:
```env
# Google Cloud Configuration
GOOGLE_CLOUD_PROJECT_ID=your-project-id
GOOGLE_CLOUD_BUCKET_NAME=veo31-videos
GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json

# VEO3 API Configuration
VEO3_API_KEY=your_veo3_api_key
VEO3_API_URL=https://api.veo3.com/v1

# Security
JWT_SECRET=your-super-secret-jwt-key
DJANGO_SECRET_KEY=your-django-secret-key

# Social Media APIs
YOUTUBE_API_KEY=your_youtube_api_key
INSTAGRAM_ACCESS_TOKEN=your_instagram_token
TIKTOK_ACCESS_TOKEN=your_tiktok_token
```

#### Step 2: Start Services
```bash
# Start all services
docker-compose up -d

# Check service status
docker-compose ps

# View logs
docker-compose logs -f
```

#### Step 3: Initialize Database
```bash
# Run Django migrations
docker-compose exec backend python manage.py migrate

# Create superuser
docker-compose exec backend python manage.py createsuperuser

# Collect static files
docker-compose exec backend python manage.py collectstatic --noinput
```

## 🔧 Detailed Deployment Process

### 1. Database Services

#### PostgreSQL Setup
```bash
# Start PostgreSQL
docker-compose up -d postgres

# Connect to database
docker-compose exec postgres psql -U postgres -d veo31_videos

# Verify tables
\dt
```

#### MongoDB Setup
```bash
# Start MongoDB
docker-compose up -d mongodb

# Connect to MongoDB
docker-compose exec mongodb mongosh

# Verify databases
show dbs
```

#### Redis Setup
```bash
# Start Redis
docker-compose up -d redis

# Test Redis connection
docker-compose exec redis redis-cli ping
```

### 2. Application Services

#### Frontend Container
```bash
# Build frontend image
docker-compose build frontend

# Start frontend service
docker-compose up -d frontend

# Check frontend logs
docker-compose logs frontend
```

#### Backend Container
```bash
# Build backend image
docker-compose build backend

# Start backend service
docker-compose up -d backend

# Run Django commands
docker-compose exec backend python manage.py migrate
docker-compose exec backend python manage.py collectstatic
```

#### Celery Services
```bash
# Start Celery worker
docker-compose up -d celery_worker

# Start Celery beat scheduler
docker-compose up -d celery_beat

# Check Celery status
docker-compose exec celery_worker celery -A veo31 status
```

### 3. Reverse Proxy Setup

#### Nginx Configuration
```bash
# Start Nginx
docker-compose up -d nginx

# Test Nginx configuration
docker-compose exec nginx nginx -t

# Reload Nginx configuration
docker-compose exec nginx nginx -s reload
```

### 4. Monitoring Setup

#### Prometheus
```bash
# Start Prometheus
docker-compose up -d prometheus

# Access Prometheus UI
open http://localhost:9090
```

#### Grafana
```bash
# Start Grafana
docker-compose up -d grafana

# Access Grafana UI
open http://localhost:3001
# Default credentials: admin/admin
```

## 🔍 Service Management

### Viewing Logs
```bash
# All services
docker-compose logs -f

# Specific service
docker-compose logs -f frontend
docker-compose logs -f backend
docker-compose logs -f celery_worker

# Last 100 lines
docker-compose logs --tail=100 frontend
```

### Restarting Services
```bash
# Restart all services
docker-compose restart

# Restart specific service
docker-compose restart frontend
docker-compose restart backend

# Stop and start
docker-compose stop frontend
docker-compose start frontend
```

### Scaling Services
```bash
# Scale Celery workers
docker-compose up -d --scale celery_worker=3

# Scale backend instances
docker-compose up -d --scale backend=2
```

## 🛠️ Development vs Production

### Development Mode
```bash
# Use development compose file
docker-compose -f docker-compose.dev.yml up -d

# Enable debug mode
export DEBUG=True
docker-compose up -d
```

### Production Mode
```bash
# Use production compose file
docker-compose -f docker-compose.prod.yml up -d

# Set production environment
export DEBUG=False
export NODE_ENV=production
docker-compose up -d
```

## 🔒 Security Considerations

### 1. Environment Variables
- Never commit `.env` files to version control
- Use Docker secrets for sensitive data
- Rotate API keys regularly

### 2. Network Security
```bash
# Create custom network
docker network create veo31_network

# Use internal networks for database communication
# Only expose necessary ports
```

### 3. SSL/TLS Configuration
```bash
# Generate SSL certificates
mkdir -p nginx/ssl
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout nginx/ssl/key.pem \
  -out nginx/ssl/cert.pem
```

## 📊 Monitoring and Health Checks

### Health Check Endpoints
- Frontend: `http://localhost:3000/api/health`
- Backend: `http://localhost:8000/api/health`
- Nginx: `http://localhost/health`

### Monitoring Commands
```bash
# Check container health
docker-compose ps

# View resource usage
docker stats

# Check service connectivity
docker-compose exec frontend curl http://backend:8000/api/health
```

## 🚨 Troubleshooting

### Common Issues

#### 1. Container Won't Start
```bash
# Check logs
docker-compose logs <service-name>

# Check container status
docker-compose ps

# Restart service
docker-compose restart <service-name>
```

#### 2. Database Connection Issues
```bash
# Check database status
docker-compose exec postgres pg_isready

# Test connection
docker-compose exec backend python manage.py dbshell
```

#### 3. Port Conflicts
```bash
# Check port usage
netstat -tulpn | grep :3000

# Change ports in docker-compose.yml
ports:
  - "3001:3000"  # Use different host port
```

#### 4. Memory Issues
```bash
# Check memory usage
docker stats

# Increase memory limits
services:
  frontend:
    deploy:
      resources:
        limits:
          memory: 1G
```

### Debugging Commands
```bash
# Enter container shell
docker-compose exec frontend sh
docker-compose exec backend bash

# Check environment variables
docker-compose exec frontend env

# Test network connectivity
docker-compose exec frontend ping backend
```

## 🔄 Updates and Maintenance

### Updating Services
```bash
# Pull latest images
docker-compose pull

# Rebuild and restart
docker-compose up -d --build

# Update specific service
docker-compose pull frontend
docker-compose up -d frontend
```

### Backup and Restore
```bash
# Backup databases
docker-compose exec postgres pg_dump -U postgres veo31_videos > backup.sql

# Backup volumes
docker run --rm -v veo31_postgres_data:/data -v $(pwd):/backup alpine tar czf /backup/postgres_backup.tar.gz -C /data .

# Restore database
docker-compose exec -T postgres psql -U postgres veo31_videos < backup.sql
```

### Cleanup
```bash
# Remove stopped containers
docker-compose rm

# Remove unused images
docker image prune

# Remove unused volumes
docker volume prune

# Complete cleanup
docker system prune -a
```

## 📈 Performance Optimization

### Resource Limits
```yaml
services:
  frontend:
    deploy:
      resources:
        limits:
          memory: 512M
          cpus: '0.5'
        reservations:
          memory: 256M
          cpus: '0.25'
```

### Caching Configuration
```yaml
services:
  redis:
    command: redis-server --maxmemory 256mb --maxmemory-policy allkeys-lru
```

### Database Optimization
```yaml
services:
  postgres:
    environment:
      POSTGRES_SHARED_BUFFERS: 256MB
      POSTGRES_EFFECTIVE_CACHE_SIZE: 1GB
```

## 🌐 Production Deployment

### Cloud Deployment
```bash
# Deploy to Google Cloud Run
gcloud run deploy veo31-frontend --source .

# Deploy to AWS ECS
aws ecs create-service --cluster veo31 --service-name frontend

# Deploy to Azure Container Instances
az container create --resource-group veo31 --name frontend
```

### Load Balancing
```yaml
services:
  nginx:
    ports:
      - "80:80"
      - "443:443"
    environment:
      - UPSTREAM_FRONTEND=frontend:3000
      - UPSTREAM_BACKEND=backend:8000
```

This Docker deployment provides a robust, scalable, and maintainable infrastructure for the VEO31 video creation platform. The containerized approach ensures consistency across different environments and simplifies deployment and scaling operations.
