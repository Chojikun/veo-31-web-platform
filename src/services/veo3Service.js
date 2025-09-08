const axios = require('axios');
const { Storage } = require('@google-cloud/storage');
const { logAIModelPerformance } = require('../database/mongodb');
const { setVideoStatus, getVideoStatus } = require('../database/redis');

// VEO3 API configuration
const VEO3_API_URL = process.env.VEO3_API_URL || 'https://api.veo3.com/v1';
const VEO3_API_KEY = process.env.VEO3_API_KEY;

// Google Cloud Storage configuration
const storage = new Storage({
    projectId: process.env.GOOGLE_CLOUD_PROJECT_ID,
    keyFilename: process.env.GOOGLE_APPLICATION_CREDENTIALS
});

const bucketName = process.env.GOOGLE_CLOUD_BUCKET_NAME || 'veo31-videos';
const bucket = storage.bucket(bucketName);

// VEO3 API client
const veo3Client = axios.create({
    baseURL: VEO3_API_URL,
    headers: {
        'Authorization': `Bearer ${VEO3_API_KEY}`,
        'Content-Type': 'application/json'
    },
    timeout: 300000 // 5 minutes timeout for video generation
});

// Create video from story and image
async function createVideoFromStory(userId, storyText, imageFile = null) {
    const requestId = generateRequestId();
    
    try {
        // Log start of processing
        await setVideoStatus(requestId, 'processing', {
            step: 'initializing',
            progress: 0,
            storyText,
            hasImage: !!imageFile
        });

        // Upload image to GCS if provided
        let imageUrl = null;
        if (imageFile) {
            imageUrl = await uploadImageToGCS(imageFile, userId, requestId);
            await setVideoStatus(requestId, 'processing', {
                step: 'image_uploaded',
                progress: 20,
                imageUrl
            });
        }

        // Prepare VEO3 API request
        const veo3Request = {
            prompt: storyText,
            image_url: imageUrl,
            duration: 60, // Default duration
            quality: 'high',
            style: 'cinematic',
            voice: 'natural',
            music: 'auto'
        };

        await setVideoStatus(requestId, 'processing', {
            step: 'api_request_sent',
            progress: 40,
            veo3Request
        });

        // Call VEO3 API
        const response = await veo3Client.post('/videos/create', veo3Request);
        
        const videoData = response.data;
        
        await setVideoStatus(requestId, 'processing', {
            step: 'video_generated',
            progress: 80,
            videoUrl: videoData.video_url,
            thumbnailUrl: videoData.thumbnail_url
        });

        // Download and upload to GCS
        const gcsVideoUrl = await downloadAndUploadToGCS(
            videoData.video_url,
            userId,
            requestId,
            'video'
        );
        
        const gcsThumbnailUrl = await downloadAndUploadToGCS(
            videoData.thumbnail_url,
            userId,
            requestId,
            'thumbnail'
        );

        // Log AI model performance
        await logAIModelPerformance({
            modelName: 'veo3',
            version: '1.0',
            requestId,
            userId,
            inputData: {
                storyText,
                imageUrl,
                parameters: veo3Request
            },
            outputData: {
                videoUrl: gcsVideoUrl,
                thumbnailUrl: gcsThumbnailUrl,
                duration: videoData.duration,
                quality: videoData.quality
            },
            performance: {
                processingTime: Date.now() - requestId,
                success: true,
                qualityScore: videoData.quality_score || 0.8
            }
        });

        await setVideoStatus(requestId, 'completed', {
            step: 'completed',
            progress: 100,
            videoUrl: gcsVideoUrl,
            thumbnailUrl: gcsThumbnailUrl,
            duration: videoData.duration,
            fileSize: videoData.file_size
        });

        return {
            videoId: requestId,
            videoUrl: gcsVideoUrl,
            thumbnailUrl: gcsThumbnailUrl,
            duration: videoData.duration,
            status: 'completed'
        };

    } catch (error) {
        console.error('VEO3 video creation error:', error);
        
        await setVideoStatus(requestId, 'failed', {
            step: 'failed',
            progress: 0,
            error: error.message
        });

        // Log failed performance
        await logAIModelPerformance({
            modelName: 'veo3',
            version: '1.0',
            requestId,
            userId,
            inputData: {
                storyText,
                imageUrl,
                parameters: {}
            },
            outputData: {},
            performance: {
                processingTime: Date.now() - requestId,
                success: false,
                error: error.message
            }
        });

        throw error;
    }
}

