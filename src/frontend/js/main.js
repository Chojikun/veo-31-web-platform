// Import CSS
import '../css/main.css';

// Global variables
let currentUser = null;
let currentModule = 'dashboard';
let socket = null;

// DOM Elements
const loadingScreen = document.getElementById('loading-screen');
const loginScreen = document.getElementById('login-screen');
const mainApp = document.getElementById('main-app');
const loginForm = document.getElementById('login-form');
const loginError = document.getElementById('login-error');
const sidebar = document.getElementById('sidebar');
const sidebarToggle = document.getElementById('sidebar-toggle');
const settingsToggle = document.getElementById('settings-toggle');
const settingsDropdown = document.getElementById('settings-dropdown');
const logoutBtn = document.getElementById('logout-btn');
const notificationContainer = document.getElementById('notification-container');

// API Base URL
const API_BASE_URL = window.location.origin + '/api';

// Initialize application
document.addEventListener('DOMContentLoaded', () => {
    initializeApp();
});

async function initializeApp() {
    try {
        // Check if user is already logged in
        const token = localStorage.getItem('authToken');
        if (token) {
            await validateToken(token);
        } else {
            showLoginScreen();
        }
    } catch (error) {
        console.error('Initialization error:', error);
        showLoginScreen();
    }
}

// Authentication functions
async function validateToken(token) {
    try {
        const response = await fetch(`${API_BASE_URL}/auth/validate`, {
            headers: {
                'Authorization': `Bearer ${token}`
            }
        });
        
        if (response.ok) {
            const userData = await response.json();
            currentUser = userData.user;
            initializeSocket();
            showMainApp();
            updateUserInfo();
        } else {
            throw new Error('Invalid token');
        }
    } catch (error) {
        console.error('Token validation error:', error);
        localStorage.removeItem('authToken');
        showLoginScreen();
    }
}

async function login(username, password) {
    try {
        const response = await fetch(`${API_BASE_URL}/auth/login`, {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json'
            },
            body: JSON.stringify({ username, password })
        });
        
        const data = await response.json();
        
        if (response.ok) {
            localStorage.setItem('authToken', data.token);
            currentUser = data.user;
            initializeSocket();
            showMainApp();
            updateUserInfo();
            showNotification('Login successful!', 'success');
        } else {
            throw new Error(data.message || 'Login failed');
        }
    } catch (error) {
        console.error('Login error:', error);
        showLoginError(error.message);
    }
}

function logout() {
    localStorage.removeItem('authToken');
    currentUser = null;
    if (socket) {
        socket.disconnect();
    }
    showLoginScreen();
    showNotification('Logged out successfully', 'success');
}

// UI Functions
function showLoginScreen() {
    loadingScreen.classList.add('hidden');
    loginScreen.classList.remove('hidden');
    mainApp.classList.add('hidden');
}

function showMainApp() {
    loadingScreen.classList.add('hidden');
    loginScreen.classList.add('hidden');
    mainApp.classList.remove('hidden');
    initializeNavigation();
    loadModule('dashboard');
}

function updateUserInfo() {
    if (currentUser) {
        document.getElementById('user-name').textContent = currentUser.username;
        document.getElementById('user-email').textContent = currentUser.email;
        if (currentUser.avatar) {
            document.getElementById('user-avatar').src = currentUser.avatar;
        }
    }
}

function showLoginError(message) {
    loginError.textContent = message;
    loginError.classList.remove('hidden');
    setTimeout(() => {
        loginError.classList.add('hidden');
    }, 5000);
}

function showNotification(message, type = 'info') {
    const notification = document.createElement('div');
    notification.className = `notification ${type}`;
    notification.textContent = message;
    
    notificationContainer.appendChild(notification);
    
    setTimeout(() => {
        notification.remove();
    }, 5000);
}

