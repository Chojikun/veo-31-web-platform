const mongoose = require('mongoose');
const dotenv = require('dotenv');

dotenv.config();

// MongoDB connection string
const MONGODB_URI = process.env.MONGODB_URI || 'mongodb://localhost:27017/veo31_analytics';

// Connect to MongoDB
async function connectMongoDB() {
    try {
        await mongoose.connect(MONGODB_URI, {
            useNewUrlParser: true,
            useUnifiedTopology: true,
        });
        
        console.log('MongoDB connected successfully');
        
        // Initialize schemas
        initializeSchemas();
        
    } catch (error) {
        console.error('MongoDB connection error:', error);
        throw error;
    }
}

// Close MongoDB connection
async function closeMongoDB() {
    try {
        await mongoose.connection.close();
        console.log('MongoDB connection closed');
    } catch (error) {
        console.error('Error closing MongoDB connection:', error);
    }
}

// Define schemas
function initializeSchemas() {
    // Video Analytics Schema
    const videoAnalyticsSchema = new mongoose.Schema({
        videoId: { type: String, required: true },
        userId: { type: String, required: true },
        views: { type: Number, default: 0 },
        likes: { type: Number, default: 0 },
        shares: { type: Number, default: 0 },
        comments: { type: Number, default: 0 },
        watchTime: { type: Number, default: 0 },
        platform: { type: String, required: true },
        date: { type: Date, default: Date.now },
        metadata: {
            title: String,
            description: String,
            tags: [String],
            category: String
        }
    });

    // User Analytics Schema
    const userAnalyticsSchema = new mongoose.Schema({
        userId: { type: String, required: true },
        totalVideos: { type: Number, default: 0 },
        totalViews: { type: Number, default: 0 },
        totalLikes: { type: Number, default: 0 },
        totalShares: { type: Number, default: 0 },
        averageWatchTime: { type: Number, default: 0 },
        topPerformingVideo: String,
        lastActivity: { type: Date, default: Date.now },
        monthlyStats: [{
            month: String,
            videos: Number,
            views: Number,
            likes: Number,
            shares: Number
        }]
    });

    // Video Processing Log Schema
    const videoProcessingLogSchema = new mongoose.Schema({
        videoId: { type: String, required: true },
        userId: { type: String, required: true },
        status: { type: String, required: true },
        step: { type: String, required: true },
        progress: { type: Number, default: 0 },
        error: String,
        startTime: { type: Date, default: Date.now },
        endTime: Date,
        processingTime: Number,
        metadata: {
            storyText: String,
            imageUrl: String,
            videoUrl: String,
            duration: Number,
            fileSize: Number
        }
    });

    // Social Media Analytics Schema
    const socialMediaAnalyticsSchema = new mongoose.Schema({
        userId: { type: String, required: true },
        platform: { type: String, required: true },
        postId: { type: String, required: true },
        videoId: { type: String, required: true },
        engagement: {
            views: { type: Number, default: 0 },
            likes: { type: Number, default: 0 },
            shares: { type: Number, default: 0 },
            comments: { type: Number, default: 0 },
            saves: { type: Number, default: 0 }
        },
        reach: { type: Number, default: 0 },
        impressions: { type: Number, default: 0 },
        clickThroughRate: { type: Number, default: 0 },
        postedAt: { type: Date, default: Date.now },
        analytics: {
            demographics: {
                ageGroups: [{
                    range: String,
                    percentage: Number
                }],
                genders: [{
                    gender: String,
                    percentage: Number
                }],
                locations: [{
                    country: String,
                    percentage: Number
                }]
            },
            trafficSources: [{
                source: String,
                percentage: Number
            }],
            deviceTypes: [{
                device: String,
                percentage: Number
            }]
        }
    });

    // AI Model Performance Schema
    const aiModelPerformanceSchema = new mongoose.Schema({
        modelName: { type: String, required: true },
        version: { type: String, required: true },
        requestId: { type: String, required: true },
        userId: { type: String, required: true },
        inputData: {
            storyText: String,
            imageUrl: String,
            parameters: Object
        },
        outputData: {
            videoUrl: String,
            thumbnailUrl: String,
            duration: Number,
            quality: String
        },
        performance: {
            processingTime: Number,
            success: Boolean,
            error: String,
            qualityScore: Number
        },
        timestamp: { type: Date, default: Date.now }
    });

    // Create models
    const VideoAnalytics = mongoose.model('VideoAnalytics', videoAnalyticsSchema);
    const UserAnalytics = mongoose.model('UserAnalytics', userAnalyticsSchema);
    const VideoProcessingLog = mongoose.model('VideoProcessingLog', videoProcessingLogSchema);
    const SocialMediaAnalytics = mongoose.model('SocialMediaAnalytics', socialMediaAnalyticsSchema);
    const AIModelPerformance = mongoose.model('AIModelPerformance', aiModelPerformanceSchema);

    // Export models
    module.exports = {
        VideoAnalytics,
        UserAnalytics,
        VideoProcessingLog,
        SocialMediaAnalytics,
        AIModelPerformance
    };
}

