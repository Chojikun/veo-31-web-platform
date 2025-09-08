#!/bin/bash

# VEO31 Deployment Script
# This script automates the deployment of the VEO31 video creation platform

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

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

# Function to check if command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Function to check system requirements
check_requirements() {
    print_status "Checking system requirements..."
    
    local missing_deps=()
    
    if ! command_exists docker; then
        missing_deps+=("docker")
    fi
    
    if ! command_exists docker-compose; then
        missing_deps+=("docker-compose")
    fi
    
    if ! command_exists node; then
        missing_deps+=("node")
    fi
    
    if ! command_exists npm; then
        missing_deps+=("npm")
    fi
    
    if ! command_exists python3; then
        missing_deps+=("python3")
    fi
    
    if ! command_exists pip3; then
        missing_deps+=("pip3")
    fi
    
    if [ ${#missing_deps[@]} -ne 0 ]; then
        print_error "Missing required dependencies: ${missing_deps[*]}"
        print_status "Please install the missing dependencies and run this script again."
        exit 1
    fi
    
    print_success "All system requirements met!"
}

# Function to create environment file
create_env_file() {
    print_status "Creating environment configuration..."
    
    if [ ! -f .env ]; then
        cp env.example .env
        print_warning "Please edit .env file with your configuration before continuing."
        print_status "You can run this script again after configuring .env"
        exit 0
    else
        print_success "Environment file already exists."
    fi
}

# Function to install Node.js dependencies
install_node_deps() {
    print_status "Installing Node.js dependencies..."
    
    if [ ! -d node_modules ]; then
        npm install
        print_success "Node.js dependencies installed!"
    else
        print_status "Node.js dependencies already installed."
    fi
}

# Function to install Python dependencies
install_python_deps() {
    print_status "Installing Python dependencies..."
    
    if [ ! -d .venv ]; then
        python3 -m venv .venv
        source .venv/bin/activate
        pip install -r requirements.txt
        print_success "Python dependencies installed!"
    else
        print_status "Python virtual environment already exists."
        source .venv/bin/activate
    fi
}

# Function to build frontend assets
build_frontend() {
    print_status "Building frontend assets..."
    
    npm run build
    print_success "Frontend assets built!"
}

# Function to setup databases
setup_databases() {
    print_status "Setting up databases..."
    
    # Start databases with Docker
    docker-compose up -d postgres mongodb redis
    
    # Wait for databases to be ready
    print_status "Waiting for databases to be ready..."
    sleep 10
    
    # Run Django migrations
    cd django_project
    source ../.venv/bin/activate
    python manage.py migrate
    python manage.py collectstatic --noinput
    
    # Create superuser if it doesn't exist
    if ! python manage.py shell -c "from django.contrib.auth import get_user_model; User = get_user_model(); print('Superuser exists' if User.objects.filter(is_superuser=True).exists() else 'No superuser')" 2>/dev/null | grep -q "Superuser exists"; then
        print_warning "No superuser found. Creating one..."
        python manage.py createsuperuser
    fi
    
    cd ..
    print_success "Databases setup completed!"
}

# Function to start services
start_services() {
    print_status "Starting VEO31 services..."
    
    # Start all services
    docker-compose up -d
    
    print_success "All services started!"
    print_status "Services are starting up. Please wait a few minutes for everything to be ready."
}

# Function to check service health
check_health() {
    print_status "Checking service health..."
    
    local max_attempts=30
    local attempt=1
    
    while [ $attempt -le $max_attempts ]; do
        print_status "Health check attempt $attempt/$max_attempts"
        
        # Check if services are responding
        if curl -s http://localhost:3000 > /dev/null 2>&1; then
            print_success "Frontend is running!"
        else
            print_warning "Frontend not ready yet..."
        fi
        
        if curl -s http://localhost:8000 > /dev/null 2>&1; then
            print_success "Backend is running!"
        else
            print_warning "Backend not ready yet..."
        fi
        
        if curl -s http://localhost:3001 > /dev/null 2>&1; then
            print_success "Grafana is running!"
        else
            print_warning "Grafana not ready yet..."
        fi
        
        # Check if all services are healthy
        if docker-compose ps | grep -q "Up"; then
            print_success "All Docker services are running!"
            break
        fi
        
        sleep 10
        ((attempt++))
    done
    
    if [ $attempt -gt $max_attempts ]; then
        print_error "Services failed to start properly. Please check the logs:"
        docker-compose logs
        exit 1
    fi
}

# Function to display access information
show_access_info() {
    echo ""
    echo "=========================================="
    echo "           VEO31 DEPLOYMENT COMPLETE"
    echo "=========================================="
    echo ""
    echo "🌐 Access URLs:"
    echo "   Frontend:     http://localhost:3000"
    echo "   Backend API:  http://localhost:8000"
    echo "   WordPress:    http://localhost:8080"
    echo "   Grafana:      http://localhost:3001 (admin/admin)"
    echo "   Prometheus:   http://localhost:9090"
    echo ""
    echo "📊 Monitoring:"
    echo "   Grafana:      http://localhost:3001"
    echo "   Prometheus:   http://localhost:9090"
    echo ""
    echo "🔧 Management:"
    echo "   View logs:    docker-compose logs -f"
    echo "   Stop all:     docker-compose down"
    echo "   Restart:      docker-compose restart"
    echo ""
    echo "📝 Next Steps:"
    echo "   1. Open http://localhost:3000 in your browser"
    echo "   2. Login with your WordPress credentials"
    echo "   3. Configure your VEO3 API key in settings"
    echo "   4. Connect your social media accounts"
    echo ""
    echo "⚠️  Important:"
    echo "   - Make sure to configure your .env file with proper API keys"
    echo "   - Set up SSL certificates for production deployment"
    echo "   - Configure your domain names in nginx configuration"
    echo ""
}

# Function to cleanup on error
cleanup() {
    print_error "Deployment failed. Cleaning up..."
    docker-compose down
    exit 1
}

# Main deployment function
deploy() {
    local mode=$1
    
    print_status "Starting VEO31 deployment..."
    
    # Set trap for cleanup on error
    trap cleanup ERR
    
    case $mode in
        "development")
            print_status "Deploying in development mode..."
            check_requirements
            create_env_file
            install_node_deps
            install_python_deps
            build_frontend
            setup_databases
            
            print_success "Development deployment completed!"
            print_status "To start services, run:"
            echo "  npm run dev"
            echo "  cd django_project && python manage.py runserver"
            echo "  cd django_project && celery -A veo31 worker -l info"
            ;;
            
        "production")
            print_status "Deploying in production mode..."
            check_requirements
            create_env_file
            install_node_deps
            build_frontend
            setup_databases
            start_services
            check_health
            show_access_info
            ;;
            
        "docker")
            print_status "Deploying with Docker..."
            check_requirements
            create_env_file
            start_services
            check_health
            show_access_info
            ;;
            
        *)
            print_error "Invalid deployment mode. Use: development, production, or docker"
            exit 1
            ;;
    esac
}

# Function to show help
show_help() {
    echo "VEO31 Deployment Script"
    echo ""
    echo "Usage: $0 [MODE]"
    echo ""
    echo "Modes:"
    echo "  development  - Deploy for development (local services)"
    echo "  production   - Deploy for production (Docker containers)"
    echo "  docker       - Deploy using Docker only"
    echo ""
    echo "Examples:"
    echo "  $0 development"
    echo "  $0 production"
    echo "  $0 docker"
    echo ""
    echo "Prerequisites:"
    echo "  - Docker and Docker Compose"
    echo "  - Node.js 18+ and npm"
    echo "  - Python 3.9+ and pip"
    echo "  - Configure .env file with your API keys"
}

# Main script logic
main() {
    local mode=${1:-production}
    
    case $mode in
        "help"|"-h"|"--help")
            show_help
            exit 0
            ;;
        "development"|"production"|"docker")
            deploy $mode
            ;;
        *)
            print_error "Invalid mode: $mode"
            show_help
            exit 1
            ;;
    esac
}

# Run main function with all arguments
main "$@"