// Navigation
function initializeNavigation() {
    // Navigation links
    document.querySelectorAll('.nav-link').forEach(link => {
        link.addEventListener('click', (e) => {
            e.preventDefault();
            const module = link.dataset.module;
            if (module) {
                loadModule(module);
                updateActiveNavLink(link);
            }
        });
    });
    
    // Settings links
    document.querySelectorAll('.settings-link').forEach(link => {
        link.addEventListener('click', (e) => {
            e.preventDefault();
            const href = link.getAttribute('href');
            if (href && href.startsWith('#settings-')) {
                const module = href.substring(1);
                loadModule(module);
                updateActiveNavLink(link);
            }
        });
    });
    
    // Sidebar toggle
    sidebarToggle.addEventListener('click', () => {
        sidebar.classList.toggle('open');
    });
    
    // Settings dropdown
    settingsToggle.addEventListener('click', () => {
        settingsDropdown.classList.toggle('hidden');
    });
    
    // Logout
    logoutBtn.addEventListener('click', logout);
    
    // Close settings dropdown when clicking outside
    document.addEventListener('click', (e) => {
        if (!settingsToggle.contains(e.target) && !settingsDropdown.contains(e.target)) {
            settingsDropdown.classList.add('hidden');
        }
    });
}

function updateActiveNavLink(activeLink) {
    document.querySelectorAll('.nav-link').forEach(link => {
        link.classList.remove('active');
    });
    activeLink.classList.add('active');
}

function loadModule(moduleName) {
    // Hide all modules
    document.querySelectorAll('.module-content').forEach(module => {
        module.classList.remove('active');
    });
    
    // Show selected module
    const targetModule = document.getElementById(`${moduleName}-module`);
    if (targetModule) {
        targetModule.classList.add('active');
        currentModule = moduleName;
        
        // Load module-specific data
        loadModuleData(moduleName);
    }
}

async function loadModuleData(moduleName) {
    try {
        switch (moduleName) {
            case 'dashboard':
                await loadDashboardData();
                break;
            case 'export':
                await loadExportData();
                break;
            case 'release':
                await loadReleaseData();
                break;
            case 'settings-account':
                await loadAccountData();
                break;
        }
    } catch (error) {
        console.error(`Error loading ${moduleName} data:`, error);
        showNotification(`Error loading ${moduleName} data`, 'error');
    }
}

// Module-specific functions
async function loadDashboardData() {
    try {
        const response = await fetch(`${API_BASE_URL}/dashboard/stats`, {
            headers: {
                'Authorization': `Bearer ${localStorage.getItem('authToken')}`
            }
        });
        
        if (response.ok) {
            const data = await response.json();
            // Update dashboard with stats
            console.log('Dashboard data loaded:', data);
        }
    } catch (error) {
        console.error('Dashboard data error:', error);
    }
}

async function loadExportData() {
    try {
        const response = await fetch(`${API_BASE_URL}/export/videos`, {
            headers: {
                'Authorization': `Bearer ${localStorage.getItem('authToken')}`
            }
        });
        
        if (response.ok) {
            const videos = await response.json();
            renderVideosGrid(videos);
        }
    } catch (error) {
        console.error('Export data error:', error);
    }
}

function renderVideosGrid(videos) {
    const videosGrid = document.getElementById('videos-grid');
    videosGrid.innerHTML = '';
    
    videos.forEach(video => {
        const videoCard = createVideoCard(video);
        videosGrid.appendChild(videoCard);
    });
}

function createVideoCard(video) {
    const card = document.createElement('div');
    card.className = 'video-card';
    card.innerHTML = `
        <div class="video-thumbnail">
            <img src="${video.thumbnail || '/images/video-placeholder.png'}" alt="${video.title}">
            <div class="video-status ${video.status}">${video.status}</div>
        </div>
        <div class="video-info">
            <h4>${video.title}</h4>
            <p>${video.description}</p>
            <div class="video-actions">
                <button class="btn btn-primary btn-sm" onclick="downloadVideo('${video.id}')">
                    <i class="fas fa-download"></i> Download
                </button>
                <button class="btn btn-secondary btn-sm" onclick="shareVideo('${video.id}')">
                    <i class="fas fa-share"></i> Share
                </button>
            </div>
        </div>
    `;
    return card;
}

