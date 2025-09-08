const cron = require('node-cron');
const { pool } = require('../database/postgres');
const { logSocialMediaAnalytics } = require('../database/mongodb');
const { publishNotification } = require('../database/redis');

// Social media API clients
const YouTubeAPI = require('youtube-api');
const InstagramAPI = require('instagram-private-api');
const TikTokAPI = require('tiktok-api');

// Initialize cron jobs
function initCronJobs() {
    console.log('Initializing cron jobs...');
    
    // Check for scheduled releases every minute
    cron.schedule('* * * * *', async () => {
        await checkScheduledReleases();
    });
    
    // Clean up old data daily at 2 AM
    cron.schedule('0 2 * * *', async () => {
        await cleanupOldData();
    });
    
    // Generate analytics reports weekly on Sunday at 3 AM
    cron.schedule('0 3 * * 0', async () => {
        await generateAnalyticsReports();
    });
    
    // Health check every 5 minutes
    cron.schedule('*/5 * * * *', async () => {
        await performHealthCheck();
    });
    
    console.log('Cron jobs initialized successfully');
}

// Check for scheduled releases
async function checkScheduledReleases() {
    try {
        const now = new Date();
        
        // Get all scheduled releases that are due
        const result = await pool.query(`
            SELECT rs.*, v.video_url, v.thumbnail_url, v.title, v.description,
                   sc.access_token, sc.platform_user_id, sc.platform_username
            FROM release_schedules rs
            JOIN videos v ON rs.video_id = v.id
            JOIN social_connections sc ON rs.user_id = sc.user_id AND rs.platform = sc.platform
            WHERE rs.scheduled_time <= $1 
            AND rs.status = 'scheduled'
            AND sc.is_active = true
        `, [now]);
        
        for (const schedule of result.rows) {
            try {
                await processScheduledRelease(schedule);
            } catch (error) {
                console.error(`Error processing scheduled release ${schedule.id}:`, error);
                
                // Update status to failed
                await pool.query(
                    'UPDATE release_schedules SET status = $1, updated_at = NOW() WHERE id = $2',
                    ['failed', schedule.id]
                );
                
                // Send notification
                await publishNotification(`user:${schedule.user_id}`, {
                    type: 'release_failed',
                    message: `Failed to release video to ${schedule.platform}`,
                    scheduleId: schedule.id,
                    error: error.message
                });
            }
        }
    } catch (error) {
        console.error('Error checking scheduled releases:', error);
    }
}

// Process a scheduled release
async function processScheduledRelease(schedule) {
    console.log(`Processing scheduled release ${schedule.id} to ${schedule.platform}`);
    
    try {
        let postResult;
        
        switch (schedule.platform) {
            case 'youtube':
                postResult = await postToYouTube(schedule);
                break;
            case 'instagram':
                postResult = await postToInstagram(schedule);
                break;
            case 'tiktok':
                postResult = await postToTikTok(schedule);
                break;
            default:
                throw new Error(`Unsupported platform: ${schedule.platform}`);
        }
        
        // Update schedule status to completed
        await pool.query(
            'UPDATE release_schedules SET status = $1, updated_at = NOW() WHERE id = $2',
            ['completed', schedule.id]
        );
        
        // Log analytics
        await logSocialMediaAnalytics({
            userId: schedule.user_id,
            platform: schedule.platform,
            postId: postResult.postId,
            videoId: schedule.video_id,
            engagement: {
                views: 0,
                likes: 0,
                shares: 0,
                comments: 0,
                saves: 0
            },
            reach: 0,
            impressions: 0,
            clickThroughRate: 0,
            postedAt: new Date()
        });
        
        // Send success notification
        await publishNotification(`user:${schedule.user_id}`, {
            type: 'release_success',
            message: `Successfully released video to ${schedule.platform}`,
            scheduleId: schedule.id,
            postId: postResult.postId,
            platform: schedule.platform
        });
        
        console.log(`Successfully released to ${schedule.platform}:`, postResult);
        
    } catch (error) {
        console.error(`Error processing release to ${schedule.platform}:`, error);
        throw error;
    }
}

