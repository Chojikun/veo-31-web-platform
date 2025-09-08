#!/bin/bash

# VEO31 Monitoring and Logging Setup Script
# This script sets up Cloud Operations (Monitoring, Logging, and Alerting) for the VEO31 application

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
SERVICE_NAME="veo31"

# Monitoring configuration
MONITORING_WORKSPACE="veo31-monitoring"
ALERT_EMAIL=""
ALERT_PHONE=""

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
        "monitoring.googleapis.com"
        "logging.googleapis.com"
        "cloudresourcemanager.googleapis.com"
        "pubsub.googleapis.com"
        "clouderrorreporting.googleapis.com"
        "cloudtrace.googleapis.com"
        "cloudprofiler.googleapis.com"
    )
    
    for api in "${apis[@]}"; do
        print_status "Enabling $api..."
        gcloud services enable "$api"
    done
    
    print_success "All required APIs enabled"
}

# Function to create monitoring workspace
create_monitoring_workspace() {
    print_status "Creating monitoring workspace..."
    
    # Create workspace if it doesn't exist
    if ! gcloud monitoring workspaces list --filter="displayName:$MONITORING_WORKSPACE" --format="value(name)" | grep -q .; then
        gcloud monitoring workspaces create \
            --display-name="$MONITORING_WORKSPACE" \
            --display-name="VEO31 Application Monitoring"
        print_success "Monitoring workspace created"
    else
        print_warning "Monitoring workspace already exists"
    fi
}

# Function to create notification channels
create_notification_channels() {
    print_status "Creating notification channels..."
    
    # Get alert email
    if [ -z "$ALERT_EMAIL" ]; then
        print_status "Please enter an email address for monitoring alerts:"
        read -r ALERT_EMAIL
    fi
    
    # Create email notification channel
    cat > email-channel.json << EOF
{
  "displayName": "VEO31 Email Alerts",
  "type": "email",
  "labels": {
    "email_address": "$ALERT_EMAIL"
  }
}
EOF
    
    gcloud alpha monitoring channels create \
        --channel-content-from-file=email-channel.json
    
    rm email-channel.json
    
    # Create SMS notification channel if phone number provided
    if [ -n "$ALERT_PHONE" ]; then
        cat > sms-channel.json << EOF
{
  "displayName": "VEO31 SMS Alerts",
  "type": "sms",
  "labels": {
    "number": "$ALERT_PHONE"
  }
}
EOF
        
        gcloud alpha monitoring channels create \
            --channel-content-from-file=sms-channel.json
        
        rm sms-channel.json
    fi
    
    print_success "Notification channels created"
}

# Function to create uptime checks
create_uptime_checks() {
    print_status "Creating uptime checks..."
    
    # Frontend uptime check
    cat > frontend-uptime.json << EOF
{
  "displayName": "VEO31 Frontend Uptime Check",
  "monitoredResource": {
    "type": "uptime_url",
    "labels": {
      "host": "veo31-frontend-HASH-REGION.a.run.app",
      "project_id": "$PROJECT_ID"
    }
  },
  "httpCheck": {
    "requestMethod": "GET",
    "path": "/api/health",
    "port": 443,
    "useSsl": true,
    "validateSsl": true,
    "headers": {
      "User-Agent": "VEO31-Uptime-Check"
    }
  },
  "timeout": "10s",
  "period": "60s"
}
EOF
    
    gcloud monitoring uptime-checks create \
        --uptime-check-config-from-file=frontend-uptime.json
    
    rm frontend-uptime.json
    
    # Backend uptime check
    cat > backend-uptime.json << EOF
{
  "displayName": "VEO31 Backend Uptime Check",
  "monitoredResource": {
    "type": "uptime_url",
    "labels": {
      "host": "veo31-backend-HASH-REGION.a.run.app",
      "project_id": "$PROJECT_ID"
    }
  },
  "httpCheck": {
    "requestMethod": "GET",
    "path": "/api/health/",
    "port": 443,
    "useSsl": true,
    "validateSsl": true,
    "headers": {
      "User-Agent": "VEO31-Uptime-Check"
    }
  },
  "timeout": "10s",
  "period": "60s"
}
EOF
    
    gcloud monitoring uptime-checks create \
        --uptime-check-config-from-file=backend-uptime.json
    
    rm backend-uptime.json
    
    print_success "Uptime checks created"
}