async function loadReleaseData() {
    try {
        const response = await fetch(`${API_BASE_URL}/release/schedules`, {
            headers: {
                'Authorization': `Bearer ${localStorage.getItem('authToken')}`
            }
        });
        
        if (response.ok) {
            const schedules = await response.json();
            renderCalendar(schedules);
        }
    } catch (error) {
        console.error('Release data error:', error);
    }
}

function renderCalendar(schedules) {
    const calendarView = document.getElementById('calendar-view');
    // Implement calendar rendering logic
    console.log('Calendar data loaded:', schedules);
}

async function loadAccountData() {
    if (currentUser) {
        document.getElementById('account-username').value = currentUser.username;
        document.getElementById('account-email').value = currentUser.email;
        document.getElementById('account-contact').value = currentUser.contact || '';
    }
}

// Modal functions
function initializeModals() {
    // Create video modal
    const createVideoModal = document.getElementById('create-video-modal');
    const createVideoBtn = document.getElementById('create-video-btn');
    const createVideoForm = document.getElementById('create-video-form');
    
    createVideoBtn.addEventListener('click', () => {
        createVideoModal.classList.remove('hidden');
    });
    
    createVideoForm.addEventListener('submit', handleCreateVideo);
    
    // Create blank video modal
    const createBlankVideoModal = document.getElementById('create-blank-video-modal');
    const createBlankVideoBtn = document.getElementById('create-blank-video-btn');
    const createBlankVideoForm = document.getElementById('create-blank-video-form');
    
    createBlankVideoBtn.addEventListener('click', () => {
        createBlankVideoModal.classList.remove('hidden');
    });
    
    createBlankVideoForm.addEventListener('submit', handleCreateBlankVideo);
    
    // Close modals
    document.querySelectorAll('.modal-close, .modal-cancel').forEach(button => {
        button.addEventListener('click', (e) => {
            e.target.closest('.modal').classList.add('hidden');
        });
    });
    
    // Close modal on outside click
    document.querySelectorAll('.modal').forEach(modal => {
        modal.addEventListener('click', (e) => {
            if (e.target === modal) {
                modal.classList.add('hidden');
            }
        });
    });
}

async function handleCreateVideo(e) {
    e.preventDefault();
    
    const formData = new FormData(e.target);
    const story = formData.get('story');
    const image = formData.get('image');
    
    try {
        const data = new FormData();
        data.append('story', story);
        if (image) {
            data.append('image', image);
        }
        
        const response = await fetch(`${API_BASE_URL}/videos/create`, {
            method: 'POST',
            headers: {
                'Authorization': `Bearer ${localStorage.getItem('authToken')}`
            },
            body: data
        });
        
        if (response.ok) {
            const result = await response.json();
            document.getElementById('create-video-modal').classList.add('hidden');
            e.target.reset();
            showNotification('Video creation started!', 'success');
            
            // Emit socket event for real-time updates
            if (socket) {
                socket.emit('video-created', { videoId: result.videoId });
            }
        } else {
            throw new Error('Failed to create video');
        }
    } catch (error) {
        console.error('Create video error:', error);
        showNotification('Error creating video', 'error');
    }
}

async function handleCreateBlankVideo(e) {
    e.preventDefault();
    
    const formData = new FormData(e.target);
    const image = formData.get('image');
    const text = formData.get('text');
    
    try {
        const data = new FormData();
        data.append('image', image);
        data.append('text', text);
        
        const response = await fetch(`${API_BASE_URL}/videos/create-blank`, {
            method: 'POST',
            headers: {
                'Authorization': `Bearer ${localStorage.getItem('authToken')}`
            },
            body: data
        });
        
        if (response.ok) {
            const result = await response.json();
            document.getElementById('create-blank-video-modal').classList.add('hidden');
            e.target.reset();
            showNotification('Blank video creation started!', 'success');
            
            if (socket) {
                socket.emit('video-created', { videoId: result.videoId });
            }
        } else {
            throw new Error('Failed to create blank video');
        }
    } catch (error) {
        console.error('Create blank video error:', error);
        showNotification('Error creating blank video', 'error');
    }
}

