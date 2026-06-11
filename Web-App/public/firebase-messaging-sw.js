// Scripts for firebase and firebase messaging
importScripts('https://www.gstatic.com/firebasejs/10.7.1/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.7.1/firebase-messaging-compat.js');

const firebaseConfig = {
  apiKey: "AIzaSyAO6Y_85j4jKNJ1bfRZMPd3BXuuIUXjUyg",
  authDomain: "khivision-2460a.firebaseapp.com",
  projectId: "khivision-2460a",
  storageBucket: "khivision-2460a.firebasestorage.app",
  messagingSenderId: "1027480606233",
  appId: "1:1027480606233:web:e27605c0ccaa369c6f3c88",
  measurementId: "G-GXKHN1ZY67"
};

firebase.initializeApp(firebaseConfig);

const messaging = firebase.messaging();

// ─── Background Message Handler ───────────────────────────────────────────────
messaging.onBackgroundMessage((payload) => {
  console.log('[firebase-messaging-sw.js] Received background message:', payload);

  const notificationTitle = payload.notification?.title || 'KhiVision Alert';
  const notificationBody  = payload.notification?.body  || 'You have a new notification.';
  const notificationType  = payload.data?.type          || '';
  const incidentId        = payload.data?.incidentId    || '';

  self.registration.showNotification(notificationTitle, {
    body: notificationBody,
    icon: '/favicon.ico',
    badge: '/favicon.ico',
    tag: `khivision-${notificationType}-${incidentId}`,  // prevents duplicate toasts
    data: {
      type: notificationType,
      incidentId,
      url: _resolveUrl(notificationType),
    },
  });
});

// ─── Resolve URL based on notification type ───────────────────────────────────
function _resolveUrl(type) {
  switch (type) {
    case 'new_incident':    return '/admin';
    case 'driver_assignment': return '/driver';
    case 'status_update':   return '/';   // citizen dashboard / login
    default:                return '/';
  }
}

// ─── Notification Click → Navigate to correct dashboard ──────────────────────
self.addEventListener('notificationclick', (event) => {
  event.notification.close();

  const targetUrl = event.notification.data?.url || '/';
  const fullUrl = self.location.origin + targetUrl;

  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then((clientList) => {
      // If a tab with the app is already open, focus it and navigate
      for (const client of clientList) {
        if (client.url.startsWith(self.location.origin) && 'focus' in client) {
          client.focus();
          client.navigate(fullUrl);
          return;
        }
      }
      // Otherwise open a new tab
      if (clients.openWindow) {
        return clients.openWindow(fullUrl);
      }
    })
  );
});

