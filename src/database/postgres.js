const { Pool } = require('pg');
const dotenv = require('dotenv');

dotenv.config();

const pool = new Pool({
    host: process.env.POSTGRES_HOST || 'localhost',
    port: process.env.POSTGRES_PORT || 5432,
    database: process.env.POSTGRES_DB || 'veo31_videos',
    user: process.env.POSTGRES_USER || 'postgres',
    password: process.env.POSTGRES_PASSWORD || 'password',
    max: 20,
    idleTimeoutMillis: 30000,
    connectionTimeoutMillis: 2000,
});

// Test the connection
pool.on('connect', () => {
    console.log('Connected to PostgreSQL database');
});

pool.on('error', (err) => {
    console.error('Unexpected error on idle client', err);
    process.exit(-1);
});

// Initialize database tables
async function initializeTables() {
    try {
        // Users table
        await pool.query(`
            CREATE TABLE IF NOT EXISTS users (
                id SERIAL PRIMARY KEY,
                username VARCHAR(50) UNIQUE NOT NULL,
                email VARCHAR(100) UNIQUE NOT NULL,
                password_hash VARCHAR(255) NOT NULL,
                contact VARCHAR(100),
                avatar_url VARCHAR(255),
                subscription_level VARCHAR(20) DEFAULT 'free',
                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            )
        `);

        // Videos table
        await pool.query(`
            CREATE TABLE IF NOT EXISTS videos (
                id SERIAL PRIMARY KEY,
                user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
                title VARCHAR(255) NOT NULL,
                description TEXT,
                story_text TEXT,
                image_url VARCHAR(255),
                video_url VARCHAR(255),
                thumbnail_url VARCHAR(255),
                status VARCHAR(20) DEFAULT 'processing',
                duration INTEGER,
                file_size BIGINT,
                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            )
        `);

        // Video series table
        await pool.query(`
            CREATE TABLE IF NOT EXISTS video_series (
                id SERIAL PRIMARY KEY,
                user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
                title VARCHAR(255) NOT NULL,
                description TEXT,
                series_type VARCHAR(50) NOT NULL,
                topics TEXT,
                duration INTEGER,
                scripts TEXT,
                voice_selection VARCHAR(50),
                image_url VARCHAR(255),
                status VARCHAR(20) DEFAULT 'draft',
                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            )
        `);

        // Release schedules table
        await pool.query(`
            CREATE TABLE IF NOT EXISTS release_schedules (
                id SERIAL PRIMARY KEY,
                user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
                video_id INTEGER REFERENCES videos(id) ON DELETE CASCADE,
                platform VARCHAR(20) NOT NULL,
                scheduled_time TIMESTAMP NOT NULL,
                title VARCHAR(255),
                description TEXT,
                tags TEXT,
                status VARCHAR(20) DEFAULT 'scheduled',
                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            )
        `);

        // Social media connections table
        await pool.query(`
            CREATE TABLE IF NOT EXISTS social_connections (
                id SERIAL PRIMARY KEY,
                user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
                platform VARCHAR(20) NOT NULL,
                access_token VARCHAR(500),
                refresh_token VARCHAR(500),
                platform_user_id VARCHAR(100),
                platform_username VARCHAR(100),
                is_active BOOLEAN DEFAULT true,
                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                UNIQUE(user_id, platform)
            )
        `);

        // User settings table
        await pool.query(`
            CREATE TABLE IF NOT EXISTS user_settings (
                id SERIAL PRIMARY KEY,
                user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
                setting_key VARCHAR(100) NOT NULL,
                setting_value TEXT,
                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                UNIQUE(user_id, setting_key)
            )
        `);

        console.log('PostgreSQL tables initialized successfully');
    } catch (error) {
        console.error('Error initializing PostgreSQL tables:', error);
        throw error;
    }
}

// Connect to database
async function connectPostgres() {
    try {
        await pool.query('SELECT NOW()');
        await initializeTables();
        console.log('PostgreSQL database connected successfully');
    } catch (error) {
        console.error('PostgreSQL connection error:', error);
        throw error;
    }
}

// Close database connection
async function closePostgres() {
    try {
        await pool.end();
        console.log('PostgreSQL connection closed');
    } catch (error) {
        console.error('Error closing PostgreSQL connection:', error);
    }
}

module.exports = {
    pool,
    connectPostgres,
    closePostgres,
    initializeTables
};