// Series functions
function initializeSeries() {
    const seriesTypeBtns = document.querySelectorAll('.series-type-btn');
    const seriesForm = document.getElementById('series-form');
    const durationSlider = document.getElementById('video-duration');
    const durationDisplay = document.getElementById('duration-display');
    
    seriesTypeBtns.forEach(btn => {
        btn.addEventListener('click', () => {
            seriesTypeBtns.forEach(b => b.classList.remove('active'));
            btn.classList.add('active');
        });
    });
    
    durationSlider.addEventListener('input', (e) => {
        durationDisplay.textContent = `${e.target.value} seconds`;
    });
    
    seriesForm.addEventListener('submit', handleCreateSeries);
}

async function handleCreateSeries(e) {
    e.preventDefault();
    
    const formData = new FormData(e.target);
    const activeType = document.querySelector('.series-type-btn.active').dataset.type;
    
    const seriesData = {
        type: activeType,
        topics: formData.get('topics'),
        duration: formData.get('duration'),
        scripts: formData.get('scripts'),
        voice: formData.get('voice'),
        image: formData.get('image')
    };
    
    try {
        const data = new FormData();
        Object.keys(seriesData).forEach(key => {
            if (seriesData[key]) {
                data.append(key, seriesData[key]);
            }
        });
        
        const response = await fetch(`${API_BASE_URL}/series/create`, {
            method: 'POST',
            headers: {
                'Authorization': `Bearer ${localStorage.getItem('authToken')}`
            },
            body: data
        });
        
        if (response.ok) {
            const result = await response.json();
            e.target.reset();
            showNotification('Video series creation started!', 'success');
            
            if (socket) {
                socket.emit('series-created', { seriesId: result.seriesId });
            }
        } else {
            throw new Error('Failed to create series');
        }
    } catch (error) {
        console.error('Create series error:', error);
        showNotification('Error creating series', 'error');
    }
}

// Social media connections
function initializeSocialConnections() {
    document.getElementById('connect-youtube').addEventListener('click', () => {
        connectSocialMedia('youtube');
    });
    
    document.getElementById('connect-instagram').addEventListener('click', () => {
        connectSocialMedia('instagram');
    });
    
    document.getElementById('connect-tiktok').addEventListener('click', () => {
        connectSocialMedia('tiktok');
    });
}

async function connectSocialMedia(platform) {
    try {
        const response = await fetch(`${API_BASE_URL}/social/connect/${platform}`, {
            method: 'POST',
            headers: {
                'Authorization': `Bearer ${localStorage.getItem('authToken')}`,
                'Content-Type': 'application/json'
            }
        });
        
        if (response.ok) {
            const data = await response.json();
            if (data.authUrl) {
                window.open(data.authUrl, '_blank', 'width=600,height=600');
            }
            showNotification(`${platform} connection initiated`, 'success');
        } else {
            throw new Error(`Failed to connect ${platform}`);
        }
    } catch (error) {
        console.error(`${platform} connection error:`, error);
        showNotification(`Error connecting ${platform}`, 'error');
    }
}

// Account settings
function initializeAccountSettings() {
    const accountForm = document.getElementById('account-form');
    
    accountForm.addEventListener('submit', async (e) => {
        e.preventDefault();
        
        const formData = new FormData(e.target);
        const accountData = {
            username: formData.get('username'),
            email: formData.get('email'),
            contact: formData.get('contact')
        };
        
        try {
            const response = await fetch(`${API_BASE_URL}/settings/account`, {
                method: 'PUT',
                headers: {
                    'Authorization': `Bearer ${localStorage.getItem('authToken')}`,
                    'Content-Type': 'application/json'
                },
                body: JSON.stringify(accountData)
            });
            
            if (response.ok) {
                const updatedUser = await response.json();
                currentUser = updatedUser;
                updateUserInfo();
                showNotification('Account updated successfully', 'success');
            } else {
                throw new Error('Failed to update account');
            }
        } catch (error) {
            console.error('Account update error:', error);
            showNotification('Error updating account', 'error');
        }
    });
}