// Create blank video from image
async function createBlankVideo(userId, imageFile, videoText) {
    const requestId = generateRequestId();
    
    try {
        await setVideoStatus(requestId, 'processing', {
            step: 'initializing',
            progress: 0,
            videoText,
            hasImage: true
        });

        // Upload image to GCS
        const imageUrl = await uploadImageToGCS(imageFile, userId, requestId);
        
        await setVideoStatus(requestId, 'processing', {
            step: 'image_uploaded',
            progress: 30,
            imageUrl
        });

        // Prepare VEO3 API request for blank video
        const veo3Request = {
            image_url: imageUrl,
            prompt: videoText,
            video_type: 'blank',
            duration: 30,
            quality: 'high',
            style: 'minimal',
            voice: 'natural',
            music: 'none'
        };

        await setVideoStatus(requestId, 'processing', {
            step: 'api_request_sent',
            progress: 50,
            veo3Request
        });

        // Call VEO3 API
        const response = await veo3Client.post('/videos/create-blank', veo3Request);
        
        const videoData = response.data;

        await setVideoStatus(requestId, 'processing', {
            step: 'video_generated',
            progress: 80,
            videoUrl: videoData.video_url,
            thumbnailUrl: videoData.thumbnail_url
        });

        // Download and upload to GCS
        const gcsVideoUrl = await downloadAndUploadToGCS(
            videoData.video_url,
            userId,
            requestId,
            'video'
        );
        
        const gcsThumbnailUrl = await downloadAndUploadToGCS(
            videoData.thumbnail_url,
            userId,
            requestId,
            'thumbnail'
        );

        // Log AI model performance
        await logAIModelPerformance({
            modelName: 'veo3',
            version: '1.0',
            requestId,
            userId,
            inputData: {
                imageUrl,
                videoText,
                parameters: veo3Request
            },
            outputData: {
                videoUrl: gcsVideoUrl,
                thumbnailUrl: gcsThumbnailUrl,
                duration: videoData.duration,
                quality: videoData.quality
            },
            performance: {
                processingTime: Date.now() - requestId,
                success: true,
                qualityScore: videoData.quality_score || 0.8
            }
        });

        await setVideoStatus(requestId, 'completed', {
            step: 'completed',
            progress: 100,
            videoUrl: gcsVideoUrl,
            thumbnailUrl: gcsThumbnailUrl,
            duration: videoData.duration,
            fileSize: videoData.file_size
        });

        return {
            videoId: requestId,
            videoUrl: gcsVideoUrl,
            thumbnailUrl: gcsThumbnailUrl,
            duration: videoData.duration,
            status: 'completed'
        };

    } catch (error) {
        console.error('VEO3 blank video creation error:', error);
        
        await setVideoStatus(requestId, 'failed', {
            step: 'failed',
            progress: 0,
            error: error.message
        });

        throw error;
    }
}

// Create video series
async function createVideoSeries(userId, seriesData) {
    const seriesId = generateRequestId();
    const videos = [];
    
    try {
        const { type, topics, duration, scripts, voice, imageFile } = seriesData;
        
        await setVideoStatus(seriesId, 'processing', {
            step: 'series_initializing',
            progress: 0,
            seriesType: type,
            topics,
            duration
        });

        // Upload series image if provided
        let imageUrl = null;
        if (imageFile) {
            imageUrl = await uploadImageToGCS(imageFile, userId, seriesId);
        }

        // Parse topics into individual video prompts
        const videoPrompts = parseTopicsToPrompts(topics, type);
        
        await setVideoStatus(seriesId, 'processing', {
            step: 'prompts_generated',
            progress: 20,
            videoCount: videoPrompts.length
        });

        // Create videos for each prompt
        for (let i = 0; i < videoPrompts.length; i++) {
            const prompt = videoPrompts[i];
            const videoId = `${seriesId}_${i + 1}`;
            
            await setVideoStatus(seriesId, 'processing', {
                step: `creating_video_${i + 1}`,
                progress: 20 + (60 * (i + 1) / videoPrompts.length),
                currentVideo: i + 1,
                totalVideos: videoPrompts.length
            });

            try {
                const videoResult = await createVideoFromStory(userId, prompt, imageFile);
                videos.push({
                    videoId,
                    ...videoResult,
                    prompt
                });
            } catch (error) {
                console.error(`Error creating video ${i + 1}:`, error);
                videos.push({
                    videoId,
                    status: 'failed',
                    error: error.message,
                    prompt
                });
            }
        }

        await setVideoStatus(seriesId, 'completed', {
            step: 'series_completed',
            progress: 100,
            videos: videos.map(v => ({ id: v.videoId, status: v.status }))
        });

        return {
            seriesId,
            videos,
            status: 'completed'
        };

    } catch (error) {
        console.error('VEO3 video series creation error:', error);
        
        await setVideoStatus(seriesId, 'failed', {
            step: 'failed',
            progress: 0,
            error: error.message
        });

        throw error;
    }
}

