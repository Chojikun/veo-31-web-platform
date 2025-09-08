const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const path = require('path');
const dotenv = require('dotenv');
const { createServer } = require('http');
const { Server } = require('socket.io');

// Load environment variables
dotenv.config();

// Import routes
const authRoutes = require('./src/routes/auth');
const videoRoutes = require('./src/routes/videos');
const dashboardRoutes = require('./src/routes/dashboard');
const editorRoutes = require('./src/routes/editor');
const seriesRoutes = require('./src/routes/series');
const releaseRoutes = require('./src/routes/release');
const exportRoutes = require('./src/routes/export');
const settingsRoutes = require('./src/routes/settings');
const socialRoutes = require('./src/routes/social');

// Import middleware
const { authenticateToken } = require('./src/middleware/auth');
const { errorHandler } = require('./src/middleware/errorHandler');

// Import database connections
const { connectPostgres } = require('./src/database/postgres');
const { connectMongoDB } = require('./src/database/mongodb');
const { connectRedis } = require('./src/database/redis');

// Import cron jobs
const { initCronJobs } = require('./src/services/cronJobs');

const app = express();
const server = createServer(app);
const io = new Server(server, {
  cors: {
    origin: process.env.CORS_ORIGIN || "http://localhost:3000",
    methods: ["GET", "POST"]
  }
});

// Middleware
app.use(helmet());
app.use(cors({
  origin: process.env.CORS_ORIGIN || "http://localhost:3000",
  credentials: true
}));
app.use(express.json({ limit: '100mb' }));
app.use(express.urlencoded({ extended: true, limit: '100mb' }));

// Static files
app.use(express.static(path.join(__dirname, 'dist')));

// API Routes
app.use('/api/auth', authRoutes);
app.use('/api/videos', authenticateToken, videoRoutes);
app.use('/api/dashboard', authenticateToken, dashboardRoutes);
app.use('/api/editor', authenticateToken, editorRoutes);
app.use('/api/series', authenticateToken, seriesRoutes);
app.use('/api/release', authenticateToken, releaseRoutes);
app.use('/api/export', authenticateToken, exportRoutes);
app.use('/api/settings', authenticateToken, settingsRoutes);
app.use('/api/social', authenticateToken, socialRoutes);

// Health check endpoint
app.get('/api/health', (req, res) => {
  res.json({ status: 'OK', timestamp: new Date().toISOString() });
});

// Serve frontend for all other routes
app.get('*', (req, res) => {
  res.sendFile(path.join(__dirname, 'dist', 'index.html'));
});

// Error handling middleware
app.use(errorHandler);

// Socket.IO connection handling
io.on('connection', (socket) => {
  console.log('User connected:', socket.id);
  
  socket.on('join-room', (roomId) => {
    socket.join(roomId);
    console.log(`User ${socket.id} joined room ${roomId}`);
  });
  
  socket.on('video-progress', (data) => {
    socket.to(data.roomId).emit('video-update', data);
  });
  
  socket.on('disconnect', () => {
    console.log('User disconnected:', socket.id);
  });
});

// Initialize database connections
async function initializeApp() {
  try {
    // Connect to databases
    await connectPostgres();
    await connectMongoDB();
    await connectRedis();
    
    // Initialize cron jobs
    initCronJobs();
    
    const PORT = process.env.PORT || 3000;
    server.listen(PORT, () => {
      console.log(`🚀 Server running on port ${PORT}`);
      console.log(`📊 Environment: ${process.env.NODE_ENV}`);
      console.log(`🔗 Frontend: http://localhost:${PORT}`);
      console.log(`🔗 API: http://localhost:${PORT}/api`);
    });
  } catch (error) {
    console.error('Failed to initialize app:', error);
    process.exit(1);
  }
}

// Handle graceful shutdown
process.on('SIGTERM', () => {
  console.log('SIGTERM received, shutting down gracefully');
  server.close(() => {
    console.log('Process terminated');
  });
});

process.on('SIGINT', () => {
  console.log('SIGINT received, shutting down gracefully');
  server.close(() => {
    console.log('Process terminated');
  });
});

// Start the application
initializeApp();

module.exports = { app, server, io };