// Export functions
function initializeExport() {
    const searchInput = document.getElementById('search-videos');
    const statusFilter = document.getElementById('filter-status');
    
    searchInput.addEventListener('input', debounce(filterVideos, 300));
    statusFilter.addEventListener('change', filterVideos);
}

function debounce(func, wait) {
    let timeout;
    return function executedFunction(...args) {
        const later = () => {
            clearTimeout(timeout);
            func(...args);
        };
        clearTimeout(timeout);
        timeout = setTimeout(later, wait);
    };
}

async function filterVideos() {
    const searchTerm = document.getElementById('search-videos').value;
    const status = document.getElementById('filter-status').value;
    
    try {
        const params = new URLSearchParams();
        if (searchTerm) params.append('search', searchTerm);
        if (status !== 'all') params.append('status', status);
        
        const response = await fetch(`${API_BASE_URL}/export/videos?${params}`, {
            headers: {
                'Authorization': `Bearer ${localStorage.getItem('authToken')}`
            }
        });
        
        if (response.ok) {
            const videos = await response.json();
            renderVideosGrid(videos);
        }
    } catch (error) {
        console.error('Filter videos error:', error);
    }
}

async function downloadVideo(videoId) {
    try {
        const response = await fetch(`${API_BASE_URL}/export/download/${videoId}`, {
            headers: {
                'Authorization': `Bearer ${localStorage.getItem('authToken')}`
            }
        });
        
        if (response.ok) {
            const blob = await response.blob();
            const url = window.URL.createObjectURL(blob);
            const a = document.createElement('a');
            a.href = url;
            a.download = `video-${videoId}.mp4`;
            document.body.appendChild(a);
            a.click();
            document.body.removeChild(a);
            window.URL.revokeObjectURL(url);
            showNotification('Video download started', 'success');
        } else {
            throw new Error('Download failed');
        }
    } catch (error) {
        console.error('Download error:', error);
        showNotification('Error downloading video', 'error');
    }
}

async function shareVideo(videoId) {
    try {
        const response = await fetch(`${API_BASE_URL}/export/share/${videoId}`, {
            method: 'POST',
            headers: {
                'Authorization': `Bearer ${localStorage.getItem('authToken')}`,
                'Content-Type': 'application/json'
            }
        });
        
        if (response.ok) {
            const shareData = await response.json();
            showNotification('Video shared successfully', 'success');
        } else {
            throw new Error('Share failed');
        }
    } catch (error) {
        console.error('Share error:', error);
        showNotification('Error sharing video', 'error');
    }
}

// Socket.IO initialization
function initializeSocket() {
    if (typeof io !== 'undefined') {
        socket = io();
        
        socket.on('connect', () => {
            console.log('Connected to server');
        });
        
        socket.on('video-update', (data) => {
            console.log('Video update received:', data);
            showNotification(`Video ${data.status}: ${data.title}`, 'success');
        });
        
        socket.on('disconnect', () => {
            console.log('Disconnected from server');
        });
    }
}

// Event listeners
loginForm.addEventListener('submit', async (e) => {
    e.preventDefault();
    const formData = new FormData(e.target);
    const username = formData.get('username');
    const password = formData.get('password');
    
    await login(username, password);
});

// Initialize all modules when main app is shown
function initializeAllModules() {
    initializeModals();
    initializeSeries();
    initializeSocialConnections();
    initializeAccountSettings();
    initializeExport();
}

// Export functions for global access
window.downloadVideo = downloadVideo;
window.shareVideo = shareVideo;
