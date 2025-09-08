const redis = require('redis');
const dotenv = require('dotenv');

dotenv.config();

// Redis client configuration
const redisConfig = {
    host: process.env.REDIS_HOST || 'localhost',
    port: process.env.REDIS_PORT || 6379,
    password: process.env.REDIS_PASSWORD || null,
    retry_strategy: function(options) {
        if (options.error && options.error.code === 'ECONNREFUSED') {
            // End reconnecting on a specific error and flush all commands with a individual error
            return new Error('The server refused the connection');
        }
        if (options.total_retry_time > 1000 * 60 * 60) {
            // End reconnecting after a specific timeout and flush all commands with a individual error
            return new Error('Retry time exhausted');
        }
        if (options.attempt > 10) {
            // End reconnecting with built in error
            return undefined;
        }
        // Reconnect after
        return Math.min(options.attempt * 100, 3000);
    }
};

// Create Redis client
const client = redis.createClient(redisConfig);

// Connect to Redis
async function connectRedis() {
    try {
        await client.connect();
        console.log('Redis connected successfully');
        
        // Test connection
        await client.ping();
        console.log('Redis ping successful');
        
    } catch (error) {
        console.error('Redis connection error:', error);
        throw error;
    }
}

// Close Redis connection
async function closeRedis() {
    try {
        await client.quit();
        console.log('Redis connection closed');
    } catch (error) {
        console.error('Error closing Redis connection:', error);
    }
}

// Session management functions
async function setSession(sessionId, userData, ttl = 3600) {
    try {
        await client.setEx(`session:${sessionId}`, ttl, JSON.stringify(userData));
        return true;
    } catch (error) {
        console.error('Error setting session:', error);
        throw error;
    }
}

async function getSession(sessionId) {
    try {
        const sessionData = await client.get(`session:${sessionId}`);
        return sessionData ? JSON.parse(sessionData) : null;
    } catch (error) {
        console.error('Error getting session:', error);
        throw error;
    }
}

async function deleteSession(sessionId) {
    try {
        await client.del(`session:${sessionId}`);
        return true;
    } catch (error) {
        console.error('Error deleting session:', error);
        throw error;
    }
}

// Cache functions
async function setCache(key, data, ttl = 3600) {
    try {
        await client.setEx(key, ttl, JSON.stringify(data));
        return true;
    } catch (error) {
        console.error('Error setting cache:', error);
        throw error;
    }
}

async function getCache(key) {
    try {
        const cachedData = await client.get(key);
        return cachedData ? JSON.parse(cachedData) : null;
    } catch (error) {
        console.error('Error getting cache:', error);
        throw error;
    }
}

async function deleteCache(key) {
    try {
        await client.del(key);
        return true;
    } catch (error) {
        console.error('Error deleting cache:', error);
        throw error;
    }
}

async function clearCache(pattern = '*') {
    try {
        const keys = await client.keys(pattern);
        if (keys.length > 0) {
            await client.del(keys);
        }
        return keys.length;
    } catch (error) {
        console.error('Error clearing cache:', error);
        throw error;
    }
}

// Rate limiting functions
async function incrementRateLimit(key, ttl = 3600) {
    try {
        const current = await client.incr(key);
        if (current === 1) {
            await client.expire(key, ttl);
        }
        return current;
    } catch (error) {
        console.error('Error incrementing rate limit:', error);
        throw error;
    }
}

async function getRateLimit(key) {
    try {
        const current = await client.get(key);
        return current ? parseInt(current) : 0;
    } catch (error) {
        console.error('Error getting rate limit:', error);
        throw error;
    }
}

// Video processing queue functions
async function addToProcessingQueue(videoId, data) {
    try {
        await client.lPush('video_processing_queue', JSON.stringify({
            videoId,
            data,
            timestamp: Date.now()
        }));
        return true;
    } catch (error) {
        console.error('Error adding to processing queue:', error);
        throw error;
    }
}

