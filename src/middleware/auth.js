const jwt = require('jsonwebtoken');
const bcrypt = require('bcryptjs');
const mysql = require('mysql2/promise');
const { pool } = require('../database/postgres');
const { getSession } = require('../database/redis');

// WordPress database connection
let wordpressPool = null;

async function getWordPressPool() {
    if (!wordpressPool) {
        wordpressPool = mysql.createPool({
            host: process.env.WORDPRESS_DB_HOST || 'localhost',
            port: process.env.WORDPRESS_DB_PORT || 3306,
            database: process.env.WORDPRESS_DB_NAME || 'wordpress',
            user: process.env.WORDPRESS_DB_USER || 'wordpress_user',
            password: process.env.WORDPRESS_DB_PASSWORD || 'wordpress_password',
            waitForConnections: true,
            connectionLimit: 10,
            queueLimit: 0
        });
    }
    return wordpressPool;
}

// Authenticate JWT token
async function authenticateToken(req, res, next) {
    const authHeader = req.headers['authorization'];
    const token = authHeader && authHeader.split(' ')[1];

    if (!token) {
        return res.status(401).json({ message: 'Access token required' });
    }

    try {
        const decoded = jwt.verify(token, process.env.JWT_SECRET);
        
        // Check if user exists in our database
        const userResult = await pool.query(
            'SELECT id, username, email, subscription_level FROM users WHERE id = $1',
            [decoded.userId]
        );

        if (userResult.rows.length === 0) {
            return res.status(401).json({ message: 'User not found' });
        }

        req.user = userResult.rows[0];
        next();
    } catch (error) {
        console.error('Token verification error:', error);
        return res.status(403).json({ message: 'Invalid or expired token' });
    }
}

// WordPress authentication
async function authenticateWordPressUser(username, password) {
    try {
        const wpPool = await getWordPressPool();
        
        // Get user from WordPress users table
        const [users] = await wpPool.execute(
            'SELECT ID, user_login, user_pass, user_email, display_name FROM wp_users WHERE user_login = ?',
            [username]
        );

        if (users.length === 0) {
            throw new Error('User not found');
        }

        const wpUser = users[0];

        // Verify password using WordPress password hash
        const isValidPassword = await verifyWordPressPassword(password, wpUser.user_pass);
        
        if (!isValidPassword) {
            throw new Error('Invalid password');
        }

        // Check if user exists in our database, if not create them
        let userResult = await pool.query(
            'SELECT id, username, email, subscription_level FROM users WHERE username = $1',
            [wpUser.user_login]
        );

        if (userResult.rows.length === 0) {
            // Create user in our database
            const newUserResult = await pool.query(
                'INSERT INTO users (username, email, password_hash, subscription_level) VALUES ($1, $2, $3, $4) RETURNING id, username, email, subscription_level',
                [wpUser.user_login, wpUser.user_email, wpUser.user_pass, 'free']
            );
            userResult = newUserResult;
        }

        return userResult.rows[0];
    } catch (error) {
        console.error('WordPress authentication error:', error);
        throw error;
    }
}

// Verify WordPress password hash
async function verifyWordPressPassword(password, hash) {
    // WordPress uses a specific password hashing format
    // This is a simplified version - in production, you'd want to use a proper WordPress password verification library
    try {
        // For now, we'll use bcrypt comparison as a fallback
        return await bcrypt.compare(password, hash);
    } catch (error) {
        console.error('Password verification error:', error);
        return false;
    }
}

// Generate JWT token
function generateToken(userId) {
    return jwt.sign(
        { userId },
        process.env.JWT_SECRET,
        { expiresIn: process.env.JWT_EXPIRES_IN || '24h' }
    );
}