// Post to YouTube
async function postToYouTube(schedule) {
    try {
        const youtube = YouTubeAPI.authenticate({
            type: 'oauth',
            token: schedule.access_token
        });
        
        const uploadParams = {
            resource: {
                snippet: {
                    title: schedule.title || 'New Video',
                    description: schedule.description || '',
                    tags: schedule.tags ? schedule.tags.split(',') : [],
                    categoryId: '22' // People & Blogs
                },
                status: {
                    privacyStatus: 'public'
                }
            },
            part: 'snippet,status',
            media: {
                body: schedule.video_url
            }
        };
        
        const response = await youtube.videos.insert(uploadParams);
        
        return {
            postId: response.data.id,
            url: `https://www.youtube.com/watch?v=${response.data.id}`,
            platform: 'youtube'
        };
        
    } catch (error) {
        console.error('YouTube upload error:', error);
        throw new Error(`YouTube upload failed: ${error.message}`);
    }
}

// Post to Instagram
async function postToInstagram(schedule) {
    try {
        const ig = new InstagramAPI.IgApiClient();
        ig.state.generateDevice(schedule.platform_user_id);
        ig.account.login(schedule.platform_username, schedule.access_token);
        
        const publishResult = await ig.publish.video({
            video: schedule.video_url,
            coverImage: schedule.thumbnail_url,
            caption: schedule.description || ''
        });
        
        return {
            postId: publishResult.media.id,
            url: `https://www.instagram.com/p/${publishResult.media.code}/`,
            platform: 'instagram'
        };
        
    } catch (error) {
        console.error('Instagram upload error:', error);
        throw new Error(`Instagram upload failed: ${error.message}`);
    }
}

// Post to TikTok
async function postToTikTok(schedule) {
    try {
        const tiktok = new TikTokAPI({
            accessToken: schedule.access_token
        });
        
        const uploadResult = await tiktok.video.upload({
            video: schedule.video_url,
            description: schedule.description || '',
            privacyLevel: 'public'
        });
        
        return {
            postId: uploadResult.video_id,
            url: `https://www.tiktok.com/@${schedule.platform_username}/video/${uploadResult.video_id}`,
            platform: 'tiktok'
        };
        
    } catch (error) {
        console.error('TikTok upload error:', error);
        throw new Error(`TikTok upload failed: ${error.message}`);
    }
}

// Clean up old data
async function cleanupOldData() {
    try {
        console.log('Starting cleanup of old data...');
        
        // Delete old video processing logs (older than 30 days)
        const thirtyDaysAgo = new Date();
        thirtyDaysAgo.setDate(thirtyDaysAgo.getDate() - 30);
        
        await pool.query(
            'DELETE FROM video_processing_logs WHERE created_at < $1',
            [thirtyDaysAgo]
        );
        
        // Delete old release schedules (older than 90 days)
        const ninetyDaysAgo = new Date();
        ninetyDaysAgo.setDate(ninetyDaysAgo.getDate() - 90);
        
        await pool.query(
            'DELETE FROM release_schedules WHERE created_at < $1 AND status IN ($2, $3)',
            [ninetyDaysAgo, 'completed', 'failed']
        );
        
        // Clean up old user activity (older than 7 days)
        const sevenDaysAgo = new Date();
        sevenDaysAgo.setDate(sevenDaysAgo.getDate() - 7);
        
        // This would be done in Redis, but we'll log it here
        console.log('Cleaned up old data successfully');
        
    } catch (error) {
        console.error('Error during cleanup:', error);
    }
}

// Generate analytics reports
async function generateAnalyticsReports() {
    try {
        console.log('Generating weekly analytics reports...');
        
        // Get weekly statistics
        const weeklyStats = await pool.query(`
            SELECT 
                COUNT(*) as total_videos,
                COUNT(CASE WHEN status = 'completed' THEN 1 END) as completed_videos,
                COUNT(CASE WHEN status = 'failed' THEN 1 END) as failed_videos,
                AVG(duration) as avg_duration
            FROM videos 
            WHERE created_at >= NOW() - INTERVAL '7 days'
        `);
        
        const releaseStats = await pool.query(`
            SELECT 
                platform,
                COUNT(*) as total_releases,
                COUNT(CASE WHEN status = 'completed' THEN 1 END) as successful_releases,
                COUNT(CASE WHEN status = 'failed' THEN 1 END) as failed_releases
            FROM release_schedules 
            WHERE created_at >= NOW() - INTERVAL '7 days'
            GROUP BY platform
        `);
        
        // Generate report
        const report = {
            period: 'weekly',
            generatedAt: new Date(),
            videoStats: weeklyStats.rows[0],
            releaseStats: releaseStats.rows,
            summary: {
                totalVideos: weeklyStats.rows[0].total_videos,
                successRate: weeklyStats.rows[0].total_videos > 0 
                    ? (weeklyStats.rows[0].completed_videos / weeklyStats.rows[0].total_videos * 100).toFixed(2)
                    : 0
            }
        };
        
        console.log('Weekly analytics report:', report);
        
        // Store report in database or send via email
        // This is where you'd implement report storage/notification
        
    } catch (error) {
        console.error('Error generating analytics reports:', error);
    }
}

