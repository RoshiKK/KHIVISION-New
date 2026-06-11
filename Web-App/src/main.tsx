import React from 'react'
import ReactDOM from 'react-dom/client'
import App from './App'
import './index.css'
import './i18n'

// Enhanced session initialization with 30-day expiry check
const initializeAuthSession = () => {
  console.log('🔧 Initializing application session');
  
  // Check for return-to-admin redirect
  const urlParams = new URLSearchParams(window.location.search);
  const isReturnRedirect = urlParams.get('return-to-admin') === 'true';
  
  if (isReturnRedirect) {
    console.log('🔄 Return-to-admin redirect detected');
    return;
  }
  
  // Check if we have a stored token and check its 30-day expiration
  const token = localStorage.getItem('token');
  const tokenExpiry = localStorage.getItem('token_expiry');
  
  if (token && tokenExpiry) {
    const expiryTime = parseInt(tokenExpiry, 10);
    if (Date.now() > expiryTime) {
      console.log('⏳ Stored token has expired after 30 days - clearing session');
      localStorage.removeItem('token');
      localStorage.removeItem('user');
      localStorage.removeItem('token_expiry');
    } else {
      console.log('🔑 Valid persistent token found. Session remains active.');
    }
  }
  
  // Track browser session tab context without clearing persistent auth data
  const sessionId = sessionStorage.getItem('sessionId');
  if (!sessionId) {
    const newSessionId = `session_${Date.now()}_${Math.random().toString(36).substr(2, 9)}`;
    sessionStorage.setItem('sessionId', newSessionId);
    sessionStorage.setItem('sessionTimestamp', Date.now().toString());
  }
  
  // Add a global error handler for auth-related errors
  const originalConsoleError = console.error;
  console.error = function(...args) {
    if (args.some(arg => 
      typeof arg === 'string' && 
      (arg.includes('500') || 
       arg.includes('Internal Server Error') || 
       arg.includes('token') || 
       arg.includes('auth') ||
       arg.includes('verify'))
    )) {
      console.warn('⚠️ Auth-related error detected');
    }
    originalConsoleError.apply(console, args);
  };
};


// Initialize the session
initializeAuthSession();

const rootElement = document.getElementById('root')
if (!rootElement) {
  throw new Error('Failed to find the root element')
}

ReactDOM.createRoot(rootElement).render(
  <React.StrictMode>
    <App />
  </React.StrictMode>
)