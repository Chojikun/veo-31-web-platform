// Error handling middleware
function errorHandler(err, req, res, next) {
    console.error('Error:', err);

    // Default error response
    let statusCode = 500;
    let message = 'Internal Server Error';
    let details = null;

    // Handle different types of errors
    if (err.name === 'ValidationError') {
        statusCode = 400;
        message = 'Validation Error';
        details = err.message;
    } else if (err.name === 'UnauthorizedError') {
        statusCode = 401;
        message = 'Unauthorized';
    } else if (err.name === 'ForbiddenError') {
        statusCode = 403;
        message = 'Forbidden';
    } else if (err.name === 'NotFoundError') {
        statusCode = 404;
        message = 'Not Found';
    } else if (err.name === 'ConflictError') {
        statusCode = 409;
        message = 'Conflict';
    } else if (err.name === 'RateLimitError') {
        statusCode = 429;
        message = 'Too Many Requests';
    } else if (err.code === 'ER_DUP_ENTRY') {
        statusCode = 409;
        message = 'Duplicate Entry';
    } else if (err.code === 'ER_NO_REFERENCED_ROW_2') {
        statusCode = 400;
        message = 'Referenced Record Not Found';
    } else if (err.code === '23505') { // PostgreSQL unique constraint violation
        statusCode = 409;
        message = 'Duplicate Entry';
    } else if (err.code === '23503') { // PostgreSQL foreign key constraint violation
        statusCode = 400;
        message = 'Referenced Record Not Found';
    } else if (err.code === '23514') { // PostgreSQL check constraint violation
        statusCode = 400;
        message = 'Invalid Data';
    }

    // Custom error handling
    if (err.customStatus) {
        statusCode = err.customStatus;
    }
    if (err.customMessage) {
        message = err.customMessage;
    }

    // Log error details
    const errorLog = {
        timestamp: new Date().toISOString(),
        method: req.method,
        url: req.originalUrl,
        ip: req.ip,
        userAgent: req.get('User-Agent'),
        userId: req.user?.id,
        error: {
            name: err.name,
            message: err.message,
            stack: process.env.NODE_ENV === 'development' ? err.stack : undefined
        }
    };

    console.error('Error Log:', JSON.stringify(errorLog, null, 2));

    // Send error response
    res.status(statusCode).json({
        error: {
            message,
            details,
            statusCode,
            timestamp: errorLog.timestamp,
            path: req.originalUrl
        }
    });
}

// Custom error classes
class ValidationError extends Error {
    constructor(message, details = null) {
        super(message);
        this.name = 'ValidationError';
        this.customMessage = message;
        this.details = details;
    }
}

class UnauthorizedError extends Error {
    constructor(message = 'Unauthorized') {
        super(message);
        this.name = 'UnauthorizedError';
        this.customMessage = message;
        this.customStatus = 401;
    }
}

class ForbiddenError extends Error {
    constructor(message = 'Forbidden') {
        super(message);
        this.name = 'ForbiddenError';
        this.customMessage = message;
        this.customStatus = 403;
    }
}

class NotFoundError extends Error {
    constructor(message = 'Not Found') {
        super(message);
        this.name = 'NotFoundError';
        this.customMessage = message;
        this.customStatus = 404;
    }
}

class ConflictError extends Error {
    constructor(message = 'Conflict') {
        super(message);
        this.name = 'ConflictError';
        this.customMessage = message;
        this.customStatus = 409;
    }
}

class RateLimitError extends Error {
    constructor(message = 'Too Many Requests') {
        super(message);
        this.name = 'RateLimitError';
        this.customMessage = message;
        this.customStatus = 429;
    }
}

// Async error wrapper
function asyncHandler(fn) {
    return (req, res, next) => {
        Promise.resolve(fn(req, res, next)).catch(next);
    };
}

// Validation error helper
function createValidationError(field, message) {
    return new ValidationError(`${field}: ${message}`, { field, message });
}

// Database error handler
function handleDatabaseError(err) {
    if (err.code === 'ER_DUP_ENTRY') {
        return new ConflictError('Duplicate entry found');
    }
    if (err.code === 'ER_NO_REFERENCED_ROW_2') {
        return new ValidationError('Referenced record not found');
    }
    if (err.code === '23505') { // PostgreSQL unique constraint violation
        return new ConflictError('Duplicate entry found');
    }
    if (err.code === '23503') { // PostgreSQL foreign key constraint violation
        return new ValidationError('Referenced record not found');
    }
    if (err.code === '23514') { // PostgreSQL check constraint violation
        return new ValidationError('Invalid data provided');
    }
    
    // Default database error
    return new Error('Database operation failed');
}

// File upload error handler
function handleFileUploadError(err) {
    if (err.code === 'LIMIT_FILE_SIZE') {
        return new ValidationError('File too large');
    }
    if (err.code === 'LIMIT_FILE_COUNT') {
        return new ValidationError('Too many files');
    }
    if (err.code === 'LIMIT_UNEXPECTED_FILE') {
        return new ValidationError('Unexpected file field');
    }
    
    return new Error('File upload failed');
}

// API error handler
function handleAPIError(err) {
    if (err.response) {
        // Server responded with error status
        const status = err.response.status;
        const message = err.response.data?.message || 'API request failed';
        
        if (status === 401) {
            return new UnauthorizedError(message);
        }
        if (status === 403) {
            return new ForbiddenError(message);
        }
        if (status === 404) {
            return new NotFoundError(message);
        }
        if (status === 429) {
            return new RateLimitError(message);
        }
        
        return new Error(`API Error (${status}): ${message}`);
    } else if (err.request) {
        // Request was made but no response received
        return new Error('No response from API server');
    } else {
        // Something else happened
        return new Error('API request setup failed');
    }
}

module.exports = {
    errorHandler,
    asyncHandler,
    ValidationError,
    UnauthorizedError,
    ForbiddenError,
    NotFoundError,
    ConflictError,
    RateLimitError,
    createValidationError,
    handleDatabaseError,
    handleFileUploadError,
    handleAPIError
};
