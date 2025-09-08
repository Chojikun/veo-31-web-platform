# VEO31 - AI Video Creation Platform

A comprehensive AI-powered video creation platform using VEO3 API, built with Node.js, Django, and modern web technologies.

## 🚀 Features

### Core Functionality
- **AI Video Generation**: Create videos from text stories and images using VEO3 API
- **Video Editor**: Create blank videos with AI assistance
- **Video Series**: Generate multiple videos in different styles (faceless, UGC, gameplay, etc.)
- **Release Calendar**: Schedule and automate video releases to social media platforms
- **Export Management**: Download and manage created videos

### Authentication & User Management
- **WordPress Integration**: Login using existing WordPress user database
- **JWT Authentication**: Secure token-based authentication
- **User Profiles**: Manage account settings and subscription levels
- **Social Media Connections**: Connect YouTube, Instagram, and TikTok accounts

### Technical Features
- **Real-time Updates**: Socket.IO for live video processing status
- **Background Processing**: Celery for handling video generation tasks
- **Cloud Storage**: Google Cloud Storage for video and image storage
- **Analytics**: Comprehensive video and user analytics tracking
- **Multi-database**: PostgreSQL, MongoDB, and Redis for different data types

## 🏗️ Architecture

### Frontend (Node.js)
- **Framework**: Express.js with modern HTML5/CSS
- **Styling**: Custom CSS with CSS Grid and Flexbox
- **Real-time**: Socket.IO for live updates
- **Build Tool**: Webpack for asset bundling

### Backend (Django)
- **Framework**: Django 4.2 with Django REST Framework
- **Authentication**: Django Allauth with JWT
- **Task Queue**: Celery with Redis
- **File Storage**: Google Cloud Storage

### Databases
- **PostgreSQL**: Main application data
- **MongoDB**: Analytics and logging
- **Redis**: Caching, sessions, and real-time data

### Cloud Services
- **Google Cloud Platform**: Storage and AI services
- **VEO3 API**: AI video generation
- **Social Media APIs**: YouTube, Instagram, TikTok

## 📋 Prerequisites

- Node.js 18+ and npm
- Python 3.9+ and pip
- PostgreSQL 13+
- MongoDB 5+
- Redis 6+
- Google Cloud Platform account
- VEO3 API access

## 🛠️ Installation

### 1. Clone the Repository
```bash
git clone <repository-url>
cd veo31
```

### 2. Install Node.js Dependencies
```bash
npm install
```

### 3. Install Python Dependencies
```bash
pip install -r requirements.txt
```

### 4. Environment Configuration
Copy the example environment file and configure your settings:
```bash
cp env.example .env
```

Edit `.env` with your configuration:
```env
# Server Configuration
NODE_ENV=development
PORT=3000
DJANGO_PORT=8000

# Database Configuration
POSTGRES_HOST=localhost
POSTGRES_PORT=5432
POSTGRES_DB=veo31_videos
POSTGRES_USER=postgres
POSTGRES_PASSWORD=your_password

# MongoDB Configuration
MONGODB_URI=mongodb://localhost:27017/veo31_analytics

# Redis Configuration
REDIS_HOST=localhost
REDIS_PORT=6379

# Google Cloud Configuration
GOOGLE_CLOUD_PROJECT_ID=your-project-id
GOOGLE_CLOUD_BUCKET_NAME=veo31-videos
GOOGLE_APPLICATION_CREDENTIALS=path/to/service-account-key.json

# VEO3 API Configuration
VEO3_API_KEY=your_veo3_api_key
VEO3_API_URL=https://api.veo3.com/v1

# WordPress Integration
WORDPRESS_DB_HOST=localhost
WORDPRESS_DB_PORT=3306
WORDPRESS_DB_NAME=wordpress
WORDPRESS_DB_USER=wordpress_user
WORDPRESS_DB_PASSWORD=wordpress_password

# Social Media APIs
YOUTUBE_API_KEY=your_youtube_api_key
INSTAGRAM_ACCESS_TOKEN=your_instagram_token
TIKTOK_ACCESS_TOKEN=your_tiktok_token

# JWT Configuration
JWT_SECRET=your_jwt_secret_key
JWT_EXPIRES_IN=24h
```

### 5. Database Setup

#### PostgreSQL
```bash
# Create database
createdb veo31_videos

# Run Django migrations
cd django_project
python manage.py migrate
python manage.py createsuperuser
```