# Function to create alerting policies
create_alerting_policies() {
    print_status "Creating alerting policies..."
    
    # High error rate alert
    cat > high-error-rate-policy.yaml << EOF
displayName: "VEO31 High Error Rate"
documentation:
  content: "Alert when error rate exceeds 5%"
  mimeType: "text/markdown"
conditions:
  - displayName: "Error rate condition"
    conditionThreshold:
      filter: 'resource.type="cloud_run_revision" AND resource.labels.service_name=~"veo31-.*" AND metric.type="run.googleapis.com/request_count" AND metric.labels.response_code_class!="2xx"'
      comparison: COMPARISON_GREATER_THAN
      thresholdValue: 0.05
      duration: 300s
      aggregations:
        - alignmentPeriod: 60s
          perSeriesAligner: ALIGN_RATE
          crossSeriesReducer: REDUCE_SUM
          groupByFields:
            - "resource.labels.service_name"
alertStrategy:
  autoClose: 604800s
notificationChannels:
  - projects/$PROJECT_ID/notificationChannels/CHANNEL_ID
EOF
    
    gcloud alpha monitoring policies create \
        --policy-from-file=high-error-rate-policy.yaml
    
    rm high-error-rate-policy.yaml
    
    # High latency alert
    cat > high-latency-policy.yaml << EOF
displayName: "VEO31 High Latency"
documentation:
  content: "Alert when response time exceeds 5 seconds"
  mimeType: "text/markdown"
conditions:
  - displayName: "Latency condition"
    conditionThreshold:
      filter: 'resource.type="cloud_run_revision" AND resource.labels.service_name=~"veo31-.*" AND metric.type="run.googleapis.com/request_latencies"'
      comparison: COMPARISON_GREATER_THAN
      thresholdValue: 5000
      duration: 300s
      aggregations:
        - alignmentPeriod: 60s
          perSeriesAligner: ALIGN_DELTA
          crossSeriesReducer: REDUCE_PERCENTILE_95
          groupByFields:
            - "resource.labels.service_name"
alertStrategy:
  autoClose: 604800s
notificationChannels:
  - projects/$PROJECT_ID/notificationChannels/CHANNEL_ID
EOF
    
    gcloud alpha monitoring policies create \
        --policy-from-file=high-latency-policy.yaml
    
    rm high-latency-policy.yaml
    
    # Low availability alert
    cat > low-availability-policy.yaml << EOF
displayName: "VEO31 Low Availability"
documentation:
  content: "Alert when service availability drops below 99%"
  mimeType: "text/markdown"
conditions:
  - displayName: "Availability condition"
    conditionThreshold:
      filter: 'resource.type="uptime_url" AND resource.labels.project_id="$PROJECT_ID"'
      comparison: COMPARISON_LESS_THAN
      thresholdValue: 0.99
      duration: 300s
      aggregations:
        - alignmentPeriod: 300s
          perSeriesAligner: ALIGN_FRACTION_TRUE
          crossSeriesReducer: REDUCE_MEAN
alertStrategy:
  autoClose: 604800s
notificationChannels:
  - projects/$PROJECT_ID/notificationChannels/CHANNEL_ID
EOF
    
    gcloud alpha monitoring policies create \
        --policy-from-file=low-availability-policy.yaml
    
    rm low-availability-policy.yaml
    
    print_success "Alerting policies created"
}