// Analytics functions
async function logVideoAnalytics(data) {
    try {
        const VideoAnalytics = mongoose.model('VideoAnalytics');
        const analytics = new VideoAnalytics(data);
        await analytics.save();
        return analytics;
    } catch (error) {
        console.error('Error logging video analytics:', error);
        throw error;
    }
}

async function logUserAnalytics(data) {
    try {
        const UserAnalytics = mongoose.model('UserAnalytics');
        const analytics = new UserAnalytics(data);
        await analytics.save();
        return analytics;
    } catch (error) {
        console.error('Error logging user analytics:', error);
        throw error;
    }
}

async function logVideoProcessing(data) {
    try {
        const VideoProcessingLog = mongoose.model('VideoProcessingLog');
        const log = new VideoProcessingLog(data);
        await log.save();
        return log;
    } catch (error) {
        console.error('Error logging video processing:', error);
        throw error;
    }
}

async function logSocialMediaAnalytics(data) {
    try {
        const SocialMediaAnalytics = mongoose.model('SocialMediaAnalytics');
        const analytics = new SocialMediaAnalytics(data);
        await analytics.save();
        return analytics;
    } catch (error) {
        console.error('Error logging social media analytics:', error);
        throw error;
    }
}

async function logAIModelPerformance(data) {
    try {
        const AIModelPerformance = mongoose.model('AIModelPerformance');
        const performance = new AIModelPerformance(data);
        await performance.save();
        return performance;
    } catch (error) {
        console.error('Error logging AI model performance:', error);
        throw error;
    }
}

// Query functions
async function getVideoAnalytics(videoId, userId) {
    try {
        const VideoAnalytics = mongoose.model('VideoAnalytics');
        return await VideoAnalytics.find({ videoId, userId }).sort({ date: -1 });
    } catch (error) {
        console.error('Error getting video analytics:', error);
        throw error;
    }
}

async function getUserAnalytics(userId) {
    try {
        const UserAnalytics = mongoose.model('UserAnalytics');
        return await UserAnalytics.findOne({ userId });
    } catch (error) {
        console.error('Error getting user analytics:', error);
        throw error;
    }
}

async function getVideoProcessingLog(videoId) {
    try {
        const VideoProcessingLog = mongoose.model('VideoProcessingLog');
        return await VideoProcessingLog.find({ videoId }).sort({ timestamp: -1 });
    } catch (error) {
        console.error('Error getting video processing log:', error);
        throw error;
    }
}

module.exports = {
    connectMongoDB,
    closeMongoDB,
    logVideoAnalytics,
    logUserAnalytics,
    logVideoProcessing,
    logSocialMediaAnalytics,
    logAIModelPerformance,
    getVideoAnalytics,
    getUserAnalytics,
    getVideoProcessingLog
};