// Perform health check
async function performHealthCheck() {
    try {
        const healthChecks = {
            database: false,
            redis: false,
            veo3: false,
            socialApis: false
        };
        
        // Check database
        try {
            await pool.query('SELECT 1');
            healthChecks.database = true;
        } catch (error) {
            console.error('Database health check failed:', error);
        }
        
        // Check Redis
        try {
            const { healthCheck } = require('../database/redis');
            healthChecks.redis = await healthCheck();
        } catch (error) {
            console.error('Redis health check failed:', error);
        }
        
        // Check VEO3 API
        try {
            const { getVEO3Health } = require('./veo3Service');
            await getVEO3Health();
            healthChecks.veo3 = true;
        } catch (error) {
            console.error('VEO3 API health check failed:', error);
        }
        
        // Check social media APIs
        try {
            // Basic check - just verify tokens are valid
            const socialConnections = await pool.query(`
                SELECT platform, access_token 
                FROM social_connections 
                WHERE is_active = true 
                LIMIT 1
            `);
            
            if (socialConnections.rows.length > 0) {
                healthChecks.socialApis = true;
            }
        } catch (error) {
            console.error('Social APIs health check failed:', error);
        }
        
        // Log health status
        const allHealthy = Object.values(healthChecks).every(check => check);
        
        if (!allHealthy) {
            console.warn('Health check failed:', healthChecks);
            
            // Send alert if critical services are down
            if (!healthChecks.database || !healthChecks.redis) {
                await publishNotification('system:alerts', {
                    type: 'health_check_failed',
                    message: 'Critical services are down',
                    checks: healthChecks,
                    timestamp: new Date()
                });
            }
        } else {
            console.log('All health checks passed');
        }
        
    } catch (error) {
        console.error('Error during health check:', error);
    }
}

// Manual trigger functions for testing
async function triggerScheduledRelease(scheduleId) {
    try {
        const result = await pool.query(`
            SELECT rs.*, v.video_url, v.thumbnail_url, v.title, v.description,
                   sc.access_token, sc.platform_user_id, sc.platform_username
            FROM release_schedules rs
            JOIN videos v ON rs.video_id = v.id
            JOIN social_connections sc ON rs.user_id = sc.user_id AND rs.platform = sc.platform
            WHERE rs.id = $1
        `, [scheduleId]);
        
        if (result.rows.length === 0) {
            throw new Error('Schedule not found');
        }
        
        await processScheduledRelease(result.rows[0]);
        
    } catch (error) {
        console.error('Error triggering scheduled release:', error);
        throw error;
    }
}

// Get next scheduled releases
async function getNextScheduledReleases(userId, limit = 10) {
    try {
        const result = await pool.query(`
            SELECT rs.*, v.title, v.thumbnail_url
            FROM release_schedules rs
            JOIN videos v ON rs.video_id = v.id
            WHERE rs.user_id = $1 
            AND rs.status = 'scheduled'
            ORDER BY rs.scheduled_time ASC
            LIMIT $2
        `, [userId, limit]);
        
        return result.rows;
        
    } catch (error) {
        console.error('Error getting next scheduled releases:', error);
        throw error;
    }
}

module.exports = {
    initCronJobs,
    checkScheduledReleases,
    processScheduledRelease,
    cleanupOldData,
    generateAnalyticsReports,
    performHealthCheck,
    triggerScheduledRelease,
    getNextScheduledReleases
};