# Function to create log-based metrics
create_log_metrics() {
    print_status "Creating log-based metrics..."
    
    # Error count metric
    cat > error-count-metric.yaml << EOF
name: "projects/$PROJECT_ID/metricDescriptors/custom.googleapis.com/veo31/error_count"
type: "custom.googleapis.com/veo31/error_count"
metricKind: COUNTER
valueType: INT64
description: "Count of application errors"
labels:
  - key: "service"
    description: "Service name"
  - key: "severity"
    description: "Error severity"
EOF
    
    gcloud logging metrics create error_count \
        --description="Count of application errors" \
        --log-filter='resource.type="cloud_run_revision" AND resource.labels.service_name=~"veo31-.*" AND severity>=ERROR' \
        --metric-descriptor-from-file=error-count-metric.yaml
    
    rm error-count-metric.yaml
    
    # Video processing metric
    cat > video-processing-metric.yaml << EOF
name: "projects/$PROJECT_ID/metricDescriptors/custom.googleapis.com/veo31/video_processing_count"
type: "custom.googleapis.com/veo31/video_processing_count"
metricKind: COUNTER
valueType: INT64
description: "Count of video processing requests"
labels:
  - key: "status"
    description: "Processing status"
  - key: "user_id"
    description: "User ID"
EOF
    
    gcloud logging metrics create video_processing_count \
        --description="Count of video processing requests" \
        --log-filter='resource.type="cloud_run_revision" AND jsonPayload.event="video_processing"' \
        --metric-descriptor-from-file=video-processing-metric.yaml
    
    rm video-processing-metric.yaml
    
    print_success "Log-based metrics created"
}

# Function to create dashboards
create_dashboards() {
    print_status "Creating monitoring dashboards..."
    
    # Main application dashboard
    cat > main-dashboard.json << EOF
{
  "displayName": "VEO31 Application Dashboard",
  "mosaicLayout": {
    "tiles": [
      {
        "width": 6,
        "height": 4,
        "widget": {
          "title": "Request Rate",
          "xyChart": {
            "dataSets": [
              {
                "timeSeriesQuery": {
                  "timeSeriesFilter": {
                    "filter": "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=~\"veo31-.*\" AND metric.type=\"run.googleapis.com/request_count\"",
                    "aggregation": {
                      "alignmentPeriod": "60s",
                      "perSeriesAligner": "ALIGN_RATE",
                      "crossSeriesReducer": "REDUCE_SUM",
                      "groupByFields": ["resource.labels.service_name"]
                    }
                  }
                },
                "plotType": "LINE",
                "targetAxis": "Y1"
              }
            ],
            "timeshiftDuration": "0s",
            "yAxis": {
              "label": "Requests/sec",
              "scale": "LINEAR"
            }
          }
        }
      },
      {
        "width": 6,
        "height": 4,
        "widget": {
          "title": "Error Rate",
          "xyChart": {
            "dataSets": [
              {
                "timeSeriesQuery": {
                  "timeSeriesFilter": {
                    "filter": "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=~\"veo31-.*\" AND metric.type=\"run.googleapis.com/request_count\" AND metric.labels.response_code_class!=\"2xx\"",
                    "aggregation": {
                      "alignmentPeriod": "60s",
                      "perSeriesAligner": "ALIGN_RATE",
                      "crossSeriesReducer": "REDUCE_SUM",
                      "groupByFields": ["resource.labels.service_name"]
                    }
                  }
                },
                "plotType": "LINE",
                "targetAxis": "Y1"
              }
            ],
            "timeshiftDuration": "0s",
            "yAxis": {
              "label": "Errors/sec",
              "scale": "LINEAR"
            }
          }
        }
      },
      {
        "width": 6,
        "height": 4,
        "widget": {
          "title": "Response Time",
          "xyChart": {
            "dataSets": [
              {
                "timeSeriesQuery": {
                  "timeSeriesFilter": {
                    "filter": "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=~\"veo31-.*\" AND metric.type=\"run.googleapis.com/request_latencies\"",
                    "aggregation": {
                      "alignmentPeriod": "60s",
                      "perSeriesAligner": "ALIGN_DELTA",
                      "crossSeriesReducer": "REDUCE_PERCENTILE_95",
                      "groupByFields": ["resource.labels.service_name"]
                    }
                  }
                },
                "plotType": "LINE",
                "targetAxis": "Y1"
              }
            ],
            "timeshiftDuration": "0s",
            "yAxis": {
              "label": "Latency (ms)",
              "scale": "LINEAR"
            }
          }
        }
      },
      {
        "width": 6,
        "height": 4,
        "widget": {
          "title": "Instance Count",
          "xyChart": {
            "dataSets": [
              {
                "timeSeriesQuery": {
                  "timeSeriesFilter": {
                    "filter": "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=~\"veo31-.*\" AND metric.type=\"run.googleapis.com/container/instance_count\"",
                    "aggregation": {
                      "alignmentPeriod": "60s",
                      "perSeriesAligner": "ALIGN_MEAN",
                      "crossSeriesReducer": "REDUCE_SUM",
                      "groupByFields": ["resource.labels.service_name"]
                    }
                  }
                },
                "plotType": "LINE",
                "targetAxis": "Y1"
              }
            ],
            "timeshiftDuration": "0s",
            "yAxis": {
              "label": "Instances",
              "scale": "LINEAR"
            }
          }
        }
      }
    ]
  }
}
EOF
    
    gcloud monitoring dashboards create \
        --config-from-file=main-dashboard.json
    
    rm main-dashboard.json
    
    print_success "Dashboards created"
}