// Upload image to Google Cloud Storage
async function uploadImageToGCS(imageFile, userId, requestId) {
    try {
        const fileName = `images/${userId}/${requestId}_${Date.now()}.jpg`;
        const file = bucket.file(fileName);
        
        const stream = file.createWriteStream({
            metadata: {
                contentType: imageFile.mimetype,
            },
            resumable: false
        });

        return new Promise((resolve, reject) => {
            stream.on('error', (err) => {
                reject(err);
            });

            stream.on('finish', async () => {
                // Make the file public
                await file.makePublic();
                const publicUrl = `https://storage.googleapis.com/${bucketName}/${fileName}`;
                resolve(publicUrl);
            });

            // Write the file
            stream.end(imageFile.buffer);
        });
    } catch (error) {
        console.error('GCS upload error:', error);
        throw error;
    }
}

// Download and upload to GCS
async function downloadAndUploadToGCS(url, userId, requestId, type) {
    try {
        // Download the file
        const response = await axios({
            method: 'GET',
            url: url,
            responseType: 'stream'
        });

        const fileName = `${type}s/${userId}/${requestId}_${Date.now()}.${type === 'video' ? 'mp4' : 'jpg'}`;
        const file = bucket.file(fileName);
        
        const stream = file.createWriteStream({
            metadata: {
                contentType: response.headers['content-type'],
            },
            resumable: false
        });

        return new Promise((resolve, reject) => {
            stream.on('error', (err) => {
                reject(err);
            });

            stream.on('finish', async () => {
                // Make the file public
                await file.makePublic();
                const publicUrl = `https://storage.googleapis.com/${bucketName}/${fileName}`;
                resolve(publicUrl);
            });

            // Pipe the response to the file
            response.data.pipe(stream);
        });
    } catch (error) {
        console.error('Download and upload error:', error);
        throw error;
    }
}

// Parse topics to video prompts
function parseTopicsToPrompts(topics, seriesType) {
    const topicList = topics.split('\n').filter(topic => topic.trim());
    
    const prompts = topicList.map(topic => {
        switch (seriesType) {
            case 'faceless':
                return `Create a faceless video about: ${topic}`;
            case 'ugc':
                return `Create a user-generated content style video about: ${topic}`;
            case 'gameplay':
                return `Create a gameplay video about: ${topic}`;
            case 'ugc-ads':
                return `Create a UGC advertisement video about: ${topic}`;
            case 'italian-brainrot':
                return `Create an Italian brainrot style video about: ${topic}`;
            case 'pov':
                return `Create a point-of-view video about: ${topic}`;
            default:
                return `Create a video about: ${topic}`;
        }
    });
    
    return prompts;
}

// Generate unique request ID
function generateRequestId() {
    return `veo3_${Date.now()}_${Math.random().toString(36).substr(2, 9)}`;
}

// Get video status
async function getVideoProcessingStatus(videoId) {
    try {
        const status = await getVideoStatus(videoId);
        return status;
    } catch (error) {
        console.error('Error getting video status:', error);
        throw error;
    }
}

// Cancel video processing
async function cancelVideoProcessing(videoId) {
    try {
        await setVideoStatus(videoId, 'cancelled', {
            step: 'cancelled',
            progress: 0,
            cancelledAt: new Date().toISOString()
        });
        
        // Note: VEO3 API might not support cancellation, this is just for our tracking
        return { success: true, message: 'Video processing cancelled' };
    } catch (error) {
        console.error('Error cancelling video processing:', error);
        throw error;
    }
}

// Get VEO3 API health status
async function getVEO3Health() {
    try {
        const response = await veo3Client.get('/health');
        return response.data;
    } catch (error) {
        console.error('VEO3 health check error:', error);
        throw error;
    }
}

module.exports = {
    createVideoFromStory,
    createBlankVideo,
    createVideoSeries,
    getVideoProcessingStatus,
    cancelVideoProcessing,
    getVEO3Health,
    uploadImageToGCS,
    downloadAndUploadToGCS
};