#### MongoDB
```bash
# MongoDB will be automatically configured by the application
```

#### Redis
```bash
# Start Redis server
redis-server
```

### 6. Build Frontend Assets
```bash
npm run build
```

## 🚀 Running the Application

### Development Mode

#### Start Node.js Server
```bash
npm run dev
```

#### Start Django Server
```bash
cd django_project
python manage.py runserver
```

#### Start Celery Worker
```bash
cd django_project
celery -A veo31 worker -l info
```

#### Start Celery Beat (for scheduled tasks)
```bash
cd django_project
celery -A veo31 beat -l info
```

### Production Mode

#### Using Docker (Recommended)
```bash
docker-compose up -d
```

#### Manual Production Setup
```bash
# Build frontend
npm run build

# Start production servers
npm start
cd django_project && gunicorn veo31.wsgi:application
```

## 📱 Usage

### 1. Access the Application
Open your browser and navigate to `http://localhost:3000`

### 2. Login
Use your WordPress credentials to log in to the platform

### 3. Create Videos

#### Dashboard
- Click "Create Video" to generate AI videos from text stories
- Access tutorial links for guidance

#### Video Editor
- Click "Create Blank Video" to start with a blank canvas
- Upload images and add text for video generation

#### Video Series
- Choose from different video types (faceless, UGC, gameplay, etc.)
- Enter series topics and configure settings
- Generate multiple videos automatically

### 4. Schedule Releases
- Go to Release Calendar
- Schedule videos for automatic posting to social media
- Configure posting times and platforms

### 5. Export Videos
- Access the Export module
- Download completed videos
- Share videos directly to social media

## 🔧 Configuration

### Google Cloud Setup
1. Create a Google Cloud Project
2. Enable Cloud Storage API
3. Create a service account and download credentials
4. Create a storage bucket for videos

### VEO3 API Setup
1. Sign up for VEO3 API access
2. Get your API key
3. Configure the API endpoint

### Social Media APIs
1. **YouTube**: Create OAuth 2.0 credentials
2. **Instagram**: Set up Instagram Basic Display API
3. **TikTok**: Configure TikTok for Developers account

## 📊 Monitoring and Analytics

### Health Checks
The application includes automatic health checks for:
- Database connectivity
- Redis connectivity
- VEO3 API status
- Social media API status

### Analytics
- Video creation statistics
- User engagement metrics
- Social media performance
- AI model performance tracking

## 🔒 Security

### Authentication
- JWT token-based authentication
- WordPress integration for existing users
- Rate limiting on API endpoints
- Secure session management

### Data Protection
- Encrypted data transmission
- Secure file uploads
- Access control and permissions
- Audit logging

## 🧪 Testing

### Frontend Tests
```bash
npm test
```

### Backend Tests
```bash
cd django_project
python manage.py test
```

### Integration Tests
```bash
npm run test:integration
```

## 📈 Performance

### Optimization Features
- Redis caching for frequently accessed data
- CDN integration for static assets
- Database query optimization
- Background task processing
- Image and video compression

### Scalability
- Horizontal scaling support
- Load balancing ready
- Microservices architecture
- Cloud-native deployment

## 🐛 Troubleshooting

### Common Issues

#### Database Connection Errors
- Verify PostgreSQL is running
- Check database credentials in `.env`
- Ensure database exists

#### Redis Connection Issues
- Start Redis server: `redis-server`
- Check Redis configuration
- Verify Redis port and host

#### VEO3 API Errors
- Verify API key is correct
- Check API endpoint configuration
- Ensure sufficient API credits

#### File Upload Issues
- Check file size limits
- Verify Google Cloud credentials
- Ensure storage bucket exists

### Logs
- Application logs: `logs/app.log`
- Django logs: `django_project/logs/django.log`
- Error logs: `logs/error.log`

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests
5. Submit a pull request

## 📄 License

This project is licensed under the MIT License - see the LICENSE file for details.

## 🆘 Support

For support and questions:
- Create an issue on GitHub
- Check the documentation
- Contact the development team

## 🔄 Updates

### Version History
- **v1.0.0**: Initial release with core video creation features
- **v1.1.0**: Added social media integration
- **v1.2.0**: Enhanced analytics and reporting

### Upcoming Features
- Advanced video editing tools
- More AI model integrations
- Enhanced analytics dashboard
- Mobile application

---

**VEO31** - Empowering creators with AI-driven video generation technology.