# Function to set up log sinks
setup_log_sinks() {
    print_status "Setting up log sinks..."
    
    # Create log sink for application logs
    gcloud logging sinks create veo31-app-logs \
        bigquery.googleapis.com/projects/$PROJECT_ID/datasets/veo31_logs \
        --log-filter='resource.type="cloud_run_revision" AND resource.labels.service_name=~"veo31-.*"' \
        --description="VEO31 application logs sink"
    
    # Create log sink for error logs
    gcloud logging sinks create veo31-error-logs \
        storage.googleapis.com/veo31-logs \
        --log-filter='resource.type="cloud_run_revision" AND resource.labels.service_name=~"veo31-.*" AND severity>=ERROR' \
        --description="VEO31 error logs sink"
    
    print_success "Log sinks created"
}

# Function to create BigQuery dataset for logs
create_bigquery_dataset() {
    print_status "Creating BigQuery dataset for logs..."
    
    bq mk --dataset \
        --description="VEO31 application logs dataset" \
        --location="$REGION" \
        "$PROJECT_ID:veo31_logs"
    
    print_success "BigQuery dataset created"
}

# Function to set up error reporting
setup_error_reporting() {
    print_status "Setting up error reporting..."
    
    # Enable error reporting for Cloud Run services
    gcloud services enable clouderrorreporting.googleapis.com
    
    print_success "Error reporting configured"
}

# Function to set up trace
setup_trace() {
    print_status "Setting up distributed tracing..."
    
    # Enable trace for Cloud Run services
    gcloud services enable cloudtrace.googleapis.com
    
    print_success "Distributed tracing configured"
}

# Function to set up profiler
setup_profiler() {
    print_status "Setting up Cloud Profiler..."
    
    # Enable profiler for Cloud Run services
    gcloud services enable cloudprofiler.googleapis.com
    
    print_success "Cloud Profiler configured"
}