async function getFromProcessingQueue() {
    try {
        const item = await client.rPop('video_processing_queue');
        return item ? JSON.parse(item) : null;
    } catch (error) {
        console.error('Error getting from processing queue:', error);
        throw error;
    }
}

async function getQueueLength() {
    try {
        return await client.lLen('video_processing_queue');
    } catch (error) {
        console.error('Error getting queue length:', error);
        throw error;
    }
}

// User activity tracking
async function trackUserActivity(userId, activity) {
    try {
        const key = `user_activity:${userId}`;
        const activityData = {
            ...activity,
            timestamp: Date.now()
        };
        
        await client.lPush(key, JSON.stringify(activityData));
        await client.lTrim(key, 0, 99); // Keep only last 100 activities
        await client.expire(key, 86400); // Expire after 24 hours
        
        return true;
    } catch (error) {
        console.error('Error tracking user activity:', error);
        throw error;
    }
}

async function getUserActivity(userId, limit = 10) {
    try {
        const key = `user_activity:${userId}`;
        const activities = await client.lRange(key, 0, limit - 1);
        return activities.map(activity => JSON.parse(activity));
    } catch (error) {
        console.error('Error getting user activity:', error);
        throw error;
    }
}

// Video status tracking
async function setVideoStatus(videoId, status, metadata = {}) {
    try {
        const key = `video_status:${videoId}`;
        const statusData = {
            status,
            metadata,
            timestamp: Date.now()
        };
        
        await client.setEx(key, 86400, JSON.stringify(statusData)); // Expire after 24 hours
        return true;
    } catch (error) {
        console.error('Error setting video status:', error);
        throw error;
    }
}

async function getVideoStatus(videoId) {
    try {
        const key = `video_status:${videoId}`;
        const statusData = await client.get(key);
        return statusData ? JSON.parse(statusData) : null;
    } catch (error) {
        console.error('Error getting video status:', error);
        throw error;
    }
}

// Real-time notifications
async function publishNotification(channel, message) {
    try {
        await client.publish(channel, JSON.stringify(message));
        return true;
    } catch (error) {
        console.error('Error publishing notification:', error);
        throw error;
    }
}

async function subscribeToNotifications(channel, callback) {
    try {
        const subscriber = client.duplicate();
        await subscriber.connect();
        await subscriber.subscribe(channel, (message) => {
            try {
                const parsedMessage = JSON.parse(message);
                callback(parsedMessage);
            } catch (error) {
                console.error('Error parsing notification message:', error);
            }
        });
        return subscriber;
    } catch (error) {
        console.error('Error subscribing to notifications:', error);
        throw error;
    }
}

// Analytics caching
async function cacheAnalytics(key, data, ttl = 3600) {
    try {
        await client.setEx(`analytics:${key}`, ttl, JSON.stringify(data));
        return true;
    } catch (error) {
        console.error('Error caching analytics:', error);
        throw error;
    }
}

async function getCachedAnalytics(key) {
    try {
        const data = await client.get(`analytics:${key}`);
        return data ? JSON.parse(data) : null;
    } catch (error) {
        console.error('Error getting cached analytics:', error);
        throw error;
    }
}

// Health check
async function healthCheck() {
    try {
        await client.ping();
        return true;
    } catch (error) {
        console.error('Redis health check failed:', error);
        return false;
    }
}

module.exports = {
    client,
    connectRedis,
    closeRedis,
    setSession,
    getSession,
    deleteSession,
    setCache,
    getCache,
    deleteCache,
    clearCache,
    incrementRateLimit,
    getRateLimit,
    addToProcessingQueue,
    getFromProcessingQueue,
    getQueueLength,
    trackUserActivity,
    getUserActivity,
    setVideoStatus,
    getVideoStatus,
    publishNotification,
    subscribeToNotifications,
    cacheAnalytics,
    getCachedAnalytics,
    healthCheck
};