// Rate limiting middleware
async function rateLimit(req, res, next) {
    const key = `rate_limit:${req.ip}`;
    const limit = 100; // requests per hour
    const windowMs = 3600000; // 1 hour

    try {
        const { incrementRateLimit, getRateLimit } = require('../database/redis');
        const current = await incrementRateLimit(key, windowMs / 1000);
        
        if (current > limit) {
            return res.status(429).json({ 
                message: 'Too many requests, please try again later',
                retryAfter: Math.ceil(windowMs / 1000)
            });
        }

        res.setHeader('X-RateLimit-Limit', limit);
        res.setHeader('X-RateLimit-Remaining', Math.max(0, limit - current));
        res.setHeader('X-RateLimit-Reset', Date.now() + windowMs);

        next();
    } catch (error) {
        console.error('Rate limiting error:', error);
        next(); // Continue without rate limiting if Redis is unavailable
    }
}

// Subscription level middleware
function requireSubscription(requiredLevel = 'free') {
    return (req, res, next) => {
        const user = req.user;
        const subscriptionLevels = {
            'free': 0,
            'basic': 1,
            'pro': 2,
            'enterprise': 3
        };

        const userLevel = subscriptionLevels[user.subscription_level] || 0;
        const requiredLevelValue = subscriptionLevels[requiredLevel] || 0;

        if (userLevel < requiredLevelValue) {
            return res.status(403).json({ 
                message: `This feature requires ${requiredLevel} subscription or higher`,
                requiredLevel,
                currentLevel: user.subscription_level
            });
        }

        next();
    };
}

// Admin middleware
async function requireAdmin(req, res, next) {
    try {
        const userResult = await pool.query(
            'SELECT is_admin FROM users WHERE id = $1',
            [req.user.id]
        );

        if (userResult.rows.length === 0 || !userResult.rows[0].is_admin) {
            return res.status(403).json({ message: 'Admin access required' });
        }

        next();
    } catch (error) {
        console.error('Admin check error:', error);
        return res.status(500).json({ message: 'Internal server error' });
    }
}

// Optional authentication middleware
async function optionalAuth(req, res, next) {
    const authHeader = req.headers['authorization'];
    const token = authHeader && authHeader.split(' ')[1];

    if (!token) {
        req.user = null;
        return next();
    }

    try {
        const decoded = jwt.verify(token, process.env.JWT_SECRET);
        
        const userResult = await pool.query(
            'SELECT id, username, email, subscription_level FROM users WHERE id = $1',
            [decoded.userId]
        );

        if (userResult.rows.length > 0) {
            req.user = userResult.rows[0];
        } else {
            req.user = null;
        }

        next();
    } catch (error) {
        req.user = null;
        next();
    }
}

// Session management middleware
async function sessionAuth(req, res, next) {
    const sessionId = req.cookies?.sessionId || req.headers['x-session-id'];

    if (!sessionId) {
        return res.status(401).json({ message: 'Session required' });
    }

    try {
        const sessionData = await getSession(sessionId);
        
        if (!sessionData) {
            return res.status(401).json({ message: 'Invalid or expired session' });
        }

        req.user = sessionData.user;
        req.session = sessionData;
        next();
    } catch (error) {
        console.error('Session authentication error:', error);
        return res.status(500).json({ message: 'Internal server error' });
    }
}

// Logout middleware
async function logout(req, res, next) {
    try {
        const sessionId = req.cookies?.sessionId || req.headers['x-session-id'];
        
        if (sessionId) {
            const { deleteSession } = require('../database/redis');
            await deleteSession(sessionId);
        }

        res.clearCookie('sessionId');
        res.json({ message: 'Logged out successfully' });
    } catch (error) {
        console.error('Logout error:', error);
        next(error);
    }
}

// User activity tracking middleware
async function trackActivity(activity) {
    return async (req, res, next) => {
        try {
            if (req.user) {
                const { trackUserActivity } = require('../database/redis');
                await trackUserActivity(req.user.id, {
                    action: activity,
                    endpoint: req.originalUrl,
                    method: req.method,
                    ip: req.ip,
                    userAgent: req.get('User-Agent')
                });
            }
            next();
        } catch (error) {
            console.error('Activity tracking error:', error);
            next(); // Continue without tracking if there's an error
        }
    };
}

module.exports = {
    authenticateToken,
    authenticateWordPressUser,
    generateToken,
    rateLimit,
    requireSubscription,
    requireAdmin,
    optionalAuth,
    sessionAuth,
    logout,
    trackActivity,
    verifyWordPressPassword
};