# Function to display monitoring information
show_monitoring_info() {
    print_success "Monitoring and logging setup completed successfully!"
    echo
    echo "=== VEO31 Monitoring Information ==="
    echo "Project ID: $PROJECT_ID"
    echo "Region: $REGION"
    echo
    echo "Monitoring URLs:"
    echo "- Monitoring Dashboard: https://console.cloud.google.com/monitoring"
    echo "- Logs Explorer: https://console.cloud.google.com/logs"
    echo "- Error Reporting: https://console.cloud.google.com/errors"
    echo "- Trace: https://console.cloud.google.com/traces"
    echo "- Profiler: https://console.cloud.google.com/profiler"
    echo
    echo "Notification Channels:"
    echo "- Email: $ALERT_EMAIL"
    if [ -n "$ALERT_PHONE" ]; then
        echo "- SMS: $ALERT_PHONE"
    fi
    echo
    echo "Log Sinks:"
    echo "- Application Logs: BigQuery dataset veo31_logs"
    echo "- Error Logs: Cloud Storage bucket veo31-logs"
    echo
    echo "Next steps:"
    echo "1. Configure custom alert thresholds"
    echo "2. Set up additional notification channels"
    echo "3. Create custom dashboards"
    echo "4. Configure log retention policies"
    echo "5. Set up cost monitoring"
}

# Function to clean up monitoring resources
cleanup() {
    print_warning "This will delete all VEO31 monitoring resources. Are you sure? (y/N)"
    read -r confirm
    if [[ $confirm == [yY] ]]; then
        print_status "Cleaning up monitoring resources..."
        
        # Delete dashboards
        gcloud monitoring dashboards list --filter="displayName:VEO31" --format="value(name)" | xargs -I {} gcloud monitoring dashboards delete {} --quiet
        
        # Delete alerting policies
        gcloud alpha monitoring policies list --filter="displayName:VEO31" --format="value(name)" | xargs -I {} gcloud alpha monitoring policies delete {} --quiet
        
        # Delete uptime checks
        gcloud monitoring uptime-checks list --filter="displayName:VEO31" --format="value(name)" | xargs -I {} gcloud monitoring uptime-checks delete {} --quiet
        
        # Delete notification channels
        gcloud alpha monitoring channels list --filter="displayName:VEO31" --format="value(name)" | xargs -I {} gcloud alpha monitoring channels delete {} --quiet
        
        # Delete log sinks
        gcloud logging sinks delete veo31-app-logs --quiet
        gcloud logging sinks delete veo31-error-logs --quiet
        
        # Delete BigQuery dataset
        bq rm -r -f "$PROJECT_ID:veo31_logs"
        
        print_success "Monitoring cleanup completed"
    fi
}

# Main setup function
setup_monitoring() {
    print_status "Starting VEO31 monitoring and logging setup..."
    
    check_gcloud
    set_project
    enable_apis
    create_monitoring_workspace
    create_notification_channels
    create_uptime_checks
    create_alerting_policies
    create_log_metrics
    create_dashboards
    setup_log_sinks
    create_bigquery_dataset
    setup_error_reporting
    setup_trace
    setup_profiler
    show_monitoring_info
    
    print_success "VEO31 monitoring and logging setup completed successfully!"
}

# Help function
show_help() {
    echo "VEO31 Monitoring and Logging Setup Script"
    echo
    echo "Usage: $0 [COMMAND]"
    echo
    echo "Commands:"
    echo "  setup      Set up monitoring, logging, and alerting"
    echo "  cleanup    Remove all monitoring resources"
    echo "  help       Show this help message"
    echo
    echo "Environment Variables:"
    echo "  PROJECT_ID    Google Cloud Project ID"
    echo "  REGION        Deployment region (default: us-central1)"
    echo "  ALERT_EMAIL   Email address for alerts"
    echo "  ALERT_PHONE   Phone number for SMS alerts (optional)"
    echo
    echo "Examples:"
    echo "  PROJECT_ID=my-project ALERT_EMAIL=admin@example.com $0 setup"
    echo "  $0 cleanup"
}

# Main script logic
case "${1:-setup}" in
    setup)
        setup_monitoring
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
